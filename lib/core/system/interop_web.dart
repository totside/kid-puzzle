import "dart:js_interop";
import "dart:js_interop_unsafe";

import "package:flutter_web_plugins/url_strategy.dart";
import "package:web/web.dart" as web;

// ===== 全螢幕 + 橫向鎖定 =====

/// 嘗試請求全螢幕 + 鎖定橫向。
///
/// 只在「手機瀏覽器」上做，理由：
/// - 手機才有實體旋轉的概念，全螢幕也才有意義（隱藏網址列、狀態列）。
/// - 桌機瀏覽器 `screen.orientation.lock()` 多半無法成功，且強制全螢幕對桌機使用者反而是干擾。
///
/// 偵測方式：`navigator.maxTouchPoints > 0` 且 user agent 含手機關鍵字。
/// 失敗一律靜默吞掉（包含已是全螢幕、瀏覽器不支援、user 拒絕等）。
Future<void> requestFullscreenLandscapeImpl() async {
	if (!_isMobileBrowser()) return;

	try {
		// 1. 請求全螢幕 — 必須在 user gesture handler 內呼叫
		final JSPromise<JSAny?> fsPromise =
				web.document.documentElement!.requestFullscreen();
		await fsPromise.toDart;
	} catch (_) {
		// 全螢幕失敗就直接返回，不嘗試鎖定方向（lock 多半也會失敗）
		return;
	}

	// 2. 鎖定橫向 — 必須在全螢幕狀態下才會成功。開放直向的頁面不鎖
	//    （首頁的模式按鈕在換頁前呼叫，換到橫向頁面時由 setPortraitAllowed 鎖上）。
	if (!_portraitAllowed) await _lockLandscape();
}

/// 目前頁面能不能直向顯示（見 [setPortraitAllowedImpl]）。
bool _portraitAllowed = false;

void setPortraitAllowedImpl(bool allowed) {
	_portraitAllowed = allowed;
	if (allowed) {
		try {
			web.window.screen.orientation.unlock();
		} catch (_) {}
	} else if (web.document.fullscreenElement != null) {
		_lockLandscape();
	}
}

Future<void> _lockLandscape() async {
	try {
		await web.window.screen.orientation.lock("landscape").toDart;
	} catch (_) {
		// 鎖定失敗就算了（不支援、非全螢幕）；使用者手動轉即可
	}
}

// ===== 觸碰時恢復全螢幕 =====

/// 家長區暫停自動恢復全螢幕（見 [setAutoFullscreenPausedImpl]）。
bool _autoFullscreenPaused = false;

/// 手機瀏覽器（非 PWA）離開全螢幕後（系統返回鍵、下拉狀態列、切換 App 等），
/// 下一次觸碰畫面任何地方就重新請求全螢幕。
///
/// - 掛在 window 的 capture 階段 `pointerup`：觸控的 pointerup 算 user activation，
///   pointerdown 不算（見 HTML 規格的 activation-triggering input event）。
/// - 只處理觸控與觸控筆，滑鼠不管。
/// - PWA（display-mode fullscreen 等）本來就沒有網址列，不需要。
/// - iPhone 的 Safari 不支援元素全螢幕（`fullscreenEnabled` 為 false），直接略過。
void installAutoFullscreenImpl() {
	if (!_isMobileBrowser() || _isStandalone()) return;
	if (!web.document.fullscreenEnabled) return;
	web.window.addEventListener(
		"pointerup",
		((web.PointerEvent e) {
			if (_autoFullscreenPaused) return;
			if (e.pointerType == "mouse") return;
			if (web.document.fullscreenElement != null) return;
			requestFullscreenLandscapeImpl();
		}).toJS,
		web.AddEventListenerOptions(capture: true),
	);
}

/// 家長區要暫停：requestFullscreen 會用掉這次觸碰的 user activation，
/// 之後的選檔（file picker）、外連（window.open）就會被瀏覽器擋下；
/// 而選檔本身又會讓瀏覽器離開全螢幕，下一次點「匯入」一定會撞上。
void setAutoFullscreenPausedImpl(bool paused) {
	_autoFullscreenPaused = paused;
}

