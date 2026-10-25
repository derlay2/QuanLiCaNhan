import base64
import hashlib
import sqlite3
import tempfile
import time
import unittest
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

from backend import email_monitor
from backend.email_monitor import _body_from_payload, summarize_text


class EmailMonitorTests(unittest.TestCase):
    def setUp(self):
        self.temp_dir = tempfile.TemporaryDirectory()
        self.database = Path(self.temp_dir.name) / "email.sqlite3"
        self.database_path_patch = patch.object(
            email_monitor, "_database_path", return_value=self.database
        )
        self.database_path_patch.start()
        with email_monitor._connect() as connection:
            connection.execute(
                """
                INSERT INTO gmail_accounts
                    (user_id, encrypted_credentials, email_address, linked_at)
                VALUES (?, ?, ?, ?)
                """,
                ("user-1", b"encrypted", "person@example.com", "2026-10-20T00:00:00+00:00"),
            )

    def tearDown(self):
        self.database_path_patch.stop()
        self.temp_dir.cleanup()

    def test_summarizer_returns_at_most_three_sentences(self):
        text = (
            "Cuộc họp dự án bắt đầu lúc 9 giờ sáng mai. "
            "Vui lòng gửi báo cáo trước khi tham dự cuộc họp. "
            "Nhóm đã thống nhất ngân sách mới cho quý tiếp theo. "
            "Bạn có thể phản hồi email này nếu cần thêm thông tin."
        )

        summary = summarize_text(text)

        self.assertIn("9 giờ sáng mai", summary)
        self.assertLessEqual(summary.count("."), 3)

    def test_plain_text_body_is_decoded(self):
        encoded = base64.urlsafe_b64encode("Nội dung email mới".encode()).decode()
        payload = {
            "mimeType": "multipart/alternative",
            "parts": [
                {
                    "mimeType": "text/plain",
                    "body": {"data": encoded.rstrip("=")},
                }
            ],
        }

        self.assertEqual(_body_from_payload(payload), "Nội dung email mới")

    def test_html_body_is_converted_to_text(self):
        encoded = base64.urlsafe_b64encode(
            "<p>Hạn chót &amp; yêu cầu</p><script>ẩn</script>".encode()
        ).decode()
        payload = {
            "mimeType": "text/html",
            "body": {"data": encoded.rstrip("=")},
        }

        result = _body_from_payload(payload)
        self.assertIn("Hạn chót & yêu cầu", result)
        self.assertNotIn("ẩn", result)

    @patch.object(email_monitor, "_gmail_service")
    @patch.object(email_monitor, "_send_confirmation_email")
    def test_confirmation_is_sent_once_and_token_is_stored_as_hash(
        self, send_confirmation, gmail_service
    ):
        first = email_monitor.request_seven_day_summary("user-1")
        second = email_monitor.request_seven_day_summary("user-1")

        self.assertTrue(first["sent"])
        self.assertFalse(first["alreadyPending"])
        self.assertTrue(second["alreadyPending"])
        send_confirmation.assert_called_once()
        self.assertEqual(send_confirmation.call_args.args[0], "person@example.com")
        raw_token = send_confirmation.call_args.args[1]
        self.assertNotIn(raw_token, self.database.read_text(errors="ignore"))
        self.assertTrue(email_monitor.confirmation_link_is_valid(raw_token))
        with email_monitor._connect() as connection:
            row = connection.execute(
                "SELECT token_hash, status FROM summary_requests"
            ).fetchone()
        self.assertEqual(
            row["token_hash"], hashlib.sha256(raw_token.encode()).hexdigest()
        )
        self.assertEqual(row["status"], "pending")
        gmail_service.assert_not_called()

    @patch.object(email_monitor, "_credentials_for", return_value=None)
    @patch.object(email_monitor, "_gmail_service")
    def test_confirm_fetches_seven_day_inbox_and_rejects_token_replay(
        self, gmail_service, _credentials
    ):
        raw_token = "one-time-confirmation-token-0123456789"
        token_hash = hashlib.sha256(raw_token.encode()).hexdigest()
        now = int(time.time())
        with email_monitor._connect() as connection:
            connection.execute(
                """
                INSERT INTO summary_requests
                    (token_hash, user_id, created_at, expires_at, status)
                VALUES (?, ?, ?, ?, 'pending')
                """,
                (token_hash, "user-1", datetime.now(timezone.utc).isoformat(), now + 900),
            )

        encoded_body = base64.urlsafe_b64encode(
            b"The project meeting starts at 9 tomorrow morning. Please send your report before the meeting."
        ).decode().rstrip("=")

        class FakeGmail:
            query = None

            def users(self):
                return self

            def messages(self):
                return self

            def list(self, **kwargs):
                self.query = kwargs["q"]
                return self

            def get(self, **kwargs):
                self.message = {
                    "id": "message-1",
                    "labelIds": ["INBOX"],
                    "internalDate": str(int(time.time() * 1000)),
                    "payload": {
                        "mimeType": "text/plain",
                        "headers": [
                            {"name": "From", "value": "sender@example.com"},
                            {"name": "Subject", "value": "Project meeting"},
                        ],
                        "body": {"data": encoded_body},
                    },
                }
                return self

            def execute(self):
                if hasattr(self, "message"):
                    return self.message
                return {"messages": [{"id": "message-1"}]}

        fake_gmail = FakeGmail()
        gmail_service.return_value = fake_gmail
        result = email_monitor.confirm_seven_day_summary(raw_token)

        self.assertIn("newer_than:7d", fake_gmail.query)
        self.assertIn("in:inbox", fake_gmail.query)
        self.assertEqual(result["summaryCount"], 1)
        self.assertEqual(email_monitor.list_summaries("user-1")[0]["subject"], "Project meeting")
        with self.assertRaises(ValueError):
            email_monitor.confirm_seven_day_summary(raw_token)


if __name__ == "__main__":
    unittest.main()
