import asyncio
import io
import os
import secrets
from functools import lru_cache

import soundfile as sf
from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, Query, UploadFile
from fastapi.responses import HTMLResponse

import email_monitor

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
        "emailMonitoringConfigured": email_monitor.is_configured(),
    }


def _authenticated_user_id(authorization: str | None = Header(default=None)) -> str:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(status_code=401, detail="Missing Firebase ID token")

    token = authorization.split(" ", 1)[1].strip()
    try:
        import firebase_admin
        from firebase_admin import auth

        try:
            firebase_admin.get_app()
        except ValueError:
            options = {}
            project_id = os.getenv("FIREBASE_PROJECT_ID")
            if project_id:
                options["projectId"] = project_id
            firebase_admin.initialize_app(options=options)
        claims = auth.verify_id_token(token, check_revoked=True)
        return claims["uid"]
    except Exception as error:
        raise HTTPException(status_code=401, detail="Invalid Firebase ID token") from error


@app.post("/email/connect")
def begin_email_connection(user_id: str = Depends(_authenticated_user_id)):
    if not email_monitor.is_configured():
        raise HTTPException(status_code=503, detail="Gmail monitoring is not configured")
    try:
        return {"authorizationUrl": email_monitor.create_authorization_url(user_id)}
    except Exception as error:
        raise HTTPException(status_code=503, detail="Could not start Gmail authorization") from error


@app.get("/email/callback", response_class=HTMLResponse)
def finish_email_connection(state: str, code: str | None = None, error: str | None = None):
    if error:
        return HTMLResponse(
            "<h2>Gmail was not connected</h2><p>You can close this page and return to the app.</p>",
            status_code=400,
        )
    if not code:
        raise HTTPException(status_code=400, detail="Missing OAuth authorization code")
    try:
        email_monitor.complete_authorization(state, code)
    except Exception as exception:
        raise HTTPException(status_code=400, detail="Gmail authorization failed") from exception
    return HTMLResponse(
        "<h2>Gmail connected</h2><p>Return to the app to request a seven-day summary.</p>"
    )


@app.get("/email/status")
def get_email_status(user_id: str = Depends(_authenticated_user_id)):
    return email_monitor.account_status(user_id)


@app.get("/email/summaries")
def get_email_summaries(
    limit: int = Query(default=30, ge=1, le=50),
    user_id: str = Depends(_authenticated_user_id),
):
    return {"items": email_monitor.list_summaries(user_id, limit)}


@app.get("/email/summary-request/status")
def get_summary_request_status(user_id: str = Depends(_authenticated_user_id)):
    return email_monitor.summary_request_status(user_id)


@app.post("/email/summaries/request")
def request_email_summary(user_id: str = Depends(_authenticated_user_id)):
    try:
        return email_monitor.request_seven_day_summary(user_id)
    except ValueError as error:
        raise HTTPException(status_code=400, detail=str(error)) from error
    except Exception as error:
        raise HTTPException(status_code=503, detail="Could not send confirmation email") from error


@app.get("/email/confirm", response_class=HTMLResponse)
def show_email_confirmation():
    nonce = secrets.token_urlsafe(18)
    headers = {
        "Referrer-Policy": "no-referrer",
        "Cache-Control": "no-store",
        "Content-Security-Policy": (
            f"default-src 'none'; script-src 'nonce-{nonce}'; "
            "form-action 'self'; base-uri 'none'; frame-ancestors 'none'"
        ),
    }
    return HTMLResponse(
        "<html><head><meta name='referrer' content='no-referrer'></head><body>"
        "<h2>Xác nhận tóm tắt email</h2>"
        "<p>Chỉ sau khi xác nhận, ứng dụng mới đọc email Inbox trong 7 ngày gần nhất.</p>"
        "<form id='confirm-form' method='post' action='/email/confirm'>"
        "<input type='hidden' id='token' name='token'>"
        "<button type='submit'>Xác nhận và tạo tóm tắt</button></form>"
        f"<script nonce='{nonce}'>document.getElementById('confirm-form')"
        ".addEventListener('submit', function(event) {"
        "const token = window.location.hash.substring(1);"
        "if (token.length < 20 || token.length > 200) {"
        "document.body.insertAdjacentText('beforeend', ' Liên kết không hợp lệ.');"
        "event.preventDefault(); return;}"
        "document.getElementById('token').value = token;});"
        "</script>"
        "</body></html>",
        headers=headers,
    )


@app.post("/email/confirm", response_class=HTMLResponse)
def confirm_email_summary(token: str = Form(min_length=20, max_length=200)):
    headers = {"Referrer-Policy": "no-referrer", "Cache-Control": "no-store"}
    try:
        result = email_monitor.confirm_seven_day_summary(token)
    except ValueError:
        return HTMLResponse(
            "<html><head><meta name='referrer' content='no-referrer'></head>"
            "<body><h2>Liên kết không hợp lệ hoặc đã hết hạn</h2>"
            "<p>Hãy yêu cầu một bản tóm tắt mới trong ứng dụng.</p></body></html>",
            status_code=400,
            headers=headers,
        )
    except Exception:
        return HTMLResponse(
            "<html><head><meta name='referrer' content='no-referrer'></head>"
            "<body><h2>Không thể tạo bản tóm tắt</h2>"
            "<p>Hãy thử lại trong ứng dụng.</p></body></html>",
            status_code=503,
            headers=headers,
        )
    limited_message = (
        " Chỉ 100 email mới nhất được xử lý để bảo vệ hạn mức Gmail."
        if result["limited"]
        else ""
    )
    return HTMLResponse(
        "<html><head><meta name='referrer' content='no-referrer'></head><body>"
        "<h2>Đã xác nhận</h2>"
        f"<p>Đã tạo tóm tắt cho {result['summaryCount']} email trong Inbox "
        f"7 ngày gần nhất.{limited_message}</p>"
        "<p>Quay lại ứng dụng để xem kết quả.</p></body></html>",
        headers=headers,
    )


@app.delete("/email/connection")
def remove_email_connection(user_id: str = Depends(_authenticated_user_id)):
    email_monitor.disconnect(user_id)
    return {"disconnected": True}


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
