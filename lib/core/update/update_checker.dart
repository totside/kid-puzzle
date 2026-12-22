import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:package_info_plus/package_info_plus.dart";

import "../analytics/analytics_service.dart";
import "../storage/settings_repository.dart";
import "../system/interop.dart";
import "release_fetch_io.dart" if (dart.library.js_interop) "release_fetch_web.dart";

/// [UpdateChecker.startDownload] 的結果。
enum UpdateDownloadResult {
	/// 已交給系統 DownloadManager 下載（進度與完成顯示在通知列）
	started,

	/// 上一次的下載還在進行中，沒有重複下載
	alreadyRunning,

	/// DownloadManager 不能用，改用瀏覽器開下載網址
	browser,

	/// 都失敗了
	failed,
}

/// 最近一次下載新版 APK 的狀態（原生端 `updateDownloadStatus`）。
enum UpdateDownloadState {
	/// 沒有下載，或下載的不是目前的最新版
	none,

	/// 下載中（含等待網路、暫停）
	running,

	/// 下載完成，可以安裝
	done,

	/// 下載失敗
	failed,
}

/// [UpdateChecker.install] 的結果。
enum UpdateInstallResult {
	/// 已開啟安裝畫面
	opened,

	/// 找不到下載好的檔案
	missing,

	/// 開不了安裝畫面
	failed,
}

/// Android 版的更新檢查。
///
/// Android 版是從 GitHub Release 下載 APK 安裝的，不像網頁版會自動更新，所以在
/// 啟動時查 GitHub 最新 Release，有新版就在首頁齒輪加小紅點、家長頁顯示提示卡
/// （首頁是小朋友在點的，不跳對話框）。網頁版、iOS 完全不做。
///
/// - 24 小時最多實際連線一次；時間與查到的新版本號存在 [SettingsRepository]。
/// - 24 小時內不連線時用快取的版本號判斷，已知有新版時重開 App 紅點仍在；
///   快取的版本已 ≤ 目前版本（使用者已更新）就清掉。
/// - 任何失敗（離線、限流 403、格式不對）一律安靜略過。
///
/// 詳見 CLAUDE.md「更新檢查（Android）」。
class UpdateChecker extends ChangeNotifier {
	UpdateChecker._();

	static final UpdateChecker instance = UpdateChecker._();

	static const String _apiUrl =
			"https://api.github.com/repos/totside/kid-puzzle/releases/latest";

	static const MethodChannel _channel = MethodChannel("kid_puzzle/system");

	/// 「下載新版」下載的網址（`tools/release.ps1` 上傳的固定檔名）。
	static const String downloadUrl =
			"https://github.com/totside/kid-puzzle/releases/latest/download/kid-puzzle.apk";

	static const String _userAgent = "kid-puzzle-update-check";
	static const Duration _timeout = Duration(seconds: 10);
	static const Duration _checkInterval = Duration(hours: 24);

	/// 目前 App 的版本（pubspec 的 x.y.z，不含 build 號）；檢查前為 null。
	String? get currentVersion => _currentVersion;
	String? _currentVersion;

	/// 比目前版本新的最新版本；沒有新版（或尚未檢查）為 null。
	String? get latestVersion => _latestVersion;
	String? _latestVersion;

	bool get hasUpdate => _latestVersion != null;

	/// 最近一次下載的狀態；只看下載的是不是目前的最新版（下載舊的最新版之後又出了新版時視為 none）。
	UpdateDownloadState get downloadState => _downloadState;
	UpdateDownloadState _downloadState = UpdateDownloadState.none;

	/// 下載進度 0～1；不知道總大小時為 null。
	double? get downloadProgress => _downloadProgress;
	double? _downloadProgress;

	/// 下載中每秒查一次進度。
	Timer? _pollTimer;
	static const Duration _pollInterval = Duration(seconds: 1);

	/// 這個平台要不要做更新檢查：只有 Android App。
	static bool get isSupported =>
			!kIsWeb && defaultTargetPlatform == TargetPlatform.android;

	bool _started = false;

	/// App 啟動時呼叫一次（fire-and-forget）；不支援的平台直接返回。
	Future<void> check(SettingsRepository settings) async {
		if (!isSupported || _started) return;
		_started = true;
		try {
			await _check(settings);
		} catch (e) {
			debugPrint("UpdateChecker.check failed: $e");
		}
		// 已經裝好新版時，原生端查狀態會順便刪掉下載的 APK（約 100 MB）
		await refreshDownloadStatus();
	}

	Future<void> _check(SettingsRepository settings) async {
		final PackageInfo info = await PackageInfo.fromPlatform();
		final String? current = normalizeVersion(info.version);
		if (current == null) return;
		_currentVersion = current;

		final DateTime now = DateTime.now();
		final DateTime? lastChecked = settings.updateCheckedAt;
		final bool recentlyChecked = lastChecked != null &&
				!now.isBefore(lastChecked) &&
				now.difference(lastChecked) < _checkInterval;
		if (recentlyChecked) {
			await _applyCached(settings, current);
			return;
		}

		// 連線前就記下時間：失敗也算一次，24 小時內不重試（避免離線 / 被限流時每次開都連）。
		await settings.setUpdateCheckedAt(now);
		final String? tag = await fetchLatestReleaseTagImpl(
			_apiUrl,
			userAgent: _userAgent,
			timeout: _timeout,
		);
		final String? latest = tag == null ? null : normalizeVersion(tag);
		if (latest == null) {
			// 查詢失敗：沿用之前快取的結果
			await _applyCached(settings, current);
			return;
		}
		if (compareVersions(latest, current) > 0) {
			await settings.setUpdateLatestVersion(latest);
			_setLatest(latest);
			unawaited(AnalyticsService.instance.logUpdateAvailable(
				latestVersion: latest,
				currentVersion: current,
			));
		} else {
			await settings.setUpdateLatestVersion(null);
			_setLatest(null);
		}
	}

