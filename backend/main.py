import asyncio
import io
import os
from functools import lru_cache

import soundfile as sf
from fastapi import FastAPI, File, HTTPException, UploadFile

MODEL_NAME = os.getenv("PHOWHISPER_MODEL", "vinai/PhoWhisper-small")

app = FastAPI(title="Quan ly ca nhan Speech API")


@lru_cache(maxsize=1)
def get_transcriber():
    from transformers import pipeline

    return pipeline("automatic-speech-recognition", model=MODEL_NAME)


@app.on_event("startup")
async def warm_up_model():
    if os.getenv("ENABLE_SPEECH_MODEL", "true").lower() == "true":
        await asyncio.to_thread(get_transcriber)


@app.get("/health")
def health():
    speech_enabled = os.getenv("ENABLE_SPEECH_MODEL", "true").lower() == "true"
    return {
        "status": "ok",
        "model": MODEL_NAME,
        "ready": not speech_enabled or get_transcriber.cache_info().currsize > 0,
    }


def transcribe_samples(transcriber, samples, sample_rate):
    import torch

    with torch.inference_mode():
        return transcriber(
            {"raw": samples, "sampling_rate": sample_rate},
            generate_kwargs={
                "language": "vi",
                "task": "transcribe",
                "max_new_tokens": 128,
            },
        )


@app.post("/transcribe")
async def transcribe(audio: UploadFile = File(...)):
    if audio.content_type not in {"audio/wav", "audio/x-wav", "application/octet-stream"}:
        raise HTTPException(status_code=415, detail="Chi ho tro file WAV")

    audio_bytes = await audio.read()
    if not audio_bytes:
        raise HTTPException(status_code=400, detail="File am thanh rong")

    try:
        samples, sample_rate = sf.read(io.BytesIO(audio_bytes), dtype="float32")
        result = await asyncio.to_thread(
            transcribe_samples,
            get_transcriber(),
            samples,
            sample_rate,
        )
    except Exception as error:
        raise HTTPException(status_code=500, detail="Khong the nhan dien am thanh") from error

    return {"text": result["text"].strip()}
