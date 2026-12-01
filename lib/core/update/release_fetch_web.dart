// Web 平台：網頁版會自動更新，不做更新檢查；也避免 import dart:io。

Future<String?> fetchLatestReleaseTagImpl(
	String apiUrl, {
	required String userAgent,
	required Duration timeout,
}) async => null;
