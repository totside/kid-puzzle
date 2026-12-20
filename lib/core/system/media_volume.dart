import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

/// 系統媒體音量（只有 Android 讀得到）。
///
/// 網頁版瀏覽器不開放系統音量與靜音狀態；iPhone 的靜音開關改由
/// `installPlaybackAudioSession`（interop）讓音訊不受影響。
class MediaVolume {
	MediaVolume._();

	static const MethodChannel _channel = MethodChannel("kid_puzzle/system");

	/// 這個平台能不能讀到音量。
	static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

	/// 媒體音量是否為 0。讀不到（其他平台、原生端失敗）一律回 false，不打擾使用者。
	static Future<bool> isMuted() async {
		if (!supported) return false;
		try {
			final int? volume = await _channel.invokeMethod<int>("getMediaVolume");
			return volume == 0;
		} catch (e) {
			debugPrint("MediaVolume.isMuted failed: $e");
			return false;
		}
	}
}
