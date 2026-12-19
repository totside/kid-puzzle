import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:kid_puzzle/features/shared/screen_turns.dart";

void main() {
	const Size base = Size(800, 400);

	test("轉一次 +1：右上角變成左上角，畫面寬高互換", () {
		expect(turnOffset(const Offset(800, 0), base, 1), Offset.zero);
		expect(turnOffset(Offset.zero, base, 1), const Offset(0, 800));
		final Rect r = turnRect(const Rect.fromLTWH(700, 0, 100, 50), base, 1);
		expect(r, const Rect.fromLTWH(0, 0, 50, 100));
	});

	test("轉四次回到原位；unturn 是 turn 的反向", () {
		const Offset p = Offset(123, 45);
		expect(turnOffset(p, base, 4), p);
		for (int t = 0; t < 4; t++) {
			final Offset screen = turnOffset(p, base, t);
			final Size screenSize = baseSizeOf(base, t);
			final Offset back = unturnOffset(screen, screenSize, t);
			expect((back - p).distance, lessThan(1e-9), reason: "turns=$t");
		}
	});

	test("安全區域換算：基準的右側（關閉按鈕）轉一次後在畫面上方", () {
		// 畫面（直向）上方 30、下方 10 → 基準（橫向）右 30、左 10
		final EdgeInsets b = baseInsetsOf(const EdgeInsets.fromLTRB(0, 30, 0, 10), 1);
		expect(b, const EdgeInsets.fromLTRB(10, 0, 30, 0));
	});

	test("ScreenTurnTracker：直向開始為 1，橫直切換時奇偶一定跟方向一致", () {
		final ScreenTurnTracker t = ScreenTurnTracker();
		expect(t.update(const Size(400, 800)), 1);
		expect(t.update(const Size(800, 400)).isEven, isTrue);
		expect(t.update(const Size(400, 800)).isOdd, isTrue);
	});
}
