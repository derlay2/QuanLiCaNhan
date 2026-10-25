import base64
import hashlib
import html
import json
import os
import re
import secrets
import sqlite3
import urllib.error
import urllib.parse
import urllib.request
from collections import Counter
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from email.utils import parseaddr
from html.parser import HTMLParser
from pathlib import Path

from cryptography.fernet import Fernet
from google.auth.transport.requests import Request
from google.oauth2.credentials import Credentials
from googleapiclient.discovery import build
from google_auth_oauthlib.flow import Flow

GMAIL_SCOPE = "https://www.googleapis.com/auth/gmail.readonly"
SCOPES = [GMAIL_SCOPE]


def _database_path() -> Path:
    return Path(os.getenv("EMAIL_DATABASE_PATH", "data/email_monitor.sqlite3"))


@contextmanager
def _connect():
    path = _database_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    connection = sqlite3.connect(path, timeout=20)
    try:
        connection.row_factory = sqlite3.Row
        connection.execute("PRAGMA journal_mode=WAL")
        connection.executescript(
            """
            CREATE TABLE IF NOT EXISTS gmail_accounts (
                user_id TEXT PRIMARY KEY,
                encrypted_credentials BLOB NOT NULL,
                email_address TEXT NOT NULL DEFAULT '',
                history_id TEXT,
                linked_at TEXT NOT NULL,
                last_checked_at TEXT,
                last_error TEXT
            );
            CREATE TABLE IF NOT EXISTS gmail_oauth_states (
                state TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                expires_at INTEGER NOT NULL
            );
            CREATE TABLE IF NOT EXISTS email_summaries (
                user_id TEXT NOT NULL,
                message_id TEXT NOT NULL,
                sender TEXT NOT NULL,
                subject TEXT NOT NULL,
                received_at TEXT,
                summary TEXT NOT NULL,
                confirmation_id TEXT,
                PRIMARY KEY (user_id, message_id)
            );
            CREATE TABLE IF NOT EXISTS summary_requests (
                token_hash TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                created_at TEXT NOT NULL,
                expires_at INTEGER NOT NULL,
                status TEXT NOT NULL,
                summary_count INTEGER NOT NULL DEFAULT 0
            );
            """
        )
        account_columns = {
            row["name"]
            for row in connection.execute("PRAGMA table_info(gmail_accounts)")
        }
        if "email_address" not in account_columns:
            connection.execute(
                "ALTER TABLE gmail_accounts ADD COLUMN email_address TEXT NOT NULL DEFAULT ''"
            )
        summary_columns = {
            row["name"]
            for row in connection.execute("PRAGMA table_info(email_summaries)")
        }
        if "confirmation_id" not in summary_columns:
            connection.execute(
                "ALTER TABLE email_summaries ADD COLUMN confirmation_id TEXT"
            )
        yield connection
        connection.commit()
    except Exception:
        connection.rollback()
        raise
    finally:
        connection.close()


def _fernet() -> Fernet:
    key = os.getenv("EMAIL_ENCRYPTION_KEY")
    if not key:
        raise RuntimeError("EMAIL_ENCRYPTION_KEY is not configured")
    return Fernet(key.encode("ascii"))


def is_configured() -> bool:
    return all(
        os.getenv(key)
        for key in (
            "EMAIL_ENCRYPTION_KEY",
            "GOOGLE_OAUTH_CLIENT_ID",
            "GOOGLE_OAUTH_CLIENT_SECRET",
            "PUBLIC_BASE_URL",
            "RESEND_API_KEY",
            "EMAIL_FROM",
        )
    )


def _client_config() -> dict:
    return {
        "web": {
            "client_id": os.environ["GOOGLE_OAUTH_CLIENT_ID"],
            "client_secret": os.environ["GOOGLE_OAUTH_CLIENT_SECRET"],
            "auth_uri": "https://accounts.google.com/o/oauth2/auth",
            "token_uri": "https://oauth2.googleapis.com/token",
            "redirect_uris": [_redirect_uri()],
        }
    }


def _redirect_uri() -> str:
    return f"{os.environ['PUBLIC_BASE_URL'].rstrip('/')}/email/callback"


