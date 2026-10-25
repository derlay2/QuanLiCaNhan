# Quan Ly Ca Nhan backend

FastAPI backend for local speech recognition and Gmail Inbox summaries.

## Gmail monitoring

Gmail uses a separate Google OAuth consent flow with only the `gmail.readonly`
scope. The user must request a summary in the app; Resend then sends a
confirmation email to the connected Gmail address. The one-use link expires in
15 minutes. The backend does not fetch message bodies until the link is
confirmed. It then summarizes Inbox messages from the last seven days, up to
100 messages per request, using a local extractive summarizer. Raw bodies are
not stored or sent to a generative AI API. Only sender, subject, received time,
and summaries are retained, with at most 100 summaries per account. OAuth
tokens are encrypted in SQLite.

Create a Google Cloud OAuth client of type **Web application**. Add this exact
redirect URL to its authorized redirect URIs:

```text
https://YOUR_PUBLIC_BACKEND/email/callback
```

Enable the Gmail API for the Google Cloud project. Configure the OAuth consent
screen and add test users while the app is in testing mode. Because Gmail
readonly is a restricted scope, public production use may require Google's
verification and security review.

Set these environment variables in the hosting service (never commit their
values):

```text
GOOGLE_OAUTH_CLIENT_ID=...
GOOGLE_OAUTH_CLIENT_SECRET=...
PUBLIC_BASE_URL=https://YOUR_PUBLIC_BACKEND
FIREBASE_PROJECT_ID=quanlicanhan-dfcc0
EMAIL_ENCRYPTION_KEY=...
EMAIL_DATABASE_PATH=/persistent-data/email_monitor.sqlite3
RESEND_API_KEY=...
EMAIL_FROM=Quan Ly Ca Nhan <no-reply@your-verified-domain.com>
ENABLE_SPEECH_MODEL=false
```

Verify the sender domain/address in Resend before sending confirmation emails.

### Render setup

Create a **Web Service** from the GitHub repository with:

- Root Directory: `backend`
- Runtime: `Python 3`
- Build Command: `pip install -r requirements-email.txt`
- Start Command: `uvicorn main:app --host 0.0.0.0 --port $PORT --workers 1`

Attach a persistent disk mounted at `/var/data`, then set
`EMAIL_DATABASE_PATH=/var/data/email_monitor.sqlite3`. Render's ephemeral
filesystem is not suitable for this SQLite database across restarts.

Generate an encryption key once and keep it stable across deployments:

```powershell
.\.venv\Scripts\python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())"
```

Use a persistent disk for `EMAIL_DATABASE_PATH`, and provide Firebase Admin
Application Default Credentials to the backend so it can verify Firebase ID
tokens. The current SQLite setup expects a single backend instance; multiple
instances need a shared database and coordinated storage:

```powershell
uvicorn main:app --host 0.0.0.0 --port 8000 --workers 1
```

The backend must be reachable over HTTPS for a real deployment and OAuth
callback. Summaries are generated only after an explicit request and email
confirmation.

When the Android emulator calls a local backend through `10.0.2.2`, that URL
only routes app API requests to the development computer. Google OAuth still
redirects to `PUBLIC_BASE_URL`; for local Gmail authorization, use an HTTPS
tunnel to the backend and register that tunnel's callback URL in the OAuth
client.

## Speech recognition

## Install

Use Python 3.10 or newer. Install the dependencies:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

The speech model loads during startup when `ENABLE_SPEECH_MODEL=true` (the
default). The first startup can take longer; set `PHOWHISPER_MODEL` to choose a
different model.

## Run

```powershell
uvicorn main:app --host 0.0.0.0 --port 8000
```

Check `http://127.0.0.1:8000/health`. The response includes `"ready": true` when the model is loaded.

For USB testing on Android, create a reverse port mapping before launching Flutter:

```powershell
adb reverse tcp:8001 tcp:8000
```

The Flutter app then uses `http://127.0.0.1:8001/transcribe`. For a physical
phone over Wi-Fi, use the computer's LAN IP instead, for example
`http://192.168.1.20:8000/transcribe`.
