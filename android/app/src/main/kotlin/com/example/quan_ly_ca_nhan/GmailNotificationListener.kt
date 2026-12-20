package com.example.quan_ly_ca_nhan

import android.app.Notification
import android.content.ComponentName
import android.content.Context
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

    /// Quét lại các thông báo đang hiện trên thanh thông báo, chỉ lấy app được theo dõi.
    /// Trùng với bản đã lưu thì thay thế, không tạo bản sao.
    fun rescanActive(): Int {
        val active = activeNotifications ?: return 0
        val watched = watchedPackages(this)
        var count = 0
        for (sbn in active) {
            if (sbn.packageName !in watched) continue
            if (saveRecord(sbn)) count++
        }
        return count
    }

    /// Lấy mọi thông báo đang hiện, từ bất kỳ app nào. Các app vừa lấy được
    /// thêm vào danh sách theo dõi để những thông báo sau của chúng cũng được lưu.
    fun rescanAllActive(): Int {
        val active = activeNotifications ?: return 0
        var count = 0
        val packages = mutableSetOf<String>()
        for (sbn in active) {
            if (saveRecord(sbn)) {
                count++
                packages += sbn.packageName
            }
        }
        if (packages.isNotEmpty()) {
            setWatchedPackages(this, watchedPackages(this) + packages)
        }
        return count
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sbn.packageName !in watchedPackages(this)) return
        saveRecord(sbn)
    }

    /// Lưu một thông báo. Trả về false nếu bỏ qua (thông báo nhóm, trống hoặc đã có).
    private fun saveRecord(sbn: StatusBarNotification): Boolean {
        // Gmail đăng thêm thông báo tổng hợp cho nhóm; bỏ qua để không lưu trùng email.
        if (sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return false

        val extras = sbn.notification.extras ?: return false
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

        if (title.isEmpty() && body.isEmpty()) return false

        val record = JSONObject()
            .put("id", sbn.key)
            .put("title", title.take(MAX_FIELD_LENGTH))
            .put("body", body.take(MAX_FIELD_LENGTH))
            .put("receivedAt", sbn.postTime)
            .put("packageName", sbn.packageName)

        synchronized(cacheLock) {
            val preferences = getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            val existing = JSONArray(preferences.getString(RECORDS_KEY, "[]"))
            val retained = JSONArray()
            val cutoff = System.currentTimeMillis() - RETENTION_MS

            for (index in 0 until existing.length()) {
                val item = existing.optJSONObject(index) ?: continue
                val sameEmail = item.optString("title") == title &&
                    item.optString("body").take(OPENING_LENGTH) == body.take(OPENING_LENGTH)
                if (item.optLong("receivedAt") < cutoff ||
                    item.optString("id") == sbn.key ||
                    sameEmail
                ) {
                    continue
                }
                retained.put(item)
            }
            retained.put(record)

            val bounded = JSONArray()
            val startIndex = (retained.length() - MAX_RECORDS).coerceAtLeast(0)
            for (index in startIndex until retained.length()) {
                bounded.put(retained.getJSONObject(index))
            }
            preferences.edit().putString(RECORDS_KEY, bounded.toString()).apply()
        }
        return true
    }

    companion object {
        const val GMAIL_PACKAGE = "com.google.android.gm"
        const val ZALO_PACKAGE = "com.zing.zalo"
        const val MESSAGES_PACKAGE = "com.google.android.apps.messaging"
        private val DEFAULT_PACKAGES = setOf(GMAIL_PACKAGE, ZALO_PACKAGE, MESSAGES_PACKAGE)
        private const val PREFERENCES = "gmail_notification_cache"
        private const val RECORDS_KEY = "records"
        private const val WATCHED_KEY = "watched_packages"
        private const val MAX_RECORDS = 500
        private const val MAX_FIELD_LENGTH = 5000
        private const val OPENING_LENGTH = 80
        private const val RETENTION_MS = 30L * 24 * 60 * 60 * 1000
        private val cacheLock = Any()

        @Volatile
        private var instance: GmailNotificationListener? = null

        /// Trả về số thông báo đã quét, hoặc -1 nếu listener chưa kết nối.
        fun rescan(): Int = instance?.rescanActive() ?: -1

        /// Lấy mọi thông báo đang hiện từ mọi app. Trả về số đã lấy, hoặc -1 nếu chưa kết nối.
        fun rescanAll(): Int = instance?.rescanAllActive() ?: -1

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
            val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            val records = JSONArray(preferences.getString(RECORDS_KEY, "[]"))
            val cutoff = System.currentTimeMillis() - RETENTION_MS
            val retained = JSONArray()
            buildList {
                for (index in 0 until records.length()) {
                    val item = records.optJSONObject(index) ?: continue
                    if (item.optLong("receivedAt") < cutoff) continue
                    retained.put(item)
                    add(
                        mapOf(
                            "id" to item.optString("id"),
                            "title" to item.optString("title"),
                            "body" to item.optString("body"),
                            "receivedAt" to item.optLong("receivedAt"),
                            "packageName" to item.optString("packageName"),
                        ),
                    )
                }
                if (retained.length() != records.length()) {
                    preferences.edit().putString(RECORDS_KEY, retained.toString()).apply()
                }
            }
        }

        /// Các app được phép lưu thông báo. Mặc định chỉ có Gmail; người dùng
        /// bật thêm app khác trong màn hình trợ lý.
        fun watchedPackages(context: Context): Set<String> {
            val saved = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .getStringSet(WATCHED_KEY, null)
            return saved?.toSet() ?: DEFAULT_PACKAGES
        }

        fun setWatchedPackages(context: Context, packages: Collection<String>) {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .edit()
                .putStringSet(WATCHED_KEY, packages.toSet())
                .apply()
        }

        fun clearCached(context: Context) {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .edit()
                .remove(RECORDS_KEY)
                .apply()
        }
    }
}