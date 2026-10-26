package com.example.quan_ly_ca_nhan

import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)

		MethodChannel(
			flutterEngine.dartExecutor.binaryMessenger,
			CHANNEL,
		).setMethodCallHandler { call, result ->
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

				"clearGmailNotifications" -> {
					GmailNotificationListener.clearCached(this)
					result.success(null)
				}

				else -> result.notImplemented()
			}
		}
	}

	companion object {
		private const val CHANNEL = "quan_ly_ca_nhan/gmail_notifications"
	}
}
