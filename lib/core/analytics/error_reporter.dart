import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter/widgets.dart";

import "analytics_service.dart";

/// Android 的錯誤與閃退回報（Dart 端）。
///
/// 閃退本身由原生的 `ExitReporter.kt` 在下次啟動時送 `app_exit`（做法與童行選一選相同）。
/// 這裡負責兩件事：
/// - Dart 沒接住的錯誤（[FlutterError.onError]、[PlatformDispatcher.onError]）通常不會讓
///   程序結束，送成 `background_error`（同 kid-choice 背景協程攔下的例外），只帶類別與一個
///   堆疊位置，**不送錯誤訊息與完整堆疊**。
/// - [ExitScreenObserver]：把目前的路由名稱告訴原生端，閃退時才知道當時在哪個畫面。
///
/// 只在 Android 執行：web 的 release 版類別名稱與堆疊都被壓縮過，沒有參考價值。
class ErrorReporter {
	ErrorReporter._();

	static const MethodChannel _channel = MethodChannel("kid_puzzle/system");

	/// 同一次執行最多送幾筆 `background_error`（build 錯誤可能每幀都發生）。
	static const int _maxReports = 10;

	/// 已送過的「類別|位置」，同一個錯誤只送一次。
	static final Set<String> _reported = <String>{};

	static bool get isSupported =>
			!kIsWeb && defaultTargetPlatform == TargetPlatform.android;

	/// 在 `main()` 裡、[AnalyticsService.init] 之後呼叫。
	static void install() {
		if (!isSupported) return;
		final FlutterExceptionHandler? previousFlutter = FlutterError.onError;
		FlutterError.onError = (FlutterErrorDetails details) {
			_report(details.exception, details.stack);
			if (previousFlutter != null) {
				previousFlutter(details);
			} else {
				FlutterError.presentError(details);
			}
		};
		final bool Function(Object, StackTrace)? previousPlatform = PlatformDispatcher.instance.onError;
		PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
			_report(error, stack);
			// 回傳 false 讓引擎照舊印出錯誤（Dart 的未捕捉錯誤不會結束程序）
			return previousPlatform?.call(error, stack) ?? false;
		};
	}

	static void _report(Object error, StackTrace? stack) {
		try {
			final String type = error.runtimeType.toString();
			final String? site = stack == null ? null : describeSite(stack.toString());
			final String key = "$type|$site";
			if (_reported.length >= _maxReports || !_reported.add(key)) return;
			AnalyticsService.instance.logBackgroundError(type: type, site: site);
		} catch (_) {}
	}

	/// 堆疊中的發生位置「類別.方法:行號」：優先找本專案（`package:kid_puzzle/`）的第一個
	/// frame，找不到才用第一個 frame。格式與 kid-choice 的 `crash_site` 一致。
	@visibleForTesting
	static String? describeSite(String stack) {
		final RegExp frame = RegExp(r"^#\d+\s+(.+?) \((\S+?):(\d+)(?::\d+)?\)$");
		String? first;
		for (final String line in stack.split("\n")) {
			final RegExpMatch? m = frame.firstMatch(line.trim());
			if (m == null) continue;
			final String site = "${m.group(1)}:${m.group(3)}";
			if (m.group(2)!.startsWith("package:kid_puzzle/")) return site;
			first ??= site;
		}
		return first;
	}

	/// 告訴原生端目前的畫面（路由名稱）。
	static void setScreen(String? name) {
		if (!isSupported || name == null) return;
		_channel.invokeMethod<void>("setExitScreen", name).catchError((Object _) {});
	}
}

/// 追蹤目前的頁面路由，給閃退回報記錄當時的畫面（對話框等沒有名稱的路由不算）。
class ExitScreenObserver extends NavigatorObserver {
	@override
	void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
			_apply(route);

	@override
	void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
			_apply(newRoute);

	@override
	void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
			_apply(previousRoute);

	void _apply(Route<dynamic>? route) {
		if (route is! PageRoute) return;
		ErrorReporter.setScreen(route.settings.name);
	}
}
