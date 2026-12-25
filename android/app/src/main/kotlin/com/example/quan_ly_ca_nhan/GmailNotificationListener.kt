package com.example.quan_ly_ca_nhan

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.pm.ApplicationInfo
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

class GmailNotificationListener : NotificationListenerService() {
    override fun onListenerConnected() {
        instance = this
    }

    override fun onListenerDisconnected() {
        if (instance === this) instance = null
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        super.onDestroy()
    }

    /// Lấy mọi thông báo đang hiện trên thanh thông báo, của tất cả ứng dụng trừ
    /// chính app này. Chỉ chạy khi người dùng bấm nút cập nhật: lớp này cố ý không
    /// có `onNotificationPosted`, nên thông báo mới đến không tự được lưu.
    private fun scanActive(): Map<String, Int> {
        val active = activeNotifications.orEmpty().filter { it.packageName != packageName }
        val records = active.mapNotNull(::toRecord)
        val kept = records.filterNot(::isOtp)
        if (kept.isNotEmpty()) merge(kept)
        return mapOf(
            "saved" to kept.size,
            "apps" to kept.map { it.getString("packageName") }.toSet().size,
            "skippedOtp" to records.size - kept.size,
        )
    }

    /// Trả về null nếu bỏ qua (thông báo nhóm hoặc không có nội dung).
    private fun toRecord(sbn: StatusBarNotification): JSONObject? {
        // Gmail đăng thêm thông báo tổng hợp cho nhóm; bỏ qua để không lưu trùng email.
        if (sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return null

        val extras = sbn.notification.extras ?: return null
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
            ?.map { it.toString().trim() }
            ?.filter { it.isNotEmpty() }
            ?.joinToString("\n")
            .orEmpty()
        val body = sequenceOf(
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty(),
            lines,
            extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty(),
        ).firstOrNull { it.isNotEmpty() }.orEmpty()

        if (title.isEmpty() && body.isEmpty()) return null

        return JSONObject()
            .put("id", sbn.key)
            .put("title", title.take(MAX_FIELD_LENGTH))
            .put("body", body.take(MAX_FIELD_LENGTH))
            .put("receivedAt", sbn.postTime)
            .put("packageName", sbn.packageName)
            .put("appName", appName(sbn))
    }

    /// Tên hiển thị của ứng dụng gửi thông báo, rỗng nếu Android không cho biết.
    private fun appName(sbn: StatusBarNotification): String = try {
        @Suppress("DEPRECATION")
        val info = sbn.notification.extras.getParcelable<ApplicationInfo>("android.appInfo")
            ?: packageManager.getApplicationInfo(sbn.packageName, 0)
        packageManager.getApplicationLabel(info).toString().takeIf { it != sbn.packageName }.orEmpty()
    } catch (_: Exception) {
        ""
    }

    /// Gộp vào bản đã lưu. Trùng thì thay thế, không tạo bản sao.
    private fun merge(records: List<JSONObject>) = synchronized(cacheLock) {
        val existing = load(this)
        val ids = records.map { it.getString("id") }.toSet()
        val contents = records.map(::contentKey).toSet()
        val retained = (0 until existing.length())
            .mapNotNull(existing::optJSONObject)
            .filter { isStorable(it) && it.optString("id") !in ids && contentKey(it) !in contents }
        val bounded = (retained + records).takeLast(MAX_RECORDS)
        save(this, JSONArray(bounded))
    }

    companion object {
        private const val PREFERENCES = "gmail_notification_cache"
        private const val ENCRYPTED_KEY = "records_encrypted"

        /// Bản app cũ lưu chữ thường ở đây; đọc một lần rồi mã hóa lại.
        private const val PLAIN_KEY = "records"
        private const val MAX_RECORDS = 500
        private const val MAX_FIELD_LENGTH = 5000
        private const val OPENING_LENGTH = 80
        private const val RETENTION_MS = 30L * 24 * 60 * 60 * 1000
        private val cacheLock = Any()

        @Volatile
        private var instance: GmailNotificationListener? = null

        /// Kết quả quét, hoặc null nếu Android chưa kết nối dịch vụ. Khi đó yêu cầu
        /// kết nối lại để lần bấm sau dùng được.
        fun scan(context: Context): Map<String, Int>? {
            val listener = instance
            if (listener == null && hasAccess(context)) {
                requestRebind(ComponentName(context, GmailNotificationListener::class.java))
            }
            return listener?.scanActive()
        }

        private fun load(context: Context): JSONArray {
            val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            val plain = preferences.getString(PLAIN_KEY, null)
            if (plain != null) {
                return JSONArray(plain).also { save(context, it) }
            }
            val text = preferences.getString(ENCRYPTED_KEY, null)?.let(EncryptedText::decrypt)
            return JSONArray(text ?: "[]")
        }

        private fun save(context: Context, records: JSONArray) {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .edit()
                .putString(ENCRYPTED_KEY, EncryptedText.encrypt(records.toString()))
                .remove(PLAIN_KEY)
                // Danh sách theo dõi của bản cũ, nay không còn dùng.
                .remove("watched_packages")
                .apply()
        }

        private fun contentKey(item: JSONObject) =
            item.optString("title") to item.optString("body").take(OPENING_LENGTH)

        private fun isOtp(item: JSONObject) =
            OtpFilter.isOtp(item.optString("title"), item.optString("body"))

        /// Còn hạn lưu và không phải mã OTP (bản app cũ có thể đã lưu mã OTP).
        private fun isStorable(item: JSONObject) =
            item.optLong("receivedAt") >= System.currentTimeMillis() - RETENTION_MS && !isOtp(item)

        fun hasAccess(context: Context): Boolean {
            val component = ComponentName(context, GmailNotificationListener::class.java)
                .flattenToString()
            val enabled = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners",
            ) ?: return false
            return enabled.split(':').any { it.equals(component, ignoreCase = true) }
        }

        fun readCached(context: Context): List<Map<String, Any>> = synchronized(cacheLock) {
            val records = load(context)
            val retained = JSONArray()
            buildList {
                for (index in 0 until records.length()) {
                    val item = records.optJSONObject(index) ?: continue
                    if (!isStorable(item)) continue
                    retained.put(item)
                    add(
                        mapOf(
                            "id" to item.optString("id"),
                            "title" to item.optString("title"),
                            "body" to item.optString("body"),
                            "receivedAt" to item.optLong("receivedAt"),
                            "packageName" to item.optString("packageName"),
                            "appName" to item.optString("appName"),
                        ),
                    )
                }
                if (retained.length() != records.length()) {
                    save(context, retained)
                }
            }
        }

        fun clearCached(context: Context) {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .edit()
                .remove(ENCRYPTED_KEY)
                .remove(PLAIN_KEY)
                .apply()
        }
    }
}
