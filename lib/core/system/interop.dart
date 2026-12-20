// Web 平台特有操作的統一入口；其他平台一律 no-op。
//
// 透過 conditional import 自動切換實作：
// - Web：interop_web.dart — 走 dart:js_interop 與 package:web。
// - 其他：interop_stub.dart。
import "interop_stub.dart" if (dart.library.js_interop) "interop_web.dart";

/// 嘗試請求「全螢幕 + 鎖定橫向」。
///
/// 只在 web 手機瀏覽器有效；必須在 user gesture handler 內呼叫。
/// 失敗（瀏覽器不支援、user 拒絕、已是全螢幕）一律靜默吞掉。
Future<void> requestFullscreenLandscape() => requestFullscreenLandscapeImpl();

/// 手機瀏覽器（非 PWA）離開全螢幕後，下一次觸碰畫面就重新進入全螢幕。
///
/// 啟動時呼叫一次；其他平台 no-op。家長區由 `TopRouteObserver` 暫停。
void installAutoFullscreen() => installAutoFullscreenImpl();

/// 網頁版把 Audio Session 設成 `playback`（`navigator.audioSession.type`）。
///
/// iPhone Safari 的 Web Audio 預設跟著側邊的靜音開關靜音，很多家長不知道，
/// 聽音找物等要靠聲音的遊戲就會「完全沒聲音」。設成 playback 後像影片一樣照常發聲。
/// 不支援的瀏覽器（Safari 16 以前、其他瀏覽器）沒有這個屬性，維持原狀。其他平台 no-op。
void installPlaybackAudioSession() => installPlaybackAudioSessionImpl();

/// 暫停 / 恢復 [installAutoFullscreen] 的行為。
void setAutoFullscreenPaused(bool paused) => setAutoFullscreenPausedImpl(paused);

/// 目前頁面能不能直向顯示（web）：不行時，全螢幕狀態下鎖定橫向；可以時解除鎖定。
///
/// 由 `TopRouteObserver` 依頁面切換；其他平台 no-op（Android 走 SystemChrome）。
void setPortraitAllowed(bool allowed) => setPortraitAllowedImpl(allowed);

/// Dispatch `flutter-home-ready` DOM event：首頁圖片都解碼好了。
///
/// 給 web/index.html 的載入畫面收訊號用；其他平台 no-op。
void dispatchHomeReadyEvent() => dispatchHomeReadyEventImpl();

/// Dispatch `flutter-fonts-ready` DOM event。
///
/// 給 web/index.html 的 spinner 隱藏邏輯收訊號用；其他平台 no-op。
void dispatchFontsReadyEvent() => dispatchFontsReadyEventImpl();

/// 安裝「不寫入瀏覽器 history」的 UrlStrategy。
///
/// Flutter Web 預設每次 Navigator.pushNamed 都會 `history.pushState`，
/// 結果 iOS Safari / standalone PWA 的左/右邊緣手勢就會觸發 back / forward
/// 換頁。把所有 pushState 改成 replaceState 之後 history 長度永遠 = 1，
/// 邊緣手勢無事可做。其他平台 no-op。
void installNoHistoryUrlStrategy() => installNoHistoryUrlStrategyImpl();

/// 回傳 PWA「加到主畫面」引導種類；不需要顯示時回 null。
///
/// 回傳值為簡單字串標籤，由 UI 端對應到實際文案（文案集中在 UI 端、
/// 一併寫入 FontReadyProbe 預熱字元集，不在 interop 層重複定義）：
/// - `"safari"`：Safari（含 iOS Safari）→ 分享選單 → 加入主畫面
/// - `"generic"`：其他瀏覽器 → 瀏覽器選單 → 加到主畫面
/// - `null`：非 web、或已 standalone（已安裝為 PWA）
///
/// 用字串而非 enum：跨 conditional import 邊界需要共用型別會被迫多開檔，
/// 標籤集合就兩個值、簡單字串更輕。
String? pwaInstallHint() => pwaInstallHintImpl();

/// Debug 後門：讀 URL query 中的 `n` 與 `seed`，回傳 (n, seed)。
///
/// 只在 web 有意義；其他平台 / 缺參數 / 解析失敗一律 null。
/// 用法：`?n=5&seed=1250263700` → 直接跳進拼圖頁用該參數 + voronoi 切割。
({int n, int seed})? readDebugLevelQuery() => readDebugLevelQueryImpl();

/// 在新分頁 / 系統瀏覽器開啟外部 URL（給「請作者喝咖啡」等外連用）。
///
/// Web 走 `window.open` + noopener；其他平台走 url_launcher 的
/// `externalApplication` 模式（Android/iOS 都會跳出系統瀏覽器）。
void openExternalUrl(String url) => openExternalUrlImpl(url);

/// 網頁版：螢幕相對裝置自然方向的旋轉角度（0 / 90 / 180 / 270；裝置逆時針轉 90° 為 90）。
/// 讀不到（不支援、非 web）回 null。
int? webScreenAngle() => webScreenAngleImpl();

/// Web 的啟動模式：`"pwa"`（已安裝、standalone）或 `"browser"`；非 web 回 null。
String? webLaunchMode() => webLaunchModeImpl();

/// Web 頁面從開始載入（navigation start）到現在的毫秒數，以及頁面是否由
/// Service Worker 提供（通常代表有快取、非首次造訪）；非 web 回 null。
({int elapsedMs, bool swControlled})? webLoadTiming() => webLoadTimingImpl();

/// 這個平台能不能跑 3D（flutter_scene）。
///
/// web 後端在 OffscreenCanvas 上建 WebGL2 context，拿不到就直接拋錯、整頁灰掉
/// （Safari 要到 iOS 17 才支援，iOS 16 不行）。原生平台要有 Impeller（Android 9 以上
/// ——9 靠 MainApplication.kt 的 hack——、非 Vivante GPU），否則 Flutter GPU 不能用。只檢查一次。
bool get supports3d => supports3dImpl;
