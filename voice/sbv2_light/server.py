"""Local FastAPI server for the lightweight Style-Bert-VITS2 ONNX voice engine (port 9885)."""
from __future__ import annotations

import logging
import os
from time import perf_counter
from contextlib import asynccontextmanager
from typing import Any

import uvicorn
from fastapi import FastAPI, HTTPException, Response
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

from .engine import Sbv2LightEngine, SpeakerUnavailableError, default_models_root

_engine: Sbv2LightEngine | None = None


def get_engine() -> Sbv2LightEngine:
    global _engine
    if _engine is None:
        intra = int(os.environ.get("ARCUEID_SBV2_INTRA_THREADS", "4"))
        inter = int(os.environ.get("ARCUEID_SBV2_INTER_THREADS", "1"))
        _engine = Sbv2LightEngine(default_models_root(), intra_threads=intra, inter_threads=inter)
    return _engine


@asynccontextmanager
async def lifespan(_app: FastAPI):
    engine = get_engine()
    engine.preload_available()
    # Exercise the Japanese frontend and each ONNX session before reporting ready.
    # Discard the WAV locally; no player, conversation or dialogue cache is involved.
    logger = logging.getLogger("uvicorn.error")
    for speaker, info in engine.speaker_status().items():
        if not info["available"]:
            continue
        started = perf_counter()
        try:
            engine.synthesize(speaker, "おはよう。")
        except Exception:
            logger.exception("Voice warmup failed for %s; real requests can retry", speaker)
        else:
            logger.info("Warmed %s in %.0f ms", speaker, (perf_counter() - started) * 1000)
    yield


app = FastAPI(title="Arcueid SBV2 Lightweight Voice Service", lifespan=lifespan)


class LightTtsRequest(BaseModel):
    speaker_id: str = Field(default="arcueid", min_length=1, max_length=32)
    text: str = Field(min_length=1, max_length=2000)
    speed_factor: float = Field(default=1.0, ge=0.5, le=2.0)
    sdp_ratio: float = Field(default=0.2, ge=0.0, le=1.0)
    noise: float = Field(default=0.6, ge=0.0, le=1.5)
    noise_w: float = Field(default=0.8, ge=0.0, le=1.5)
    style_id: int = Field(default=0, ge=0)


@app.get("/health")
async def health() -> dict[str, Any]:
    engine = get_engine()
    speakers = engine.speaker_status()
    available = [k for k, v in speakers.items() if v["available"]]
    missing = [k for k, v in speakers.items() if not v["available"]]
    return {
        "status": "ok",
        "engine": "sbv2_light",
        "models_root": str(engine.models_root),
        "available_speakers": available,
        "missing_speakers": missing,
        "speakers": speakers,
    }


@app.post("/tts")
async def tts(request: LightTtsRequest) -> Response:
    engine = get_engine()
    try:
        wav_bytes = engine.synthesize(
            speaker_id=request.speaker_id,
            text=request.text,
            speed_factor=request.speed_factor,
            sdp_ratio=request.sdp_ratio,
            noise=request.noise,
            noise_w=request.noise_w,
            style_id=request.style_id,
        )
    except SpeakerUnavailableError as exc:
        return JSONResponse(
            status_code=422,
            content={
                "code": "speaker_not_available",
                "speaker_id": exc.speaker_id,
                "detail": exc.detail,
            },
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=500, detail=f"sbv2_light failed: {exc}") from exc
    return Response(content=wav_bytes, media_type="audio/wav")


def main() -> None:
    host = os.environ.get("ARCUEID_SBV2_HOST", "127.0.0.1")
    port = int(os.environ.get("ARCUEID_SBV2_PORT", "9885"))
    uvicorn.run(app, host=host, port=port, log_level="info")


if __name__ == "__main__":
    main()
