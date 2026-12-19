// 手機轉向時，讓遊戲畫面上的東西「停在實體上原本的位置」。
//
// 做法：版面一律在「基準座標」（橫向的虛擬畫面）裡計算，畫面上的位置 = 基準座標轉 q 個 90°。
// 手機每轉一次（橫 ↔ 直），q 依轉的方向 +1 或 -1，於是轉向前後各物件的實體位置不變，
// 只是畫面座標換了；物件本身（卡片、拼片）一律畫成正向，等於各自原地轉了 90°（瞬間，不做動畫）。
//
// 方向來自 [ScreenRotation]（裝置逆時針轉 90° 時角度 +90）。查不到時固定當成 +1：
// 版面仍然正確，只是實體位置可能對調到另一側。
//
// 座標轉換（W、H 為轉換前畫面的寬高）：
// - 一次 +1：(x, y) → (y, W - x)（裝置逆時針轉 90°，原本右上角變成左上角）
// - 一次 -1：(x, y) → (H - y, x)

import "package:flutter/widgets.dart";

import "../../core/system/screen_rotation.dart";

class ScreenTurnTracker {
	/// 基準座標要轉幾個 90°（0~3）才是目前的畫面座標。
	int _turns = 0;
	bool? _landscape;
	int? _angle;

	/// 上一次換方向時用了預設方向（當時查不到角度），之後查到可以修正。
	int? _fallbackFrom;

	int get turns => _turns;

	/// 依目前畫面尺寸更新並回傳 [turns]。每次 build 呼叫。
	///
	/// 第一次呼叫（關卡開始時的方向）：橫向 0、直向 1。
	int update(Size size) {
		final bool landscape = size.width >= size.height;
		final int? angle = ScreenRotation.current;
		if (_landscape == null) {
			_turns = landscape ? 0 : 1;
		} else if (landscape != _landscape) {
			final int? delta = _deltaOf(_angle, angle);
			if (delta != null) {
				_turns = (_turns + delta) % 4;
				_fallbackFrom = null;
			} else {
				_fallbackFrom = _turns;
				_turns = (_turns + 1) % 4;
			}
		}
		_landscape = landscape;
		if (angle != null) _angle = angle;
		// 保險：奇偶跟畫面方向對不上時（例如漏掉一次轉向），補轉一次
		if ((_turns.isEven) != landscape) _turns = (_turns + 1) % 4;
		return _turns;
	}

	/// Android 的角度晚於新尺寸送到時呼叫：若上一次換方向用了預設方向，用正確的方向重算。
	/// 回傳 true 表示 [turns] 有改變、呼叫端要重畫。
	bool correct(int? previousAngle, int? angle) {
		final int? from = _fallbackFrom;
		if (from == null) return false;
		final int? delta = _deltaOf(previousAngle, angle);
		if (delta == null) return false;
		_fallbackFrom = null;
		_angle = angle;
		final int fixed = (from + delta) % 4;
		if (fixed == _turns) return false;
		_turns = fixed;
		return true;
	}

	/// 上一次記下的角度（給 [correct] 用）。
	int? get lastAngle => _angle;

	static int? _deltaOf(int? from, int? to) {
		if (from == null || to == null) return null;
		final int d = ((to - from) % 360 + 360) % 360;
		if (d == 90) return 1;
		if (d == 270) return -1;
		return null;
	}
}

/// 基準座標（[base] 為基準畫面尺寸）轉 [turns] 次到畫面座標。
Offset turnOffset(Offset p, Size base, int turns) {
	Offset q = p;
	Size s = base;
	for (int i = 0; i < turns % 4; i++) {
		q = Offset(q.dy, s.width - q.dx);
		s = Size(s.height, s.width);
	}
	return q;
}

/// 畫面座標轉回基準座標（[turnOffset] 的反向）；[screen] 為目前畫面尺寸。
Offset unturnOffset(Offset p, Size screen, int turns) {
	Offset q = p;
	Size s = screen;
	for (int i = 0; i < turns % 4; i++) {
		// 反向一次：(x, y) → (H - y, x)
		q = Offset(s.height - q.dy, q.dx);
		s = Size(s.height, s.width);
	}
	return q;
}

/// 矩形版的 [turnOffset]。
Rect turnRect(Rect r, Size base, int turns) =>
		Rect.fromPoints(turnOffset(r.topLeft, base, turns), turnOffset(r.bottomRight, base, turns));

/// 目前畫面尺寸對應的基準畫面尺寸（轉奇數次時寬高互換）。
Size baseSizeOf(Size screen, int turns) => turns.isOdd ? Size(screen.height, screen.width) : screen;

/// 把畫面的安全區域換算成基準座標下的安全區域。
EdgeInsets baseInsetsOf(EdgeInsets screen, int turns) {
	// 每轉一次 +1：基準的 左 → 畫面的 下、上 → 左、右 → 上、下 → 右
	EdgeInsets e = screen;
	for (int i = 0; i < turns % 4; i++) {
		e = EdgeInsets.fromLTRB(e.bottom, e.left, e.top, e.right);
	}
	return e;
}

/// [ScreenTurnTracker.turns] 前後的差換成這次轉了幾次：+1、-1，或 0（沒有換方向）。
int turnDeltaOf(int before, int after) {
	final int d = ((after - before) % 4 + 4) % 4;
	if (d == 1) return 1;
	if (d == 3) return -1;
	return 0;
}

/// 拼圖散落區的位置換算：手機轉向（[delta] = ±1）時，把舊散落區內的位置轉 90° 對應到新散落區，
/// 讓拼片停在實體上原本的位置。
///
/// 散落區一律在「離底板遠」的一側（橫向在右、直向在上）；手機往另一個方向轉時，
/// 單純轉 90° 會讓散落區對應到底板那一側，這時沿垂直底板的方向翻轉。
/// 不在散落區內的點（例如放在底板上但沒吸附的拼片）照同樣規則換算，呼叫端再夾回畫面內。
///
/// [fromLandscape]：轉向前是不是橫向（散落區在右）。
Offset remapScatterPoint(
	Offset p,
	Rect oldScatter,
	Rect newScatter,
	int delta, {
	required bool fromLandscape,
}) {
	final bool oldLandscape = fromLandscape;
	double u = oldScatter.width > 0 ? (p.dx - oldScatter.left) / oldScatter.width : 0.5;
	double v = oldScatter.height > 0 ? (p.dy - oldScatter.top) / oldScatter.height : 0.5;
	// 舊散落區「離底板最遠」的點：橫向是右緣、直向是上緣
	double fu = oldLandscape ? 1 : 0.5;
	double fv = oldLandscape ? 0.5 : 0;
	(double, double) rot(double a, double b) {
		if (delta == 1) return (b, 1 - a);
		if (delta == -1) return (1 - b, a);
		return (a, b);
	}
	(u, v) = rot(u, v);
	(fu, fv) = rot(fu, fv);
	final bool newLandscape = delta == 0 ? oldLandscape : !oldLandscape;
	if (newLandscape && fu < 0.5) u = 1 - u;
	if (!newLandscape && fv > 0.5) v = 1 - v;
	return Offset(newScatter.left + u * newScatter.width, newScatter.top + v * newScatter.height);
}
