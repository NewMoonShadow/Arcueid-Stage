"""Run from core with python -m unittest discover -s tests. No network or player data."""
import asyncio
import io
import json
import tempfile
import unittest
import wave
from dataclasses import replace
from pathlib import Path
from unittest.mock import patch

import httpx
from fastapi.testclient import TestClient

from arcueid_core import notebook
from arcueid_core.config import Settings
from arcueid_core.llm import AssistantSegment, combine_segments
from arcueid_core.service import create_app

IDEA = ("idea", "让影子邮局只在日食时营业", "影子邮局用月光给信封盖章", "影子邮局")
SHARE = ("share", "我小时候会收藏蓝色车票", "我会把落叶夹进日记本里", "车票")
NEXT = ("sequel", "影子邮局再招一群蝙蝠当信使", "影子邮局给它们发星星做工资", "影子邮局")
JP = "影の郵便局では月の光で手紙にスタンプを押すんだよ。"
CAT = "切手はお魚で払うのだ！"


def response(event, complete=True, solo=False):
    kind, player, arc, key = event
    proposal = dict(kind=kind, player=player, arcueid=arc, anchor=key, score=999)
    lines = [("arcueid", arc, JP), ("neco_arc", "邮票用小鱼干付！", CAT)]
    if solo:
        lines.pop()
    data = []
    for i, (actor, line, jp) in enumerate(lines):
        meta = dict(speaker_id=actor, expression="wink")
        if i == len(lines)-1:
            meta["conversation_state"] = {"note": proposal}
        block = f"<segment><meta>{json.dumps(meta, ensure_ascii=False)}</meta><reply>{line}</reply><tts_text>{jp}</tts_text></segment>"
        for piece in (block[:21], block[21:]):
            data.append("data: "+json.dumps({"choices": [{"delta": {"content": piece}}]}, ensure_ascii=False))
    if complete:
        data.append("data: [DONE]")
    return httpx.Response(200, text="\n\n".join(data)+"\n\n")


def settings(root):
    return Settings("127.0.0.1", 0, root, root/"index", root/"config", "test", "dummy", "fixture",
                    "http://local.invalid", .7, .9, "http://local.invalid", False, voice_engine="sbv2_light")