	/// 用快取的最新版本號判斷；快取已 ≤ 目前版本（使用者已更新）就清掉。
	Future<void> _applyCached(SettingsRepository settings, String current) async {
		final String? cached = settings.updateLatestVersion;
		if (cached == null) return;
		final String? normalized = normalizeVersion(cached);
		if (normalized != null && compareVersions(normalized, current) > 0) {
			_setLatest(normalized);
		} else {
			await settings.setUpdateLatestVersion(null);
			_setLatest(null);
		}
	}

	/// 家長頁「下載新版」：交給原生端用系統 DownloadManager 下載（見 UpdateDownloader.kt）。
	///
	/// 不用瀏覽器開下載網址：Chrome 約 150 版起用 Custom Tab 下載 APK 常卡在 100% 不會完成。
	/// 原生端失敗或沒有這個 channel 時，退回用瀏覽器開。
	Future<UpdateDownloadResult> startDownload() async {
		try {
			final String? r = await _channel.invokeMethod<String>(
				"downloadUpdate",
				<String, String>{"url": downloadUrl, "version": _latestVersion ?? "latest"},
			);
			switch (r) {
				case "started":
					await refreshDownloadStatus();
					return UpdateDownloadResult.started;
				case "already_running":
					await refreshDownloadStatus();
					return UpdateDownloadResult.alreadyRunning;
				case "browser":
					return UpdateDownloadResult.browser;
				case "failed":
					return UpdateDownloadResult.failed;
			}
		} catch (e) {
			debugPrint("UpdateChecker.startDownload failed: $e");
		}
		openExternalUrl(downloadUrl);
		return UpdateDownloadResult.browser;
	}

	/// 向原生端查最近一次下載的狀態；下載中會每秒再查一次，直到結束。
	Future<void> refreshDownloadStatus() async {
		if (!isSupported) return;
		UpdateDownloadState state = UpdateDownloadState.none;
		double? progress;
		try {
			final Map<Object?, Object?>? r =
					await _channel.invokeMapMethod<Object?, Object?>("updateDownloadStatus");
			final String? version = r?["version"] as String?;
			final String? normalized = version == null ? null : normalizeVersion(version);
			// 下載的不是目前的最新版（之後又出了新版）就當作沒下載
			if (r != null && _latestVersion != null && normalized == _latestVersion) {
				state = switch (r["state"]) {
					"running" => UpdateDownloadState.running,
					"done" => UpdateDownloadState.done,
					"failed" => UpdateDownloadState.failed,
					_ => UpdateDownloadState.none,
				};
				final num? p = r["progress"] as num?;
				progress = p == null || p < 0 ? null : p.toDouble();
			}
		} catch (e) {
			debugPrint("UpdateChecker.refreshDownloadStatus failed: $e");
		}
		if (state == UpdateDownloadState.running) {
			_pollTimer ??= Timer.periodic(_pollInterval, (_) => refreshDownloadStatus());
		} else {
			_pollTimer?.cancel();
			_pollTimer = null;
		}
		if (state != _downloadState || progress != _downloadProgress) {
			_downloadState = state;
			_downloadProgress = progress;
			notifyListeners();
		}
	}

	/// 開啟已下載好的新版 APK 的安裝畫面（見 UpdateDownloader.kt 的 install）。
	Future<UpdateInstallResult> install() async {
		try {
			final String? r = await _channel.invokeMethod<String>("installUpdate");
			switch (r) {
				case "opened":
					return UpdateInstallResult.opened;
				case "missing":
					await refreshDownloadStatus();
					return UpdateInstallResult.missing;
			}
		} catch (e) {
			debugPrint("UpdateChecker.install failed: $e");
		}
		return UpdateInstallResult.failed;
	}

	void _setLatest(String? value) {
		if (_latestVersion == value) return;
		_latestVersion = value;
		notifyListeners();
	}

	/// 把 tag / versionName 正規化成 `x.y.z`：去掉開頭的 `v`、`+build` 與 `-prerelease`，
	/// 每段都必須是非負整數。格式不對回 null。
	static String? normalizeVersion(String raw) {
		String s = raw.trim();
		if (s.startsWith("v") || s.startsWith("V")) s = s.substring(1);
		final int cut = s.indexOf(RegExp(r"[+\-]"));
		if (cut >= 0) s = s.substring(0, cut);
		if (s.isEmpty) return null;
		final List<String> parts = s.split(".");
		for (final String p in parts) {
			final int? n = int.tryParse(p);
			if (n == null || n < 0) return null;
		}
		return parts.map((String p) => int.parse(p).toString()).join(".");
	}

	/// 逐段數字比較（缺的段視為 0）：a > b 回正數、相等回 0、a < b 回負數。
	/// 兩者都必須是 [normalizeVersion] 過的字串。
	static int compareVersions(String a, String b) {
		final List<int> pa = a.split(".").map(int.parse).toList();
		final List<int> pb = b.split(".").map(int.parse).toList();
		final int len = pa.length > pb.length ? pa.length : pb.length;
		for (int i = 0; i < len; i++) {
			final int x = i < pa.length ? pa[i] : 0;
			final int y = i < pb.length ? pb[i] : 0;
			if (x != y) return x.compareTo(y);
		}
		return 0;
	}
}
