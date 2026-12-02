import "package:flutter_test/flutter_test.dart";
import "package:kid_puzzle/core/analytics/error_reporter.dart";

void main() {
	group("ErrorReporter.describeSite", () {
		test("優先取本專案的第一個 frame", () {
			const String stack = """
#0      List.[] (dart:core-patch/growable_array.dart:264:36)
#1      _Foo.bar.<anonymous closure> (package:flutter/src/widgets/framework.dart:100:5)
#2      CountingRound.tap (package:kid_puzzle/features/counting/domain/counting_round.dart:42:7)
#3      main (package:kid_puzzle/main.dart:10:3)
<asynchronous suspension>
""";
			expect(ErrorReporter.describeSite(stack), "CountingRound.tap:42");
		});

		test("沒有本專案 frame 時用第一個", () {
			const String stack = """
#0      List.[] (dart:core-patch/growable_array.dart:264:36)
#1      Foo.bar (package:flutter/src/widgets/framework.dart:100)
""";
			expect(ErrorReporter.describeSite(stack), "List.[]:264");
		});

		test("認不出格式時回傳 null", () {
			expect(ErrorReporter.describeSite("garbage"), isNull);
			expect(ErrorReporter.describeSite(""), isNull);
		});
	});
}
