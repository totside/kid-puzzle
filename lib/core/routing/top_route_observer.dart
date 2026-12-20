import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";

import "../system/interop.dart";
import "app_router.dart";

/// 目前畫面能不能直向顯示。
///
/// 直向 UI 正在逐頁設計中，目前開放首頁與家長區；其餘頁面維持橫向限定
/// （web 顯示「請打橫」遮罩、Android 鎖定橫向）。
final ValueNotifier<bool> portraitAllowed = ValueNotifier<bool>(false);

/// 依當下 top route 套用跟頁面有關的全域設定：
/// - 能不能直向顯示（[portraitAllowed]、Android 的 preferred orientations、
///   web 全螢幕時的方向鎖定）。
/// - 家長區（`/parent` 開頭）暫停「觸碰時恢復全螢幕」（見 [installAutoFullscreen]）。
///
/// 沒有名稱的 route（對話框等）沿用底下頁面的狀態，不改變。
class TopRouteObserver extends NavigatorObserver {
	/// 開放直向的頁面（目前是全部）。之後新增只能橫向的頁面時，不要加進來即可。
	static bool _allowsPortrait(String name) =>
			name == AppRoutes.home ||
			name == AppRoutes.puzzleSetup ||
			name == AppRoutes.insetPuzzleSetup ||
			name == AppRoutes.memoryGameSetup ||
			name == AppRoutes.memoryGame ||
			name == AppRoutes.puzzle ||
			name == AppRoutes.insetPuzzle ||
			name == AppRoutes.counting ||
			name == AppRoutes.countingSetup ||
			name == AppRoutes.listenGameSetup ||
			name == AppRoutes.listenGame ||
			name == AppRoutes.readGameSetup ||
			name == AppRoutes.readGame ||
			name.startsWith(AppRoutes.parentHome);

	@override
	void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
		_applyFor(route);
	}

	@override
	void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
		if (newRoute != null) _applyFor(newRoute);
	}

	@override
	void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
		if (previousRoute != null) _applyFor(previousRoute);
	}

	void _applyFor(Route<dynamic> route) {
		final String? name = route.settings.name;
		if (name == null) return;
		setAutoFullscreenPaused(name.startsWith(AppRoutes.parentHome));

		final bool portrait = _allowsPortrait(name);
		if (portrait == portraitAllowed.value) return;
		portraitAllowed.value = portrait;
		setPortraitAllowed(portrait);
		if (!kIsWeb) {
			SystemChrome.setPreferredOrientations(portrait
					? const <DeviceOrientation>[]
					: const <DeviceOrientation>[
							DeviceOrientation.landscapeLeft,
							DeviceOrientation.landscapeRight,
						]);
		}
	}
}
