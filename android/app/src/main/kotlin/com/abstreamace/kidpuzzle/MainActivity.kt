package com.abstreamace.kidpuzzle

import android.app.ActivityManager
import android.content.Context
import android.content.res.Configuration
import android.media.AudioManager
import android.os.Bundle
import android.view.Surface
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Kid Puzzle 主 Activity。
 *
 * Method channel `kid_puzzle/system`：
 *
 * - `enableLockTask`：啟動 app pinning（畫面釘選）。
 *   首次使用 Samsung 等機型會跳系統確認對話框、由家長按確認。回 true 表示
 *   已呼叫 startLockTask；實際是否進入釘選狀態可由 [isInLockTaskMode] 查。
 * - `disableLockTask`：解除 app pinning。idempotent。**注意**：某些機型解除後
 *   會回到螢幕鎖定畫面、這是 system 行為、無法繞過。
 * - `setExitScreen`：目前的路由名稱（參數為字串），給閃退回報記錄當時的畫面（見 [ExitReporter]）。
 * - `downloadUpdate`：以系統 DownloadManager 下載新版 APK（參數 `url`、`version`），
 *   回傳 started / already_running / browser / failed（見 [UpdateDownloader]）。
 * - `updateDownloadStatus`：最近一次下載的狀態（`state` none / running / done / failed、`version`、`progress`）。
 * - `installUpdate`：開啟已下載好的 APK 的安裝畫面，回傳 opened / missing / failed。
 * - `getDisplayRotation`：螢幕相對自然方向的旋轉角度（0 / 90 / 180 / 270，裝置逆時針轉 90° 為 90）。
 *   方向改變時原生端也會主動呼叫 Dart 的 `displayRotation`（參數同上），讓遊戲頁知道手機往哪邊轉。
 * - `getMediaVolume`：媒體音量（STREAM_MUSIC，音效與語音都走這條），0 表示靜音；取不到回 -1。
 *   聽音找物等要靠聲音的遊戲用來提示「請把音量調大」。
 */
class MainActivity : FlutterActivity() {

	companion object {
		private const val CHANNEL = "kid_puzzle/system"
	}

	private var channel: MethodChannel? = null

	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)
		val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
		channel = ch
		ch.setMethodCallHandler { call, result ->
			when (call.method) {
				"enableLockTask" -> {
					try {
						if (!isInLockTaskMode()) {
							startLockTask()
						}
						result.success(true)
					} catch (e: Throwable) {
						result.error("LOCK_TASK_FAILED", e.message, null)
					}
				}

				"disableLockTask" -> {
					try {
						if (isInLockTaskMode()) {
							stopLockTask()
						}
						result.success(true)
					} catch (e: Throwable) {
						result.error("UNLOCK_TASK_FAILED", e.message, null)
					}
				}

				"setExitScreen" -> {
					ExitReporter.setScreen(call.arguments as? String ?: "none")
					result.success(null)
				}

				"downloadUpdate" -> {
					val url = call.argument<String>("url")
					val version = call.argument<String>("version")
					if (url == null || version == null) {
						result.error("BAD_ARGS", "url / version required", null)
					} else {
						result.success(UpdateDownloader.start(this, url, version))
					}
				}

				"updateDownloadStatus" -> result.success(UpdateDownloader.status(this))

				"installUpdate" -> result.success(UpdateDownloader.install(this))

				"getDisplayRotation" -> result.success(displayRotationDegrees())

				"getMediaVolume" -> {
					val volume = try {
						(getSystemService(Context.AUDIO_SERVICE) as AudioManager)
							.getStreamVolume(AudioManager.STREAM_MUSIC)
					} catch (_: Throwable) {
						-1
					}
					result.success(volume)
				}

				else -> result.notImplemented()
			}
		}
	}

	override fun onCreate(savedInstanceState: Bundle?) {
		super.onCreate(savedInstanceState)
		// 螢幕常亮：遊戲過程不會被自動鎖屏。
		window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
	}

	override fun onConfigurationChanged(newConfig: Configuration) {
		super.onConfigurationChanged(newConfig)
		// 盡量在 Flutter 收到新尺寸之前送出，遊戲頁換版面時就能用到新的角度
		try {
			channel?.invokeMethod("displayRotation", displayRotationDegrees())
		} catch (_: Throwable) {
		}
	}

	/** 螢幕相對自然方向的旋轉角度（Surface.ROTATION_* × 90）。 */
	private fun displayRotationDegrees(): Int {
		val rotation = try {
			if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
				display?.rotation ?: Surface.ROTATION_0
			} else {
				@Suppress("DEPRECATION")
				windowManager.defaultDisplay.rotation
			}
		} catch (_: Throwable) {
			Surface.ROTATION_0
		}
		return when (rotation) {
			Surface.ROTATION_90 -> 90
			Surface.ROTATION_180 -> 180
			Surface.ROTATION_270 -> 270
			else -> 0
		}
	}

	/** 目前是否處於 lock task（畫面釘選）狀態。 */
	private fun isInLockTaskMode(): Boolean {
		val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
		// API 23+ 用 lockTaskModeState；舊版用 isInLockTaskMode（API 21~22）。
		// 本 app minSdk 21、所以兩段都要顧。
		return if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.M) {
			am.lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE
		} else {
			@Suppress("DEPRECATION")
			am.isInLockTaskMode
		}
	}
}
