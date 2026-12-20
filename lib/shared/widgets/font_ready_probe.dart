import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:flutter/scheduler.dart";

import "font_ready_signal.dart";

/// 在子畫面實際內容渲染前播放的「字型偵測 probe」。
///
/// 流程：
/// 1. 先以 [child] 為內容、上方覆蓋一個透明的中文 Text + 隱藏的可量測 Text。
/// 2. 每幀讀取量測 Text 的 RenderBox 寬度，跟「合理閾值」比較。
///    - 網頁版：Flutter 從 Google Fonts 分段下載 Noto Sans TC（依常用程度切成很多段），
///      只要比平均寬度，前幾段到了就會過關，剩下的字（例如首頁教學）還是缺字。
///      所以只量中文字（漢字、注音）：這些字的寬度一律是 1 em，全部到齊時總寬度
///      剛好是「字數 × 字級」，缺一個字就會少半個字寬左右。
///    - 其他平台：系統字型，維持每字平均 ≥ [minPerCharWidth]。
///    - 最多等 [timeout]（有字型裡沒有的字時永遠不會到齊），時間到照樣放行。
/// 3. 達標就視為字型已渲染、呼叫 [notifyFontsReady]、移除 probe，[child] 變為可見。
///
/// 在未達標期間 [child] 完全透明（opacity=0 + IgnorePointer），使用者看不到也
/// 點不到 — 這樣可避免一開始的 XXXX tofu 短暫閃現、也讓教學系統等到字型 OK
/// 才啟動。
class FontReadyProbe extends StatefulWidget {
	const FontReadyProbe({
		super.key,
		required this.child,
		this.probeText = "幼兒益智遊戲開始拼圖",
		this.minPerCharWidth = 12,
		this.timeout = const Duration(seconds: 10),
	});

	final Widget child;

	/// 用來偵測的中文字串。預設為遊戲內常用字、字數足夠讓寬度差異明顯。
	final String probeText;

	/// 每字「合理寬度」下限。tofu 寬度通常 5~8 px，正常中文字 14~18 px；
	/// 12 px 是兩者中間的安全閾值。
	final double minPerCharWidth;

	/// 最多等多久（見類別說明）。
	final Duration timeout;

	@override
	State<FontReadyProbe> createState() => _FontReadyProbeState();
}

class _FontReadyProbeState extends State<FontReadyProbe> {
	static const double _fontSize = 16;

	final GlobalKey _probeKey = GlobalKey();
	final Stopwatch _elapsed = Stopwatch()..start();
	late final String _text = kIsWeb ? _fullWidthChars(widget.probeText) : widget.probeText;
	bool _ready = false;

	@override
	void initState() {
		super.initState();
		_scheduleProbe();
	}

	/// 取出寬度固定 1 em 的中文字（CJK 漢字、擴充 A、注音），去掉重複。
	static String _fullWidthChars(String text) {
		final Set<int> seen = <int>{};
		final StringBuffer out = StringBuffer();
		for (final int c in text.runes) {
			final bool cjk = (c >= 0x4E00 && c <= 0x9FFF) || (c >= 0x3400 && c <= 0x4DBF) || (c >= 0x3105 && c <= 0x312F);
			if (cjk && seen.add(c)) out.writeCharCode(c);
		}
		return out.toString();
	}

	bool _wideEnough(double width) {
		final int n = _text.runes.length;
		if (n == 0) return true;
		if (kIsWeb) {
			// 缺字（tofu）約半個字寬；容許 1/4 字的浮點誤差
			return width >= n * _fontSize - _fontSize * 0.25;
		}
		return width / n >= widget.minPerCharWidth;
	}

	void _scheduleProbe() {
		SchedulerBinding.instance.addPostFrameCallback((_) {
			if (!mounted || _ready) return;
			final RenderBox? box =
					_probeKey.currentContext?.findRenderObject() as RenderBox?;
			final bool measured = box != null && box.hasSize && _wideEnough(box.size.width);
			if (measured || _elapsed.elapsed >= widget.timeout) {
				if (!measured) debugPrint("FontReadyProbe: 等字型逾時，照樣放行");
				_elapsed.stop();
				setState(() => _ready = true);
				notifyFontsReady();
				return;
			}
			// 還沒達標、下一幀再試
			_scheduleProbe();
		});
	}

	@override
	Widget build(BuildContext context) {
		return Stack(
			children: <Widget>[
				// 子畫面：未 ready 時完全透明且不接收輸入
				IgnorePointer(
					ignoring: !_ready,
					child: Opacity(
						opacity: _ready ? 1.0 : 0.0,
						child: widget.child,
					),
				),
				// 隱藏的量測 Text — 一定要在 layout tree 內才會被 layout。
				// 用 Offstage 也行但 Offstage 不 layout；改用 Positioned + 0 opacity。
				Positioned(
					left: 0,
					top: 0,
					child: IgnorePointer(
						child: Opacity(
							opacity: 0,
							child: Text(
								_text,
								key: _probeKey,
								softWrap: false,
								style: const TextStyle(fontSize: _fontSize, height: 1, letterSpacing: 0),
							),
						),
					),
				),
			],
		);
	}
}