class Classroom(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.calls = []
        self.start()

    def start(self):
        app = create_app(settings(self.root))
        self.core = app.state.core
        self.core.retrieve = lambda _: ([], [])
        self.core.resolve_voice = lambda actor: ("sbv2_light:"+actor, "", "")
        self.core.latency.record = lambda *a, **k: None
        self.core.llm_client = httpx.AsyncClient(transport=httpx.MockTransport(lambda req: self.reply))
        self.core.voice_client = httpx.AsyncClient(transport=httpx.MockTransport(self.voice))
        self.client = TestClient(app).__enter__()
        self.save = self.progress()["save"]["id"]

    def close(self):
        self.client.__exit__(None, None, None)
        self.core.database.connection.close()

    def tearDown(self):
        self.close()

    def voice(self, req):
        self.calls.append(json.loads(req.content))
        buf = io.BytesIO()
        with wave.open(buf, "wb") as w:
            w.setparams((1, 2, 22050, 0, "NONE", "NONE"))
            w.writeframes(b"\x01\x00"*5000)
        return httpx.Response(200, content=buf.getvalue())

    def progress(self):
        return self.client.get("/api/v2/teacher/progress").json()

    def rows(self):
        return self.client.get(f"/api/v2/saves/{self.save}/messages?limit=0").json()

    def send(self, turn, event, *, message=None, done=True, target="auto", voice=False):
        self.reply = event if isinstance(event, httpx.Response) else response(event, done)
        events = []
        with self.client.websocket_connect("/api/v2/chat") as socket:
            socket.send_json(dict(type="chat.send", request_id=turn, message=message or event[1], save_id=self.save,
                                  speaker_id=target, audio_streaming=True, voice_enabled=voice))
            while True:
                e = socket.receive_json()
                events.append(e)
                if e["type"] in ("turn.error", "tts.completed"):
                    break
        return events

    def checkpoint(self, path, method="post"):
        r = self.client.request(method, "/api/v2/teacher/"+path, json={"revision": self.progress()["revision"]})
        self.assertEqual(r.status_code, 200, r.text)
        return r.json()

    def test_progress(self):
        self.send("1", IDEA)
        self.assertEqual(self.progress()["bond"]["stage"], "熟悉")
        self.assertEqual(self.send("1", SHARE)[-1]["type"], "turn.error")
        self.send("2", IDEA)
        self.send("3", NEXT)
        self.assertEqual(self.progress()["bond"]["count"], 1)
        self.checkpoint("checkpoints/1", "put")
        self.send("4", SHARE)
        self.assertTrue(self.progress()["bond"]["sequel"])
        self.assertFalse(self.progress()["bond"]["after_school"])
        notes = self.core.database.notebook(self.save)
        self.assertNotIn(IDEA[2], notebook.guidance(notes,"我想聊聊沙漠", ""))
        self.assertIn(IDEA[2], notebook.guidance(notes,NEXT[1], ""))
        self.send("5", NEXT)
        result = self.progress()["bond"]
        self.assertTrue(result["after_school"])
        self.assertEqual(result["affinity"], 6)
        self.assertIn("secret title", notebook.guidance(self.core.database.notebook(self.save),"好，课后五分钟吧", ""))
        self.send("6", IDEA, message="今天先不了")
        self.assertEqual(self.progress()["bond"], result)
        self.checkpoint("checkpoints/2", "put")
        self.assertEqual(self.checkpoint("new")["bond"]["stage"], "初识")
        self.assertEqual(self.checkpoint("checkpoints/0/load")["bond"], result)
        self.assertEqual(self.checkpoint("checkpoints/1/load")["bond"]["count"], 1)
        self.assertEqual(self.checkpoint("checkpoints/2/load")["bond"], result)

    def test_reject(self):
        for i, msg in enumerate(["请问"+IDEA[1]+"是什么意思？", "不要"+IDEA[1], "你好", "真棒，"+IDEA[1],
                                 "换个话题，"+IDEA[1], "我今天只想听故事"]):
            self.send(str(i), IDEA, message=msg)
        self.send("cut", IDEA, done=False)
        self.send("false", ("idea", IDEA[1], "影子邮局真有趣", "影子邮局"))
        self.send("cat", IDEA, target="neco_arc")
        self.assertEqual(self.progress()["bond"]["count"], 0)
        self.assertEqual(self.rows()[-1]["speaker_id"], "neco_arc")
        self.send("mute", IDEA, message="猫姬先别说话")
        self.assertEqual(self.rows()[-1]["speaker_id"], "arcueid")
        self.assertFalse(self.progress()["bond"]["count"])

    def test_atomic(self):
        db = self.core.database
        self.core.prepare_response(self.save, IDEA[1], "abort")
        db.discard_incomplete_teacher_turn(self.save, "abort")
        self.assertFalse(self.rows())
        self.core.prepare_response(self.save, IDEA[1], "fail")
        note = dict(zip(("kind", "player", "arcueid", "anchor"), IDEA))
        lines = [AssistantSegment(IDEA[2], JP, speaker_id="arcueid"),
                 AssistantSegment("猫", CAT, speaker_id="neco_arc", conversation_state={"note":note})]
        original = db.add_message

        def fail_second(*args, **kwargs):
            if args[7] == "neco_arc":
                raise ValueError()
            return original(*args, **kwargs)

        with patch.object(db, "add_message", side_effect=fail_second), self.assertRaises(ValueError):
            self.core.finish_response(self.save, IDEA[1], "fail", combine_segments(lines))
        self.assertFalse(db.notebook(self.save))

    def test_replay(self):
        events = self.send("voice", IDEA, voice=True)
        self.assertEqual([x["speaker_id"] for x in events if x["type"]=="tts.stream.started"], ["arcueid","neco_arc"])
        self.assertNotIn("replay_url", self.rows()[0])
        urls = [row["replay_url"] for row in self.rows()[1:]]
        self.checkpoint("checkpoints/1", "put")
        self.close()
        self.start()
        self.assertEqual(self.client.get(urls[0]).status_code, 200)
        self.checkpoint("checkpoints/1/load")
        self.assertEqual(self.client.get(urls[0]).status_code, 404)
        for row in self.rows()[1:]:
            r = self.client.get(row["replay_url"])
            self.assertEqual(r.content[:4], b"RIFF")
            self.assertEqual(self.calls[-1], {"speaker_id": row["speaker_id"], "text":row["tts_text"]})
        self.assertFalse(list(self.core.audio_dir.iterdir()))
        self.core.teacher_busy.add(self.save)
        self.assertEqual(self.client.get(row["replay_url"]).status_code, 409)

    def test_legacy_and_curry(self):
        db = self.core.database
        db.add_message(self.save, "legacy", "user", "旧档")
        db.add_message(self.save, "legacy", "assistant", "没有语音", speaker_id="neco_arc")
        self.checkpoint("checkpoints/1", "put")
        with db.connection:
            db.connection.execute("UPDATE teacher_checkpoints SET messages_json=json_remove(messages_json,'$[0].notebook_event','$[1].notebook_event')")
        self.checkpoint("checkpoints/1/load")
        self.assertNotIn("replay_url", self.rows()[-1])
        self.assertEqual(self.progress()["bond"]["stage"], "初识")
        self.send("food", ("idea","把咖喱做成会飞的地毯","咖喱地毯的流苏就用炸虾吧","咖喱"))
        self.assertEqual(self.progress()["bond"]["count"], 1)

    def test_abort_after_segment(self):
        class Paused(httpx.AsyncByteStream):
            async def __aiter__(self):
                yield response(IDEA, False, solo=True).content
                await asyncio.Event().wait()

        self.reply = httpx.Response(200, stream=Paused())
        with self.client.websocket_connect("/api/v2/chat") as socket:
            socket.send_json(dict(type="chat.send", request_id="cancel", message=IDEA[1],
                                  save_id=self.save, voice_enabled=False))
            while socket.receive_json()["type"] != "assistant.segment.completed":
                pass
            self.assertEqual(self.client.post("/api/v2/teacher/stop").status_code, 200)
        self.assertFalse(self.rows())
        self.assertEqual(self.progress()["bond"]["stage"], "初识")

    def test_segments_and_failure(self):
        tail = response(IDEA).text
        lead = response(("idea", "x", "第一段测试内容", "bad"), False, True).text
        data = httpx.Response(200, text=lead+tail)
        self.send("three", data, message=IDEA[1], voice=True)
        self.assertEqual([r["speaker_id"] for r in self.rows()[1:]], ["arcueid","arcueid","neco_arc"])
        self.assertEqual(len({r["replay_url"] for r in self.rows()[1:]}), 3)
        self.assertTrue(all(r["in_notebook"] for r in self.rows()))
        with patch.object(self.core, "light_response", side_effect=ValueError()):
            events = self.send("failed", SHARE, voice=True, message="再见")
            self.assertEqual(sum(e["type"]=="tts.failed" for e in events), 2)
            self.assertEqual(self.client.get(self.rows()[1]["replay_url"]).status_code, 503)
        self.assertFalse(self.rows()[-1]["in_notebook"])
        self.assertFalse(list(self.core.audio_dir.iterdir()))

    def test_invalid_evidence(self):
        for i, bad in enumerate([{"kind":"idea","player":IDEA[1],"arcueid":IDEA[2],"anchor":[]},
                                 {"kind":"idea","player":IDEA[1],"arcueid":"影子邮局代收猫粮","anchor":IDEA[3]},
                                 {"kind":"share","player":IDEA[1],"arcueid":IDEA[2],"anchor":IDEA[3]}]):
            line = AssistantSegment(IDEA[2], JP, speaker_id="arcueid", conversation_state={"note":bad})
            self.assertIsNone(notebook.settle([], IDEA[1], [line], str(i)))
        cut = response(IDEA).text.replace("data: [DONE]", 'data: {"choices":[{"finish_reason":"length"}]}\n\ndata: [DONE]')
        self.send("truncated", httpx.Response(200,text=cut), message=IDEA[1])
        self.assertFalse(self.progress()["bond"]["count"])
        self.send("ask", IDEA, message="我们"+IDEA[1]+"好不好？")
        self.assertEqual(self.progress()["bond"]["count"], 1)

    def test_legacy_header_repair(self):
        db = self.core.database
        db.add_message(self.save, "old", "user", "猫姬")
        db.add_message(self.save, "old", "assistant", "[猫姬] 轮到我了！", CAT, speaker_id="arcueid")
        row = self.rows()[-1]
        self.assertEqual(row["speaker_id"], "neco_arc")
        self.assertEqual(self.client.get(row["replay_url"]).status_code, 200)
        self.assertEqual(self.calls[-1]["speaker_id"], "neco_arc")
