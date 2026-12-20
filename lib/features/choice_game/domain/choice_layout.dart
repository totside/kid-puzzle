import "dart:math";

import "package:flutter/painting.dart";

/// 選擇題遊戲的版面：題目區與每個選項的位置（畫面座標）。
///
/// 直向時題目在上、選項在下；橫向時題目在左、選項在右。
/// 右上角留給關閉按鈕：直向時整排上方都留，橫向時選項區右側留。
class ChoiceLayout {
	const ChoiceLayout({required this.question, required this.options});

	final Rect question;
	final List<Rect> options;

	/// 畫面四周至少留的邊
	static const double margin = 20;

	/// 選項之間、題目區與選項區之間的間距
	static const double gap = 16;

	/// 關閉按鈕（56 + 邊距 12）佔掉的範圍，再多留一些不要貼在一起
	static const double closeReserve = 100;

	/// 題目區在主軸上佔的比例（直向是高度、橫向是寬度）
	static const double questionShare = 0.42;

	/// [optionAspect]：選項的寬高比（圖片選項 1，文字選項較寬）。
	/// [maxOptionHeight]：選項最高多少（避免平板上大得誇張）。
	static ChoiceLayout compute({
		required Size size,
		required EdgeInsets safe,
		required int optionCount,
		required double optionAspect,
		double maxOptionHeight = 240,
	}) {
		final Rect content = Rect.fromLTRB(
			safe.left + margin,
			safe.top + margin,
			size.width - safe.right - margin,
			size.height - safe.bottom - margin,
		);
		final Rect questionArea;
		final Rect optionArea;
		if (size.height > size.width) {
			final double top = safe.top + closeReserve;
			final double h = content.bottom - top;
			final double qh = h * questionShare;
			questionArea = Rect.fromLTRB(content.left, top, content.right, top + qh);
			optionArea = Rect.fromLTRB(content.left, top + qh + gap, content.right, content.bottom);
		} else {
			final double qw = content.width * questionShare;
			questionArea = Rect.fromLTRB(content.left, content.top, content.left + qw, content.bottom);
			optionArea = Rect.fromLTRB(
				content.left + qw + gap,
				content.top,
				max(content.left + qw + gap, size.width - safe.right - closeReserve),
				content.bottom,
			);
		}
		return ChoiceLayout(
			question: questionArea,
			options: gridRects(
				area: optionArea,
				count: optionCount,
				aspect: optionAspect,
				gap: gap,
				maxHeight: maxOptionHeight,
			),
		);
	}

	/// 把 [count] 個寬高比 [aspect] 的格子排進 [area]：窮舉欄數、取格子最大的排法，
	/// 整體置中；最後一列不滿時該列置中。
	static List<Rect> gridRects({
		required Rect area,
		required int count,
		required double aspect,
		required double gap,
		double maxHeight = double.infinity,
	}) {
		if (count <= 0 || area.isEmpty) return const <Rect>[];
		int bestCols = 1;
		double bestW = -1;
		for (int cols = 1; cols <= count; cols++) {
			final int rows = (count + cols - 1) ~/ cols;
			final double cellW = (area.width - (cols - 1) * gap) / cols;
			final double cellH = (area.height - (rows - 1) * gap) / rows;
			final double w = min(cellW, min(cellH, maxHeight) * aspect);
			// 一樣大時取欄數少的（比較方正）
			if (w > bestW + 0.5) {
				bestW = w;
				bestCols = cols;
			}
		}
		final double w = max(0, bestW);
		final double h = w / aspect;
		final int cols = bestCols;
		final int rows = (count + cols - 1) ~/ cols;
		final double totalH = rows * h + (rows - 1) * gap;
		final double top = area.top + (area.height - totalH) / 2;
		final List<Rect> rects = <Rect>[];
		for (int r = 0; r < rows; r++) {
			final int inRow = min(cols, count - r * cols);
			final double rowW = inRow * w + (inRow - 1) * gap;
			final double left = area.left + (area.width - rowW) / 2;
			for (int c = 0; c < inRow; c++) {
				rects.add(Rect.fromLTWH(left + c * (w + gap), top + r * (h + gap), w, h));
			}
		}
		return rects;
	}
}
