"""Thread-capped ONNX Runtime Style-Bert-VITS2 (JP-Extra) engine for Windows."""
from __future__ import annotations

import io
import json
import os
import threading
import wave
from pathlib import Path
from typing import Any

import numpy as np
import onnxruntime as ort
from tokenizers import Tokenizer

from .jp_frontend import prepare_jp_inputs

SPEAKER_NAMES = {
    "arcueid": "爱尔奎特",
    "neco_arc": "猫姬",
    "ciel": "西耶尔",
}


class SpeakerUnavailableError(RuntimeError):
    def __init__(self, speaker_id: str, detail: str) -> None:
        super().__init__(detail)
        self.speaker_id = speaker_id
        self.detail = detail


def _make_session(model_path: Path, intra_threads: int = 4, inter_threads: int = 1) -> ort.InferenceSession:
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = max(1, intra_threads)
    opts.inter_op_num_threads = max(1, inter_threads)
    return ort.InferenceSession(str(model_path), sess_options=opts, providers=["CPUExecutionProvider"])


def _pcm16_wav_bytes(audio_float: np.ndarray, sample_rate: int) -> bytes:
    peak = float(np.max(np.abs(audio_float))) if audio_float.size else 0.0
    if peak > 1.0:
        audio_float = audio_float / peak
    pcm = np.clip(np.round(audio_float * 32767.0), -32768, 32767).astype(np.int16)
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(pcm.tobytes())
    return buf.getvalue()