def create_authorization_url(user_id: str) -> str:
    if not is_configured():
        raise RuntimeError("Gmail monitoring is not configured on this server")

    state = secrets.token_urlsafe(32)
    flow = Flow.from_client_config(
        _client_config(), scopes=SCOPES, state=state, redirect_uri=_redirect_uri()
    )
    authorization_url, _ = flow.authorization_url(
        access_type="offline",
        include_granted_scopes="true",
        prompt="consent",
    )
    with _connect() as connection:
        connection.execute(
            "INSERT INTO gmail_oauth_states(state, user_id, expires_at) VALUES (?, ?, ?)",
            (state, user_id, int(datetime.now(timezone.utc).timestamp()) + 600),
        )
        connection.execute(
            "DELETE FROM gmail_oauth_states WHERE expires_at < ?",
            (int(datetime.now(timezone.utc).timestamp()),),
        )
    return authorization_url


def complete_authorization(state: str, code: str) -> str:
    now = int(datetime.now(timezone.utc).timestamp())
    with _connect() as connection:
        row = connection.execute(
            "SELECT user_id FROM gmail_oauth_states WHERE state = ? AND expires_at >= ?",
            (state, now),
        ).fetchone()
        if row is None:
            raise ValueError("OAuth state is invalid or expired")
        user_id = row["user_id"]
        connection.execute("DELETE FROM gmail_oauth_states WHERE state = ?", (state,))

    flow = Flow.from_client_config(
        _client_config(), scopes=SCOPES, state=state, redirect_uri=_redirect_uri()
    )
    flow.fetch_token(code=code)
    credentials = flow.credentials
    if not credentials.refresh_token:
        raise ValueError("Google did not return a refresh token; revoke access and retry")

    service = _gmail_service(credentials)
    profile = service.users().getProfile(userId="me").execute()
    encrypted = _fernet().encrypt(credentials.to_json().encode("utf-8"))
    with _connect() as connection:
        connection.execute(
            """
            INSERT INTO gmail_accounts
                (user_id, encrypted_credentials, email_address, history_id, linked_at)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(user_id) DO UPDATE SET
                encrypted_credentials = excluded.encrypted_credentials,
                email_address = excluded.email_address,
                history_id = excluded.history_id,
                linked_at = excluded.linked_at,
                last_error = NULL
            """,
            (
                user_id,
                encrypted,
                profile.get("emailAddress", ""),
                str(profile.get("historyId", "")),
                datetime.now(timezone.utc).isoformat(),
            ),
        )
    return user_id


