// 非 web 平台：用 dart:io 的 HttpClient 查 GitHub 最新 Release（不另外引入 http 套件）。

import "dart:async";
import "dart:convert";
import "dart:io";

/// 查 [apiUrl]（GitHub `releases/latest` API）回傳的 `tag_name`。
///
/// 任何失敗（離線、逾時、限流 403、非 200、JSON 格式不對）一律回 null。
/// 只送必要的 header，不帶任何使用者資料。
Future<String?> fetchLatestReleaseTagImpl(
	String apiUrl, {
	required String userAgent,
	required Duration timeout,
}) async {
	final HttpClient client = HttpClient()..connectionTimeout = timeout;
	try {
		return await _fetch(client, apiUrl, userAgent).timeout(timeout);
	} catch (_) {
		return null;
	} finally {
		client.close(force: true);
	}
}

Future<String?> _fetch(HttpClient client, String apiUrl, String userAgent) async {
	final HttpClientRequest request = await client.getUrl(Uri.parse(apiUrl));
	request.headers.set(HttpHeaders.acceptHeader, "application/vnd.github+json");
	request.headers.set(HttpHeaders.userAgentHeader, userAgent);
	final HttpClientResponse response = await request.close();
	if (response.statusCode != HttpStatus.ok) {
		// 把連線收乾淨即可，內容不需要
		await response.drain<void>();
		return null;
	}
	final String body = await response.transform(utf8.decoder).join();
	final Object? json = jsonDecode(body);
	if (json is! Map) return null;
	final Object? tag = json["tag_name"];
	return tag is String ? tag : null;
}
