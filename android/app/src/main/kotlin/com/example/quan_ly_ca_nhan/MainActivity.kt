package com.example.quan_ly_ca_nhan

import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity là bắt buộc để local_auth hiện hộp thoại vân tay.
class MainActivity : FlutterFragmentActivity() {
	private var notificationChannel: MethodChannel? = null
	private var homeWidgetChannel: MethodChannel? = null

	// Tuyến app được mở lên từ widget khi khởi động nguội; Flutter lấy một lần.
	private var launchRoute: String? = null

	// Kênh bật/tắt chế độ "Không làm phiền" cho chế độ tập trung.
	private val focusChannelName = "com.example.quan_ly_ca_nhan/focus_mode"

	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)
		launchRoute = routeFrom(intent)

		MethodChannel(flutterEngine.dartExecutor.binaryMessenger, focusChannelName)
			.setMethodCallHandler { call, result ->
				val manager = getSystemService(NotificationManager::class.java)
				when (call.method) {
					"hasPolicyAccess" -> result.success(manager.isNotificationPolicyAccessGranted)

					"openPolicyAccessSettings" -> {
						startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
						result.success(null)
					}

					"setDoNotDisturb" -> {
						val enabled = call.argument<Boolean>("enabled") ?: false
						if (!manager.isNotificationPolicyAccessGranted) {
							result.error("NO_POLICY_ACCESS", "Chưa cấp quyền Không làm phiền", null)
						} else {
							// Chỉ cho phép thông báo ưu tiên; thông báo thường bị chặn.
							// Nhớ chế độ người dùng đang đặt để trả lại đúng như cũ.
							val preferences = getSharedPreferences("focus_mode", MODE_PRIVATE)
							if (enabled) {
								if (!preferences.contains(PREVIOUS_FILTER_KEY)) {
									preferences.edit()
										.putInt(PREVIOUS_FILTER_KEY, manager.currentInterruptionFilter)
										.apply()
								}
								manager.setInterruptionFilter(
									NotificationManager.INTERRUPTION_FILTER_PRIORITY,
								)
							} else {
								val previous = preferences.getInt(
									PREVIOUS_FILTER_KEY,
									NotificationManager.INTERRUPTION_FILTER_ALL,
								)
								preferences.edit().remove(PREVIOUS_FILTER_KEY).apply()
								manager.setInterruptionFilter(
									if (previous == NotificationManager.INTERRUPTION_FILTER_UNKNOWN) {
										NotificationManager.INTERRUPTION_FILTER_ALL
									} else {
										previous
									},
								)
							}
							result.success(true)
						}
					}

					else -> result.notImplemented()
				}
			}

		notificationChannel = MethodChannel(
			flutterEngine.dartExecutor.binaryMessenger,
			CHANNEL,
		).also { channel ->
			channel.setMethodCallHandler { call, result ->
				when (call.method) {
					"hasNotificationAccess" -> result.success(
						GmailNotificationListener.hasAccess(this),
					)

					"openNotificationAccessSettings" -> {
						val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
							.putExtra(
								Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
								ComponentName(this, GmailNotificationListener::class.java).flattenToString(),
							)
						startActivity(intent)
						result.success(null)
					}

					"getGmailNotifications" -> result.success(
						GmailNotificationListener.readCached(this),
					)

					"scanNotifications" -> result.success(GmailNotificationListener.scan(this))

					"clearGmailNotifications" -> {
						GmailNotificationListener.clearCached(this)
						result.success(null)
					}

					else -> result.notImplemented()
				}
			}
		}

		homeWidgetChannel = MethodChannel(
			flutterEngine.dartExecutor.binaryMessenger,
			HOME_WIDGET_CHANNEL,
		).also { channel ->
			channel.setMethodCallHandler { call, result ->
				when (call.method) {
					"updateSnapshot" -> {
						HomeScreenWidgetProvider.saveSnapshot(this, call.arguments as? String ?: "{}")
						HomeScreenWidgetProvider.refreshAll(this)
						result.success(null)
					}

					"takeLaunchRoute" -> {
						val route = launchRoute
						launchRoute = null
						result.success(route)
					}

					else -> result.notImplemented()
				}
			}
		}
	}

	// Khi app đang mở và người dùng bấm nút trên widget, Android gọi onNewIntent.
	override fun onNewIntent(intent: Intent) {
		super.onNewIntent(intent)
		setIntent(intent)
		val route = routeFrom(intent) ?: return
		homeWidgetChannel?.invokeMethod("onRoute", route)
	}

	/// Đọc tuyến từ đường dẫn `quanlicanhan://<tuyến>`, ví dụ `add` hoặc `home`.
	private fun routeFrom(intent: Intent?): String? {
		val data = intent?.data ?: return null
		return if (data.scheme == HomeScreenWidgetProvider.ROUTE_SCHEME) data.host else null
	}

	companion object {
		private const val PREVIOUS_FILTER_KEY = "previous_interruption_filter"
		private const val CHANNEL = "quan_ly_ca_nhan/gmail_notifications"
		private const val HOME_WIDGET_CHANNEL = "quan_ly_ca_nhan/home_widget"
	}
}
