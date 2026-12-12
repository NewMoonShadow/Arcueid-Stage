"""Local voice model selection (additive lightweight SBV2 ONNX alongside existing GPT-SoVITS)."""
from __future__ import annotations

import asyncio
import json
import os
import subprocess
from dataclasses import replace
from pathlib import Path
from time import perf_counter
from typing import Any

import httpx
from fastapi import BackgroundTasks, HTTPException, Request

from .config import ROOT, Settings

VOICE_ENGINE_GPT_SOVITS = "gpt_sovits"
VOICE_ENGINE_SBV2_LIGHT = "sbv2_light"
VALID_VOICE_ENGINES = {VOICE_ENGINE_GPT_SOVITS, VOICE_ENGINE_SBV2_LIGHT}

SPEAKER_LABELS = {
    "arcueid": "爱尔奎特",
    "neco_arc": "猫姬",
    "ciel": "西耶尔",
}

GPT_SOVITS_MODELS = {
    "arcueid": "arcueid_utf8_v2pro",
    "neco_arc": "neco_arc_v2pro",
    "ciel": "ciel_fullclips_v2pro_20261005_e12_s8",
}

SBV2_LIGHT_MODELS = {
    "arcueid": "sbv2_light:arcueid",
    "neco_arc": "sbv2_light:neco_arc",
    "ciel": "sbv2_light:ciel",
}

_start_lock = asyncio.Lock()


def sbv2_models_root() -> Path:
    configured = os.environ.get("ARCUEID_SBV2_MODELS_DIR")
    if configured:
        return Path(configured).resolve()
    return (ROOT / "models" / "sbv2_light").resolve()


def sbv2_speaker_availability() -> dict[str, dict[str, Any]]:
    models_root = sbv2_models_root()
    deberta_dir = models_root / "deberta_jp"
    deberta_model = deberta_dir / "model_int8.onnx"
    if not deberta_model.exists():
        deberta_model = deberta_dir / "deberta.onnx"
    deberta_ok = deberta_model.exists() and (deberta_dir / "tokenizer.json").exists()
    runtime_ok = (ROOT / "runtime" / "sbv2-venv" / "Scripts" / "python.exe").exists()

    result: dict[str, dict[str, Any]] = {}
    for speaker_id, label in SPEAKER_LABELS.items():
        sdir = models_root / speaker_id
        model_ok = (sdir / "model.onnx").exists()
        cfg_ok = (sdir / "config.json").exists()
        sv_ok = (sdir / "style_vectors.npy").exists() or (sdir / "style_vectors.json").exists()
        ready = runtime_ok and deberta_ok and model_ok and cfg_ok and sv_ok
        if ready:
            reason = ""
        elif not runtime_ok:
            reason = "未检测到轻量语音运行环境（runtime/sbv2-venv），请先准备轻量推理环境或切回完整版 GPT-SoVITS。"
        elif not deberta_ok:
            reason = "缺少共享日语 DeBERTa ONNX 文件（models/sbv2_light/deberta_jp/），请先准备资源或切回完整版 GPT-SoVITS。"
        else:
            reason = (
                f"当前已切换为轻量离线语音（Style-Bert-VITS2 ONNX），{label}尚未训练轻量语音模型，"
                "本次仅显示文字（可在设置中切回完整版 GPT-SoVITS 语音）。"
            )
        result[speaker_id] = {
            "speaker_id": speaker_id,
            "label": label,
            "available": ready,
            "reason": reason,
        }
    return result


def resolve_voice_route(settings: Settings, speaker_id: str) -> tuple[str | None, str, str]:
    """Return (model_id, reason_code, user_notice) for the currently selected voice engine."""
    if speaker_id not in SPEAKER_LABELS:
        return None, "unknown_speaker", ""
    if settings.voice_engine != VOICE_ENGINE_SBV2_LIGHT:
        return GPT_SOVITS_MODELS[speaker_id], "", ""
    info = sbv2_speaker_availability()[speaker_id]
    if info["available"]:
        return SBV2_LIGHT_MODELS[speaker_id], "", ""
    return None, "speaker_not_supported_in_light_mode", info["reason"]


async def probe_http_health(url: str) -> bool:
    try:
        async with httpx.AsyncClient(timeout=1.5, trust_env=False) as client:
            resp = await client.get(url)
            return resp.is_success
    except Exception:
        return False