/// 粗略偵測「手機瀏覽器」：
/// - 必須有觸控（maxTouchPoints > 0）
/// - 且 user agent 含 Android / iPhone / iPad / Mobile 等關鍵字
bool _isMobileBrowser() {
	final web.Navigator nav = web.window.navigator;
	final int touch = nav.maxTouchPoints;
	if (touch <= 0) return false;

	final String ua = nav.userAgent.toLowerCase();
	// iPadOS 13+ 預設給桌機 UA（含 "Macintosh"），但會回報 maxTouchPoints > 0，
	// 上面已先過濾觸控；這裡再交集 UA 關鍵字確保不是「外接觸控板的 Mac」。
	const List<String> mobileKeywords = <String>[
		"android",
		"iphone",
		"ipad",
		"ipod",
		"mobile",
	];
	for (final String kw in mobileKeywords) {
		if (ua.contains(kw)) return true;
	}
	// fallback：iPad 上桌機 UA + 有觸控 → 也視為手機
	if (ua.contains("macintosh") && touch > 1) return true;
	return false;
}

// ===== 字型 ready DOM event =====

/// Dispatch `flutter-fonts-ready` 到 window，讓 index.html 的 spinner 隱藏邏輯收到。
void dispatchFontsReadyEventImpl() {
	try {
		web.window.dispatchEvent(web.Event("flutter-fonts-ready"));
	} catch (_) {}
}

/// Dispatch `flutter-home-ready` 到 window（首頁圖片都解碼好了）。
void dispatchHomeReadyEventImpl() {
	try {
		web.window.dispatchEvent(web.Event("flutter-home-ready"));
	} catch (_) {}
}

// ===== No-history UrlStrategy =====

/// 安裝「永遠不堆 history」的 UrlStrategy。
///
/// Flutter 預設 [HashUrlStrategy] 換頁時走 `history.pushState`，
/// 結果 iOS Safari / standalone PWA 的左右邊緣手勢會 back / forward 換頁。
/// 這裡覆寫 [pushState] 改呼叫 [replaceState]，history 長度永遠 = 1。
void installNoHistoryUrlStrategyImpl() {
	setUrlStrategy(const _NoHistoryHashUrlStrategy());
}

class _NoHistoryHashUrlStrategy extends HashUrlStrategy {
	const _NoHistoryHashUrlStrategy();

	@override
	void pushState(Object? state, String title, String url) {
		// 改用 replaceState：不新增 history entry。
		replaceState(state, title, url);
	}
}

// ===== PWA install hint =====

/// 回傳 PWA「加到主畫面」引導標籤；已 standalone 時回 null。
///
/// 文案不在這裡定義（見 [interop.dart] 的 `pwaInstallHint` 說明）。
/// 桌機瀏覽器直接回 null：桌機通常不會把網頁「加到主畫面」當作主要使用方式，
/// 多顯示一條提示反而干擾。
String? pwaInstallHintImpl() {
	if (!_isMobileBrowser()) return null;
	if (_isStandalone()) return null;
	return _isSafari() ? "safari" : "generic";
}

/// 偵測「已以 PWA 啟動」（不是在一般瀏覽器分頁裡）。
///
/// - 大多數瀏覽器：`matchMedia("(display-mode: X)")`，X 涵蓋 manifest 可能
///   設定的所有「非 browser」模式（standalone / fullscreen / minimal-ui）。
///   我們 manifest 目前是 fullscreen；漏掉就會誤判成未安裝、繼續顯示 PWA
///   安裝提示。
/// - iOS Safari：non-standard `navigator.standalone === true`，與 manifest
///   的 display 設定無關（iOS 自家「加到主畫面」判定）。
bool _isStandalone() {
	for (final String mode in const <String>[
		"standalone",
		"fullscreen",
		"minimal-ui",
	]) {
		try {
			if (web.window.matchMedia("(display-mode: $mode)").matches) {
				return true;
			}
		} catch (_) {}
	}
	try {
		final bool? s = (web.window.navigator as _NavStandalone).standalone;
		if (s == true) return true;
	} catch (_) {}
	return false;
}

