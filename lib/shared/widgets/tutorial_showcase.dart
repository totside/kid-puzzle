import "package:flutter/material.dart";

/// 教學步驟（[Showcase] / [Showcase.withWidget]）的外層包裝：螢幕尺寸改變或
/// 字型載入完成時，強制 showcaseview 重新計算目標位置與氣泡排版。
///
/// 用法：`TutorialShowcase(builder: (_) => Showcase.withWidget(...))`。
///
/// 為什麼需要（showcaseview 5.1.0 的行為）：
/// - 套件只在 [Showcase] 自己 build 時才重算根畫面尺寸、更新 overlay。
///   [Showcase] 通常位在不依賴 MediaQuery 的子樹裡，切換全螢幕、轉向等尺寸
///   變動不會讓它重建，氣泡就停在舊的位置與大小。
/// - overlay 內的 MediaQuery 是第一次顯示時抓的快照（`late final`），之後
///   不會更新；氣泡內容不要讀 `MediaQuery.size`，要尺寸請用 [View]。
/// - 網頁版的中文字型是分段下載的，教學開始後才載到的字會改變文字寬度；
///   氣泡的高度若在字型到齊前量好，就會偏大或被截斷。
///
/// 這裡依賴 `MediaQuery.sizeOf`（尺寸變動時重建）並監聽
/// [PaintingBinding.systemFonts]（字型載入時重建），每次都產生新的 [Showcase]
/// instance，讓套件走 build → 重算根尺寸 → 重建 overlay 的流程。
class TutorialShowcase extends StatefulWidget {
	const TutorialShowcase({super.key, required this.builder});

	/// 回傳要顯示的 [Showcase]。每次重建都會呼叫，必須產生新的 widget instance。
	final WidgetBuilder builder;

	@override
	State<TutorialShowcase> createState() => _TutorialShowcaseState();
}

class _TutorialShowcaseState extends State<TutorialShowcase> {
	@override
	void initState() {
		super.initState();
		PaintingBinding.instance.systemFonts.addListener(_onFontsChanged);
	}

	@override
	void dispose() {
		PaintingBinding.instance.systemFonts.removeListener(_onFontsChanged);
		super.dispose();
	}

	void _onFontsChanged() {
		if (mounted) setState(() {});
	}

	@override
	Widget build(BuildContext context) {
		// 只為了建立依賴：尺寸改變時重建，讓 Showcase 重新計算位置。
		MediaQuery.sizeOf(context);
		return widget.builder(context);
	}
}
