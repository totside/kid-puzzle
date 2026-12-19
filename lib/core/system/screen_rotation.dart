import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

import "interop.dart";

/// 螢幕相對裝置自然方向的旋轉角度（0 / 90 / 180 / 270；裝置逆時針轉 90° 為 90）。
///
/// 遊戲頁在手機轉向時用它判斷「往哪邊轉」，讓畫面上的東西停在實體上原本的位置。
/// - 網頁版：每次讀取時直接問瀏覽器（`screen.orientation.angle`，舊 Safari 用 `window.orientation`）。
/// - Android：原生端在設定變更時主動送 `displayRotation`，啟動時另外查一次。
/// - 其他平台：null（呼叫端改用預設方向）。
class ScreenRotation {
	ScreenRotation._();

	static const MethodChannel _channel = MethodChannel("kid_puzzle/system");

	/// Android 原生端回報的最新角度（網頁版不用）。
	static final ValueNotifier<int?> _android = ValueNotifier<int?>(null);

	/// 角度變動通知（只有 Android 會主動通知；網頁版在尺寸變動時直接讀 [current]）。
	static ValueListenable<int?> get changes => _android;

	static bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

	/// 啟動時呼叫一次。
	static void install() {
		if (!_isAndroid) return;
		_channel.setMethodCallHandler((MethodCall call) async {
			if (call.method == "displayRotation" && call.arguments is int) {
				_android.value = call.arguments as int;
			}
			return null;
		});
		_channel.invokeMethod<int>("getDisplayRotation").then((int? v) {
			if (v != null) _android.value = v;
		}).catchError((Object _) {});
	}

	/// 目前的角度；不知道時 null。
	static int? get current {
		if (kIsWeb) return webScreenAngle();
		return _android.value;
	}
}
