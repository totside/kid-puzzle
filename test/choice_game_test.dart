import "dart:math";

import "package:flutter/painting.dart";
import "package:flutter_test/flutter_test.dart";
import "package:kid_puzzle/features/choice_game/domain/choice_layout.dart";
import "package:kid_puzzle/features/choice_game/domain/choice_question.dart";

void main() {
	group("buildChoiceQuestion", () {
		test("選項含答案、數量正確、不重複", () {
			final Random random = Random(1);
			for (int i = 0; i < 50; i++) {
				final ChoiceQuestion<int> q = buildChoiceQuestion<int>(
					answer: 3,
					distractorPool: List<int>.generate(10, (int i) => i),
					count: 4,
					random: random,
					nameOf: (int e) => "n$e",
				);
				expect(q.options.length, 4);
				expect(q.options, contains(3));
				expect(q.options.toSet().length, 4);
				expect(q.isCorrect(3), isTrue);
			}
		});

		test("名稱跟答案或其他選項相同的不選", () {
			// 0、1 跟答案 9 同名；2、3 彼此同名
			String nameOf(int e) => switch (e) { 0 || 1 || 9 => "番茄", 2 || 3 => "蘋果", _ => "x$e" };
			final Random random = Random(2);
			for (int i = 0; i < 50; i++) {
				final ChoiceQuestion<int> q = buildChoiceQuestion<int>(
					answer: 9,
					distractorPool: <int>[0, 1, 2, 3, 4],
					count: 4,
					random: random,
					nameOf: nameOf,
				);
				final List<String> names = q.options.map(nameOf).toList();
				expect(names.toSet().length, names.length);
				expect(q.options, isNot(contains(0)));
				expect(q.options, isNot(contains(1)));
				expect(q.options.length, 3);
			}
		});

		test("池子不夠時選項變少", () {
			final ChoiceQuestion<int> q = buildChoiceQuestion<int>(
				answer: 1,
				distractorPool: <int>[1, 2],
				count: 4,
				random: Random(3),
				nameOf: (int e) => "$e",
			);
			expect(q.options.toSet(), <int>{1, 2});
		});

		test("pickOptionCount 落在範圍內", () {
			final Random random = Random(4);
			final Set<int> seen = <int>{};
			for (int i = 0; i < 200; i++) {
				seen.add(pickOptionCount(2, 4, random));
			}
			expect(seen, <int>{2, 3, 4});
			expect(pickOptionCount(3, 3, random), 3);
		});
	});

	group("ChoiceLayout", () {
		void expectNoOverlap(List<Rect> rects) {
			for (int i = 0; i < rects.length; i++) {
				for (int j = i + 1; j < rects.length; j++) {
					final Rect o = rects[i].intersect(rects[j]);
					expect(o.width <= 0.001 || o.height <= 0.001, isTrue, reason: "$i 與 $j 重疊");
				}
			}
		}

		for (final Size size in <Size>[const Size(800, 400), const Size(400, 800), const Size(1280, 800)]) {
			for (int n = 2; n <= 4; n++) {
				for (final double aspect in <double>[1, 2.4]) {
					test("$size、$n 個選項、寬高比 $aspect：選項在範圍內、不重疊、不碰題目區", () {
						final ChoiceLayout l = ChoiceLayout.compute(
							size: size,
							safe: EdgeInsets.zero,
							optionCount: n,
							optionAspect: aspect,
						);
						expect(l.options.length, n);
						final Rect screen = Offset.zero & size;
						for (final Rect r in l.options) {
							expect(r.width, greaterThan(40));
							expect((r.width / r.height - aspect).abs(), lessThan(0.01));
							expect(screen.contains(r.topLeft) && screen.contains(r.bottomRight - const Offset(0.01, 0.01)), isTrue);
							final Rect o = r.intersect(l.question);
							expect(o.width <= 0 || o.height <= 0, isTrue);
						}
						expectNoOverlap(l.options);
						// 直向題目在上、橫向題目在左
						if (size.height > size.width) {
							expect(l.question.bottom <= l.options.first.top, isTrue);
						} else {
							expect(l.question.right <= l.options.first.left, isTrue);
						}
					});
				}
			}
		}

		test("右上角的關閉按鈕範圍不放選項", () {
			for (final Size size in <Size>[const Size(800, 400), const Size(400, 800)]) {
				final ChoiceLayout l = ChoiceLayout.compute(
					size: size,
					safe: EdgeInsets.zero,
					optionCount: 4,
					optionAspect: 1,
				);
				final Rect close = Rect.fromLTWH(size.width - 68, 12, 56, 56);
				for (final Rect r in <Rect>[...l.options, l.question]) {
					final Rect o = r.intersect(close);
					expect(o.width <= 0 || o.height <= 0, isTrue, reason: "$size $r");
				}
			}
		});
	});
}