@JS()
extension type _NavStandalone(JSObject _) implements JSObject {
	external bool? get standalone;
}

// ===== Debug 後門：URL query 讀 (n, seed) =====

/// 從 `window.location.search` 解析 `?n=...&seed=...`。
/// 兩個都成功 parse 才回；任一缺失 / 非整數 → null。
({int n, int seed})? readDebugLevelQueryImpl() {
	try {
		final String search = web.window.location.search;
		if (search.isEmpty) return null;
		// search 以 "?" 開頭、去掉再拆
		final String s = search.startsWith("?") ? search.substring(1) : search;
		final Map<String, String> params = <String, String>{};
		for (final String pair in s.split("&")) {
			if (pair.isEmpty) continue;
			final int eq = pair.indexOf("=");
			if (eq < 0) continue;
			params[Uri.decodeComponent(pair.substring(0, eq))] =
					Uri.decodeComponent(pair.substring(eq + 1));
		}
		final int? n = int.tryParse(params["n"] ?? "");
		final int? seed = int.tryParse(params["seed"] ?? "");
		if (n == null || seed == null) return null;
		return (n: n, seed: seed);
	} catch (_) {
		return null;
	}
}

/// 在新分頁開啟外部 URL（給「請作者喝咖啡」等外連按鈕用）。
///
/// `noopener` 確保新分頁無法回頭操作 opener、`noreferrer` 不送 Referer。
int? webScreenAngleImpl() {
	try {
		return web.window.screen.orientation.angle % 360;
	} catch (_) {}
	// iOS 16.4 以前的 Safari 沒有 screen.orientation，退回舊的 window.orientation（-90 / 0 / 90 / 180）
	try {
		final JSAny? v = web.window.getProperty("orientation".toJS);
		if (v.isA<JSNumber>()) return ((v! as JSNumber).toDartInt % 360 + 360) % 360;
	} catch (_) {}
	return null;
}

void openExternalUrlImpl(String url) {
	web.window.open(url, "_blank", "noopener,noreferrer");
}

/// 偵測 Safari（含 iOS Safari）；排除 Chrome / Edge / Firefox（UA 也含 "Safari"）。
bool _isSafari() {
	final String ua = web.window.navigator.userAgent;
	if (ua.contains("CriOS") || ua.contains("FxiOS") || ua.contains("EdgiOS")) {
		return false;
	}
	if (ua.contains("Chrome") || ua.contains("Chromium") || ua.contains("Edg/")) {
		return false;
	}
	return ua.contains("Safari");
}

// ===== 3D 支援 =====

/// flutter_scene 的 web 後端需要 OffscreenCanvas 上的 WebGL2。檢查用的 context 立刻釋放，
/// 不佔瀏覽器的 WebGL context 數量上限。
final bool supports3dImpl = _checkSupports3d();

bool _checkSupports3d() {
	try {
		if (!globalContext.has("OffscreenCanvas")) return false;
		final JSObject? gl = web.OffscreenCanvas(1, 1).getContext("webgl2");
		if (gl == null) return false;
		(gl as web.WebGL2RenderingContext).getExtension("WEBGL_lose_context")
				?.callMethod<JSAny?>("loseContext".toJS);
		return true;
	} catch (_) {
		return false;
	}
}

// ===== Analytics 用的環境資訊 =====

String? webLaunchModeImpl() => _isStandalone() ? "pwa" : "browser";

({int elapsedMs, bool swControlled})? webLoadTimingImpl() {
	try {
		final int elapsed = web.window.performance.now().round();
		bool controlled = false;
		try {
			// 非 secure context（例如區網 http）沒有 navigator.serviceWorker。
			controlled = web.window.navigator.serviceWorker.controller != null;
		} catch (_) {}
		return (elapsedMs: elapsed, swControlled: controlled);
	} catch (_) {
		return null;
	}
}

// ===== Audio Session =====

void installPlaybackAudioSessionImpl() {
	try {
		final JSObject navigator = web.window.navigator as JSObject;
		if (!navigator.has("audioSession")) return;
		navigator.getProperty<JSObject>("audioSession".toJS).setProperty("type".toJS, "playback".toJS);
	} catch (_) {}
}