class _TextExtractor(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.parts: list[str] = []
        self._hidden = 0

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if tag in {"script", "style", "head"}:
            self._hidden += 1
        elif tag in {"br", "p", "div", "li"} and not self._hidden:
            self.parts.append(" ")

    def handle_endtag(self, tag: str) -> None:
        if tag in {"script", "style", "head"} and self._hidden:
            self._hidden -= 1
        elif tag in {"p", "div", "li"} and not self._hidden:
            self.parts.append(" ")

    def handle_data(self, data: str) -> None:
        if not self._hidden:
            self.parts.append(data)


def _decode_part(data: str) -> str:
    padding = "=" * (-len(data) % 4)
    decoded = base64.urlsafe_b64decode(data + padding)
    return decoded.decode("utf-8", errors="replace")


def _body_from_payload(payload: dict) -> str:
    plain_parts: list[str] = []
    html_parts: list[str] = []
    stack = [payload]
    while stack:
        part = stack.pop()
        mime_type = part.get("mimeType", "")
        data = part.get("body", {}).get("data")
        if data:
            try:
                body = _decode_part(data)
                if mime_type == "text/plain":
                    plain_parts.append(body)
                elif mime_type == "text/html":
                    html_parts.append(body)
            except (ValueError, UnicodeError):
                pass
        stack.extend(part.get("parts", []))

    if plain_parts:
        return "\n".join(plain_parts)
    if html_parts:
        parser = _TextExtractor()
        parser.feed("\n".join(html_parts))
        return html.unescape(" ".join(parser.parts))
    return ""


def summarize_text(text: str, max_sentences: int = 3) -> str:
    normalized = re.sub(r"\s+", " ", text).strip()
    if not normalized:
        return "Email không có nội dung văn bản để tóm tắt."

    sentences = [
        sentence.strip(" \t\r\n-•")
        for sentence in re.split(r"(?<=[.!?])\s+|\n+", text)
        if len(sentence.strip()) >= 20
    ]
    if not sentences:
        return normalized[:360] + ("…" if len(normalized) > 360 else "")

    words = re.findall(r"[\wÀ-ỹ]{3,}", normalized.lower(), flags=re.UNICODE)
    frequencies = Counter(words)
    max_frequency = max(frequencies.values(), default=1)

    def score(sentence: str) -> float:
        sentence_words = re.findall(r"[\wÀ-ỹ]{3,}", sentence.lower(), flags=re.UNICODE)
        if not sentence_words:
            return 0.0
        return sum(frequencies[word] / max_frequency for word in sentence_words) / (
            len(sentence_words) ** 0.5
        )

    selected = sorted(
        sorted(enumerate(sentences), key=lambda item: score(item[1]), reverse=True)[
            :max_sentences
        ]
    )
    return " ".join(sentence for _, sentence in selected)


def _header(payload: dict, name: str) -> str:
    for header in payload.get("headers", []):
        if header.get("name", "").lower() == name.lower():
            return header.get("value", "")
    return ""


def _credentials_for(account: sqlite3.Row) -> Credentials:
    raw = _fernet().decrypt(account["encrypted_credentials"]).decode("utf-8")
    credentials = Credentials.from_authorized_user_info(json.loads(raw), SCOPES)
    if credentials.expired and credentials.refresh_token:
        credentials.refresh(Request())
        encrypted = _fernet().encrypt(credentials.to_json().encode("utf-8"))
        with _connect() as connection:
            connection.execute(
                "UPDATE gmail_accounts SET encrypted_credentials = ? WHERE user_id = ?",
                (encrypted, account["user_id"]),
            )
    return credentials


def _gmail_service(credentials: Credentials):
    return build("gmail", "v1", credentials=credentials, cache_discovery=False)


def _store_message(
    user_id: str, message_id: str, message: dict, confirmation_id: str
) -> None:
    payload = message.get("payload", {})
    headers = payload.get("headers", [])
    sender = _header({"headers": headers}, "From")
    sender = parseaddr(sender)[1] or sender or "Người gửi không rõ"
    subject = _header({"headers": headers}, "Subject") or "(Không có tiêu đề)"
    internal_date = message.get("internalDate")
    received_at = (
        datetime.fromtimestamp(int(internal_date) / 1000, timezone.utc).isoformat()
        if internal_date
        else None
    )
    summary = summarize_text(_body_from_payload(payload)[:50_000])
    with _connect() as connection:
        connection.execute(
            """
            INSERT OR IGNORE INTO email_summaries
                (user_id, message_id, sender, subject, received_at, summary, confirmation_id)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(user_id, message_id) DO UPDATE SET
                sender = excluded.sender,
                subject = excluded.subject,
                received_at = excluded.received_at,
                summary = excluded.summary,
                confirmation_id = excluded.confirmation_id
            """,
            (
                user_id,
                message_id,
                sender,
                subject,
                received_at,
                summary,
                confirmation_id,
            ),
        )
        connection.execute(
            """
            DELETE FROM email_summaries
            WHERE user_id = ? AND message_id NOT IN (
                SELECT message_id FROM email_summaries
                WHERE user_id = ? ORDER BY received_at DESC LIMIT 100
            )
            """,
            (user_id, user_id),
        )


def _send_confirmation_email(recipient: str, token: str, expires_at: int) -> None:
    confirmation_url = (
        f"{os.environ['PUBLIC_BASE_URL'].rstrip('/')}/email/confirm#{token}"
    )
    expiry = datetime.fromtimestamp(expires_at, timezone.utc).astimezone().strftime(
        "%H:%M %d/%m/%Y"
    )
    payload = {
        "from": os.environ["EMAIL_FROM"],
        "to": [recipient],
        "subject": "Xác nhận yêu cầu tóm tắt Gmail 7 ngày",
        "text": (
            "Có yêu cầu tóm tắt email Inbox 7 ngày gần nhất cho tài khoản của bạn.\n\n"
            f"Xác nhận tại: {confirmation_url}\n\n"
            f"Liên kết dùng một lần và hết hạn lúc {expiry}. "
            "Nếu bạn không yêu cầu, hãy bỏ qua email này; thư sẽ không được đọc."
        ),
        "html": (
            "<p>Có yêu cầu tóm tắt email Inbox 7 ngày gần nhất cho tài khoản của bạn.</p>"
            f'<p><a href="{html.escape(confirmation_url, quote=True)}">'
            "Xác nhận và tạo bản tóm tắt</a></p>"
            f"<p>Liên kết dùng một lần và hết hạn lúc {html.escape(expiry)}. "
            "Nếu bạn không yêu cầu, hãy bỏ qua email này; thư sẽ không được đọc.</p>"
        ),
    }
    request = urllib.request.Request(
        "https://api.resend.com/emails",
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {os.environ['RESEND_API_KEY']}",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            if response.status >= 300:
                raise RuntimeError("Resend could not send the confirmation email")
    except urllib.error.HTTPError as error:
        detail = error.read(1000).decode("utf-8", errors="replace")
        raise RuntimeError(f"Resend rejected the email: {detail}") from error


def request_seven_day_summary(user_id: str) -> dict:
    now = int(datetime.now(timezone.utc).timestamp())
    with _connect() as connection:
        account = connection.execute(
            "SELECT email_address FROM gmail_accounts WHERE user_id = ?",
            (user_id,),
        ).fetchone()
        if account is None or not account["email_address"]:
            raise ValueError("Connect a Gmail account before requesting a summary")
        pending = connection.execute(
            """
            SELECT expires_at FROM summary_requests
            WHERE user_id = ? AND status IN ('pending', 'processing') AND expires_at > ?
            ORDER BY created_at DESC LIMIT 1
            """,
            (user_id, now),
        ).fetchone()
        if pending is not None:
            return {
                "sent": True,
                "expiresAt": pending["expires_at"],
                "alreadyPending": True,
            }

        raw_token = secrets.token_urlsafe(32)
        token_hash = hashlib.sha256(raw_token.encode("ascii")).hexdigest()
        expires_at = now + 15 * 60
        connection.execute(
            """
            INSERT INTO summary_requests
                (token_hash, user_id, created_at, expires_at, status)
            VALUES (?, ?, ?, ?, 'pending')
            """,
            (
                token_hash,
                user_id,
                datetime.now(timezone.utc).isoformat(),
                expires_at,
            ),
        )

    try:
        _send_confirmation_email(account["email_address"], raw_token, expires_at)
    except Exception:
        with _connect() as connection:
            connection.execute(
                "UPDATE summary_requests SET status = 'send_failed' WHERE token_hash = ?",
                (token_hash,),
            )
        raise
    return {"sent": True, "expiresAt": expires_at, "alreadyPending": False}


def summary_request_status(user_id: str) -> dict:
    now = int(datetime.now(timezone.utc).timestamp())
    with _connect() as connection:
        request = connection.execute(
            """
            SELECT created_at, expires_at, status, summary_count
            FROM summary_requests WHERE user_id = ?
            ORDER BY created_at DESC LIMIT 1
            """,
            (user_id,),
        ).fetchone()
    if request is None:
        return {"status": "none", "summaryCount": 0}
    status = request["status"]
    if status == "pending" and request["expires_at"] <= now:
        status = "expired"
    return {
        "status": status,
        "createdAt": request["created_at"],
        "expiresAt": request["expires_at"],
        "summaryCount": request["summary_count"],
    }


def confirmation_link_is_valid(raw_token: str) -> bool:
    token_hash = hashlib.sha256(raw_token.encode("utf-8")).hexdigest()
    now = int(datetime.now(timezone.utc).timestamp())
    with _connect() as connection:
        request = connection.execute(
            """
            SELECT 1 FROM summary_requests
            WHERE token_hash = ? AND status = 'pending' AND expires_at > ?
            """,
            (token_hash, now),
        ).fetchone()
    return request is not None


def confirm_seven_day_summary(raw_token: str) -> dict:
    token_hash = hashlib.sha256(raw_token.encode("utf-8")).hexdigest()
    now = int(datetime.now(timezone.utc).timestamp())
    with _connect() as connection:
        request = connection.execute(
            """
            SELECT user_id FROM summary_requests
            WHERE token_hash = ? AND status = 'pending' AND expires_at > ?
            """,
            (token_hash, now),
        ).fetchone()
        if request is None:
            raise ValueError("This confirmation link is invalid, expired, or already used")
        updated = connection.execute(
            """
            UPDATE summary_requests SET status = 'processing'
            WHERE token_hash = ? AND status = 'pending'
            """,
            (token_hash,),
        ).rowcount
        if updated != 1:
            raise ValueError("This confirmation link has already been used")
    try:
        with _connect() as connection:
            account = connection.execute(
                "SELECT * FROM gmail_accounts WHERE user_id = ?",
                (request["user_id"],),
            ).fetchone()
        if account is None:
            raise ValueError("The connected Gmail account no longer exists")

        service = _gmail_service(_credentials_for(account))
        cutoff = datetime.now(timezone.utc) - timedelta(days=7)
        query = 'in:inbox newer_than:7d -subject:"Xác nhận yêu cầu tóm tắt Gmail 7 ngày"'
        message_ids: list[str] = []
        page_token = None
        while len(message_ids) < 100:
            result = (
                service.users()
                .messages()
                .list(
                    userId="me",
                    q=query,
                    maxResults=min(100, 100 - len(message_ids)),
                    pageToken=page_token,
                )
                .execute()
            )
            message_ids.extend(
                item["id"] for item in result.get("messages", []) if item.get("id")
            )
            page_token = result.get("nextPageToken")
            if not page_token:
                break

        for message_id in message_ids:
            message = (
                service.users()
                .messages()
                .get(userId="me", id=message_id, format="full")
                .execute()
            )
            if "INBOX" not in message.get("labelIds", []):
                continue
            internal_date = message.get("internalDate")
            if internal_date and datetime.fromtimestamp(
                int(internal_date) / 1000, timezone.utc
            ) < cutoff:
                continue
            _store_message(request["user_id"], message_id, message, token_hash)

        with _connect() as connection:
            count = connection.execute(
                """
                SELECT COUNT(*) FROM email_summaries
                WHERE user_id = ? AND received_at >= ? AND confirmation_id = ?
                """,
                (request["user_id"], cutoff.isoformat(), token_hash),
            ).fetchone()[0]
            connection.execute(
                """
                UPDATE summary_requests
                SET status = 'completed', summary_count = ?
                WHERE token_hash = ?
                """,
                (count, token_hash),
            )
            connection.execute(
                "UPDATE gmail_accounts SET last_checked_at = ?, last_error = NULL WHERE user_id = ?",
                (datetime.now(timezone.utc).isoformat(), request["user_id"]),
            )
        return {"summaryCount": count, "limited": bool(page_token)}
    except Exception:
        with _connect() as connection:
            connection.execute(
                "UPDATE summary_requests SET status = 'failed' WHERE token_hash = ?",
                (token_hash,),
            )
        raise


def account_status(user_id: str) -> dict:
    with _connect() as connection:
        account = connection.execute(
            "SELECT email_address, linked_at, last_checked_at, last_error FROM gmail_accounts WHERE user_id = ?",
            (user_id,),
        ).fetchone()
        count = connection.execute(
            """
            SELECT COUNT(*) FROM email_summaries
            WHERE user_id = ? AND received_at >= ? AND confirmation_id IS NOT NULL
            """,
            (
                user_id,
                (datetime.now(timezone.utc) - timedelta(days=7)).isoformat(),
            ),
        ).fetchone()[0]
    return {
        "configured": is_configured(),
        "connected": account is not None,
        "emailAddress": account["email_address"] if account else None,
        "linkedAt": account["linked_at"] if account else None,
        "lastCheckedAt": account["last_checked_at"] if account else None,
        "lastError": account["last_error"] if account else None,
        "summaryCount": count,
    }


def list_summaries(user_id: str, limit: int = 30) -> list[dict]:
    cutoff = (datetime.now(timezone.utc) - timedelta(days=7)).isoformat()
    with _connect() as connection:
        rows = connection.execute(
            """
            SELECT message_id, sender, subject, received_at, summary
            FROM email_summaries
            WHERE user_id = ? AND received_at >= ? AND confirmation_id IS NOT NULL
            ORDER BY received_at DESC LIMIT ?
            """,
            (user_id, cutoff, max(1, min(limit, 100))),
        ).fetchall()
    return [
        {
            "id": row["message_id"],
            "sender": row["sender"],
            "subject": row["subject"],
            "receivedAt": row["received_at"],
            "summary": row["summary"],
        }
        for row in rows
    ]


def disconnect(user_id: str) -> None:
    with _connect() as connection:
        account = connection.execute(
            "SELECT encrypted_credentials FROM gmail_accounts WHERE user_id = ?",
            (user_id,),
        ).fetchone()
    if account is not None:
        try:
            raw = _fernet().decrypt(account["encrypted_credentials"]).decode("utf-8")
            credentials = Credentials.from_authorized_user_info(json.loads(raw), SCOPES)
            token = credentials.refresh_token or credentials.token
            if token:
                request = urllib.request.Request(
                    "https://oauth2.googleapis.com/revoke",
                    data=urllib.parse.urlencode({"token": token}).encode("ascii"),
                    headers={"Content-Type": "application/x-www-form-urlencoded"},
                    method="POST",
                )
                try:
                    urllib.request.urlopen(request, timeout=10).close()
                except (OSError, urllib.error.HTTPError):
                    pass
        except Exception:
            pass

    with _connect() as connection:
        connection.execute("DELETE FROM gmail_accounts WHERE user_id = ?", (user_id,))
        connection.execute("DELETE FROM email_summaries WHERE user_id = ?", (user_id,))
        connection.execute("DELETE FROM gmail_oauth_states WHERE user_id = ?", (user_id,))
        connection.execute("DELETE FROM summary_requests WHERE user_id = ?", (user_id,))