class Sbv2LightEngine:
    def __init__(self, models_root: Path, intra_threads: int = 4, inter_threads: int = 1) -> None:
        self.models_root = models_root.resolve()
        self.intra_threads = intra_threads
        self.inter_threads = inter_threads
        self._lock = threading.Lock()
        self._tokenizer: Tokenizer | None = None
        self._bert_sess: ort.InferenceSession | None = None
        self._bert_input_names: list[str] = []
        self._speakers: dict[str, dict[str, Any]] = {}

    def _deberta_paths(self) -> tuple[Path, Path]:
        d = self.models_root / "deberta_jp"
        model = d / "model_int8.onnx"
        if not model.exists():
            model = d / "deberta.onnx"
        return model, d / "tokenizer.json"

    def _speaker_dir(self, speaker_id: str) -> Path:
        return self.models_root / speaker_id

    def speaker_status(self) -> dict[str, dict[str, Any]]:
        deberta_model, deberta_tok = self._deberta_paths()
        deberta_ok = deberta_model.exists() and deberta_tok.exists()
        status: dict[str, dict[str, Any]] = {}
        for speaker_id, label in SPEAKER_NAMES.items():
            sdir = self._speaker_dir(speaker_id)
            model_ok = (sdir / "model.onnx").exists()
            cfg_ok = (sdir / "config.json").exists()
            sv_ok = (sdir / "style_vectors.npy").exists() or (sdir / "style_vectors.json").exists()
            ready = deberta_ok and model_ok and cfg_ok and sv_ok
            if ready:
                reason = ""
            elif not deberta_ok:
                reason = "缺少共享日语 DeBERTa ONNX 文件（models/sbv2_light/deberta_jp/）。"
            else:
                reason = (
                    f"当前使用轻量离线语音（Style-Bert-VITS2 ONNX），{label}尚未训练轻量语音模型，"
                    "本次仅显示文字（可在设置中切回完整版 GPT-SoVITS 语音）。"
                )
            status[speaker_id] = {
                "speaker_id": speaker_id,
                "label": label,
                "available": ready,
                "reason": reason,
            }
        return status

    def _ensure_deberta(self) -> tuple[Tokenizer, ort.InferenceSession]:
        if self._tokenizer is not None and self._bert_sess is not None:
            return self._tokenizer, self._bert_sess
        model_path, tok_path = self._deberta_paths()
        if not model_path.exists() or not tok_path.exists():
            raise RuntimeError(f"Missing DeBERTa ONNX assets in {self.models_root / 'deberta_jp'}")
        self._tokenizer = Tokenizer.from_file(str(tok_path))
        self._bert_sess = _make_session(model_path, self.intra_threads, self.inter_threads)
        self._bert_input_names = [inp.name for inp in self._bert_sess.get_inputs()]
        return self._tokenizer, self._bert_sess

    def _ensure_speaker(self, speaker_id: str) -> dict[str, Any]:
        if speaker_id in self._speakers:
            return self._speakers[speaker_id]
        st = self.speaker_status().get(speaker_id)
        if not st or not st["available"]:
            detail = st["reason"] if st else f"轻量语音暂不支持角色 {speaker_id}。"
            raise SpeakerUnavailableError(speaker_id, detail)
        sdir = self._speaker_dir(speaker_id)
        cfg = json.loads((sdir / "config.json").read_text(encoding="utf-8"))
        sv_npy = sdir / "style_vectors.npy"
        if sv_npy.exists():
            style_vectors = np.load(str(sv_npy)).astype(np.float32)
        else:
            style_vectors = np.asarray(json.loads((sdir / "style_vectors.json").read_text(encoding="utf-8")), dtype=np.float32)
        sess = _make_session(sdir / "model.onnx", self.intra_threads, self.inter_threads)
        entry = {
            "session": sess,
            "config": cfg,
            "style_vectors": style_vectors,
            "sample_rate": int(cfg.get("data", {}).get("sampling_rate", 44100)),
            "add_blank": bool(cfg.get("data", {}).get("add_blank", True)),
        }
        self._speakers[speaker_id] = entry
        return entry

    def preload_available(self) -> None:
        with self._lock:
            deberta_model, deberta_tok = self._deberta_paths()
            if not (deberta_model.exists() and deberta_tok.exists()):
                return
            self._ensure_deberta()
            for spk, info in self.speaker_status().items():
                if info["available"]:
                    self._ensure_speaker(spk)

    def _extract_bert(self, bert_text: str, word2ph: list[int]) -> np.ndarray:
        tokenizer, bert_sess = self._ensure_deberta()
        # The fast tokenizer's default WordPiece segmentation collapses Japanese spans.
        enc = tokenizer.encode(list(bert_text), is_pretokenized=True)
        if len(enc.ids) != len(word2ph):
            raise ValueError("Japanese BERT tokens do not align with phoneme counts")
        input_ids = np.asarray([enc.ids], dtype=np.int64)
        attention_mask = np.asarray([enc.attention_mask], dtype=np.int64)
        token_type_ids = np.asarray([enc.type_ids], dtype=np.int64)
        all_inputs = {
            "input_ids": input_ids,
            "attention_mask": attention_mask,
            "token_type_ids": token_type_ids,
        }
        feed = {name: all_inputs[name] for name in self._bert_input_names}
        res = bert_sess.run(None, feed)[0]  # (seq_len, 1024)
        return np.repeat(res, word2ph, axis=0).T.astype(np.float32)  # (1024, ph_len)

    def synthesize(
        self,
        speaker_id: str,
        text: str,
        *,
        speed_factor: float = 1.0,
        sdp_ratio: float = 0.2,
        noise: float = 0.6,
        noise_w: float = 0.8,
        style_id: int = 0,
    ) -> bytes:
        cleaned_lines = [line.strip() for line in text.splitlines() if line.strip()]
        if not cleaned_lines:
            raise ValueError("text must not be empty")
        length_scale = max(0.5, min(2.0, 1.0 / max(speed_factor, 0.25)))
        with self._lock:
            spk = self._ensure_speaker(speaker_id)
            sr = spk["sample_rate"]
            add_blank = spk["add_blank"]
            style_vectors = spk["style_vectors"]
            sv = style_vectors[min(max(style_id, 0), len(style_vectors) - 1)]
            style_vec = np.expand_dims(sv, axis=0).astype(np.float32)
            sess: ort.InferenceSession = spk["session"]

            audios: list[np.ndarray] = []
            silence = np.zeros(int(sr * 0.25), dtype=np.float32)
            for idx, line in enumerate(cleaned_lines):
                bert_text, phones, tones, lang_ids, word2ph = prepare_jp_inputs(line, add_blank=add_blank)
                if not phones:
                    continue
                ja_bert = self._extract_bert(bert_text, word2ph)
                x_tst = np.asarray([phones], dtype=np.int64)
                x_tst_lengths = np.asarray([len(phones)], dtype=np.int64)
                sid = np.asarray([0], dtype=np.int64)
                tones_arr = np.asarray([tones], dtype=np.int64)
                lang_arr = np.asarray([lang_ids], dtype=np.int64)
                bert_arr = np.expand_dims(ja_bert, axis=0).astype(np.float32)
                out = sess.run(
                    None,
                    {
                        "x_tst": x_tst,
                        "x_tst_lengths": x_tst_lengths,
                        "sid": sid,
                        "tones": tones_arr,
                        "language": lang_arr,
                        "bert": bert_arr,
                        "style_vec": style_vec,
                        "length_scale": np.asarray(length_scale, dtype=np.float32),
                        "sdp_ratio": np.asarray(sdp_ratio, dtype=np.float32),
                        "noise_scale": np.asarray(noise, dtype=np.float32),
                        "noise_scale_w": np.asarray(noise_w, dtype=np.float32),
                    },
                )[0]
                wav = np.asarray(out, dtype=np.float32).reshape(-1)
                if idx > 0 and audios:
                    audios.append(silence)
                audios.append(wav)
            if not audios:
                raise ValueError("no speakable Japanese tokens in text")
            merged = np.concatenate(audios, axis=0)
            return _pcm16_wav_bytes(merged, sr)


def default_models_root() -> Path:
    configured = os.environ.get("ARCUEID_SBV2_MODELS_DIR")
    if configured:
        return Path(configured).resolve()
    return (Path(__file__).resolve().parents[2] / "models" / "sbv2_light").resolve()
