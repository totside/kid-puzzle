import "package:flutter/material.dart";

/// 全 App 共用色票。
class AppColors {
	// 私有建構子，禁止實體化
	AppColors._();

	/// 主色：明亮天藍，給小朋友親切感
	static const Color primary = Color(0xFF4FC3F7);

	/// 強調色：橘黃，用於按鈕高亮、慶祝動畫
	static const Color accent = Color(0xFFFFB74D);

	/// 拼圖盤背景（淡米色）
	static const Color boardBackground = Color(0xFFFFF8E1);

	/// 拼圖塊散落區的背景（淡綠）
	static const Color pieceArea = Color(0xFFE8F5E9);

	/// 拼圖塊外圍描邊
	static const Color pieceBorder = Color(0xFF424242);

	/// 切割線提示（虛線）顏色
	static const Color cutLineHint = Color(0x66424242);

	/// 過關慶祝背景遮罩
	static const Color celebrationMask = Color(0x80000000);

	// 2026-12 美術改版（溫馨親子空間）----

	/// 暖米白：首頁背景圖的牆面色、網頁版載入畫面底色
	static const Color cream = Color(0xFFF7F1E6);

	/// 深棕：淺色背景上的文字與圖示
	static const Color ink = Color(0xFF5A4030);

	/// 蜂蜜橘：網頁版載入進度條、家長區的開關與強調色
	static const Color honey = Color(0xFFF0A24A);

	/// 深蜂蜜：放白字的按鈕底色、米白底上的強調文字（蜂蜜橘對比不夠）
	static const Color honeyDeep = Color(0xFFC07025);

	/// 紙白：米白背景上的卡片
	static const Color paper = Color(0xFFFFFCF7);
}