async def ensure_sbv2_light_running(settings: Settings) -> tuple[bool, str]:
    """Start the standalone Windows SBV2 ONNX server on demand when switching to sbv2_light."""
    health_url = f"{settings.sbv2_light_url}/health"
    if await probe_http_health(health_url):
        return True, "轻量离线语音服务已就绪。"
    async with _start_lock:
        if await probe_http_health(health_url):
            return True, "轻量离线语音服务已就绪。"
        script = ROOT / "voice" / "start-sbv2-light.ps1"
        if not script.exists():
            return False, "缺少 voice/start-sbv2-light.ps1 启动脚本。"
        sbv2_py = ROOT / "runtime" / "sbv2-venv" / "Scripts" / "python.exe"
        if not sbv2_py.exists():
            return False, "未找到轻量语音运行环境（runtime/sbv2-venv）。"
        try:
            proc = await asyncio.create_subprocess_exec(
                "powershell.exe",
                "-NoProfile",
                "-ExecutionPolicy",
                "Bypass",
                "-File",
                str(script),
                cwd=str(ROOT),
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            await asyncio.wait_for(proc.wait(), timeout=65.0)
            if proc.returncode != 0:
                return False, f"轻量语音服务启动失败（退出码 {proc.returncode}），请检查 .runtime/sbv2_light.stderr.log。"
        except asyncio.TimeoutError:
            if await probe_http_health(health_url):
                return True, "轻量离线语音服务已就绪。"
            return False, "轻量语音服务启动超时，请检查 .runtime/sbv2_light.stderr.log。"
        except Exception as exc:  # noqa: BLE001
            return False, f"无法启动轻量语音服务：{exc}"
        if await probe_http_health(health_url):
            return True, "轻量离线语音服务已启动并就绪。"
        return False, "轻量语音服务已退出或未响应健康检查。"


async def public_voice_settings(settings: Settings) -> dict[str, Any]:
    sbv2_speakers = sbv2_speaker_availability()
    sbv2_running = await probe_http_health(f"{settings.sbv2_light_url}/health")
    proxy_running = await probe_http_health(f"{settings.voice_url}/health")
    available_light = [v["label"] for v in sbv2_speakers.values() if v["available"]]
    missing_light = [v["label"] for v in sbv2_speakers.values() if not v["available"]]
    return {
        "voice_engine": settings.voice_engine,
        "sbv2_light_running": sbv2_running,
        "proxy_running": proxy_running,
        "engines": [
            {
                "id": VOICE_ENGINE_GPT_SOVITS,
                "label": "完整版语音（GPT-SoVITS v2Pro · 原链路，支持三角色）",
                "description": "沿用原有 WSL + GPT-SoVITS v2Pro 服务，支持爱尔奎特、猫姬、西耶尔全部语音。",
                "speakers": {
                    k: {"speaker_id": k, "label": label, "available": True, "reason": ""}
                    for k, label in SPEAKER_LABELS.items()
                },
            },
            {
                "id": VOICE_ENGINE_SBV2_LIGHT,
                "label": "轻量离线语音（Style-Bert-VITS2 ONNX · Windows 原生）",
                "description": (
                    f"纯 Windows CPU 离线推理，无需 WSL 或显卡，已支持全部角色（{'、'.join(available_light)}）。"
                    if not missing_light
                    else (
                        f"纯 Windows CPU 离线推理，无需 WSL 或显卡。当前已就绪：{'、'.join(available_light) or '无'}；"
                        f"暂未训练：{'、'.join(missing_light)}（未训练角色将仅显示文字并提示原因）。"
                    )
                ),
                "speakers": sbv2_speakers,
            },
        ],
        "active_speakers": (
            sbv2_speakers
            if settings.voice_engine == VOICE_ENGINE_SBV2_LIGHT
            else {
                k: {"speaker_id": k, "label": label, "available": True, "reason": ""}
                for k, label in SPEAKER_LABELS.items()
            }
        ),
    }


def _save_voice_engine(data_dir: Path, engine: str) -> None:
    path = data_dir / "voice_settings.json"
    tmp = path.with_suffix(".tmp")
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp.write_text(json.dumps({"voice_engine": engine}, ensure_ascii=False, indent=2), encoding="utf-8")
        os.replace(tmp, path)
    except OSError as exc:
        tmp.unlink(missing_ok=True)
        raise HTTPException(500, "无法保存语音模型配置，请检查数据目录写入权限。") from exc


def register_voice_settings(app, core) -> None:
    async def warm_light_voice(settings: Settings) -> None:
        started = perf_counter()
        try:
            ok, detail = await ensure_sbv2_light_running(settings)
        except OSError as exc:
            ok, detail = False, type(exc).__name__
        core.latency.record("tts.startup_warmup", "startup", success=ok, detail=detail,
                            total_ms=round((perf_counter() - started) * 1000, 1))

    @app.post("/api/v2/settings/voice/warmup", status_code=202)
    async def schedule_warmup(background: BackgroundTasks) -> dict[str, bool]:
        # Share the cold-start lock with the first real request, including on Core reuse.
        enabled = core.settings.voice_engine == VOICE_ENGINE_SBV2_LIGHT
        if enabled and not _start_lock.locked():
            background.add_task(warm_light_voice, core.settings)
        return {"enabled": enabled}

    @app.get("/api/v2/settings/voice")
    async def read_voice_settings():
        return await public_voice_settings(core.settings)

    @app.put("/api/v2/settings/voice")
    async def save_voice_settings(request: Request):
        if request.headers.get("origin") or request.headers.get("sec-fetch-site"):
            raise HTTPException(403, "请从游戏内设置窗口切换语音模型。")
        try:
            body = await request.json()
            if not isinstance(body, dict):
                raise ValueError
            engine = str(body.get("voice_engine", "")).strip()
            if engine not in VALID_VOICE_ENGINES:
                raise ValueError
        except (ValueError, TypeError):
            raise HTTPException(400, "无效的语音模型选项。") from None

        startup_note = ""
        if engine == VOICE_ENGINE_SBV2_LIGHT:
            speakers = sbv2_speaker_availability()
            if not any(v["available"] for v in speakers.values()):
                detail = speakers["arcueid"]["reason"]
                raise HTTPException(400, detail)
            ok, msg = await ensure_sbv2_light_running(core.settings)
            if not ok:
                raise HTTPException(503, msg)
            startup_note = msg

        _save_voice_engine(core.settings.data_dir, engine)
        core.settings = replace(core.settings, voice_engine=engine)
        data = await public_voice_settings(core.settings)
        message = startup_note or "语音模型已切换并保存。"
        if engine == VOICE_ENGINE_GPT_SOVITS and not data["proxy_running"]:
            message = "已保存完整版语音设置。请重新运行 Start.bat 启动 GPT-SoVITS 服务。"
        return {"ok": True, "message": message, **data}

    @app.post("/api/v2/settings/voice/test")
    async def test_voice_settings(request: Request):
        if request.headers.get("origin") or request.headers.get("sec-fetch-site"):
            raise HTTPException(403, "请从游戏内设置窗口测试语音模型。")
        try:
            body = await request.json()
            if not isinstance(body, dict):
                raise ValueError
            engine = str(body.get("voice_engine", core.settings.voice_engine)).strip()
            if engine not in VALID_VOICE_ENGINES:
                raise ValueError
        except (ValueError, TypeError):
            raise HTTPException(400, "无效的语音模型选项。") from None

        test_text = "おはよう！今日の声、ちゃんと聞こえてる？"
        started = perf_counter()
        if engine == VOICE_ENGINE_SBV2_LIGHT:
            ok, msg = await ensure_sbv2_light_running(core.settings)
            if not ok:
                return {"ok": False, "message": msg}
            model_id = SBV2_LIGHT_MODELS["arcueid"]
        else:
            model_id = GPT_SOVITS_MODELS["arcueid"]

        result = await core.synthesize(test_text, request_id="voice-settings-test", segment_index=0, model_id=model_id)
        elapsed_ms = round((perf_counter() - started) * 1000, 1)
        if not result.key:
            hint = (
                "请确认原版 WSL GPT-SoVITS 与语音代理（8766）已启动。"
                if engine == VOICE_ENGINE_GPT_SOVITS
                else "请检查 .runtime/sbv2_light.stderr.log。"
            )
            return {"ok": False, "message": f"爱尔奎特试听合成失败（{result.error or 'synthesis_failed'}）。{hint}"}
        label = "轻量离线语音（Style-Bert-VITS2 ONNX）" if engine == VOICE_ENGINE_SBV2_LIGHT else "完整版语音（GPT-SoVITS v2Pro）"
        return {
            "ok": True,
            "message": f"{label}测试成功（耗时 {elapsed_ms:.0f} ms），正在播放爱尔奎特试听。",
            "elapsed_ms": elapsed_ms,
            "audio_url": f"/api/v2/audio/{result.key}",
        }
