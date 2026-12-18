# PhoWhisper local API

This FastAPI service is used only for Vietnamese speech transcription. Gmail
notification capture and seven-day digests run locally in the Android app and
do not depend on this backend.

## Install

Use Python 3.10 or newer:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

## Run

The server loads `vinai/PhoWhisper-small` at startup by default. This model
requires substantially more memory than a 512 MB free web instance. To run the
API without loading speech recognition, set `ENABLE_SPEECH_MODEL=false`; the
transcription endpoint will then be unavailable.

```powershell
uvicorn main:app --host 0.0.0.0 --port 8000
```

Check `http://127.0.0.1:8000/health` for status.

Endpoint: `POST /transcribe`, nhan file WAV qua multipart (field `audio`).

**Luu y:** app Flutter hien tai chua goi endpoint nay; nhan dang giong noi tren
may dung `speech_to_text`. Khi tich hop, app se can them cau hinh mang cho dia
chi cuc bo (hoac dung HTTPS), vi ban release khong cho phep HTTP thuong.
