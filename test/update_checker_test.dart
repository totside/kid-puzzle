import "package:flutter_test/flutter_test.dart";
import "package:kid_puzzle/core/update/update_checker.dart";

void main() {
	group("UpdateChecker.normalizeVersion", () {
		test("去掉開頭 v 與 build / prerelease 後綴", () {
			expect(UpdateChecker.normalizeVersion("v0.4.1"), "0.4.1");
			expect(UpdateChecker.normalizeVersion("0.4.1+14"), "0.4.1");
			expect(UpdateChecker.normalizeVersion("v1.2.3-beta.1"), "1.2.3");
			expect(UpdateChecker.normalizeVersion(" v01.02.3 "), "1.2.3");
		});

		test("格式不對回 null", () {
			expect(UpdateChecker.normalizeVersion(""), isNull);
			expect(UpdateChecker.normalizeVersion("v"), isNull);
			expect(UpdateChecker.normalizeVersion("latest"), isNull);
			expect(UpdateChecker.normalizeVersion("1..2"), isNull);
			expect(UpdateChecker.normalizeVersion("1.x.3"), isNull);
		});
	});

	group("UpdateChecker.compareVersions", () {
		test("逐段數字比較（不是字串比較）", () {
			expect(UpdateChecker.compareVersions("0.10.0", "0.9.9"), greaterThan(0));
			expect(UpdateChecker.compareVersions("0.4.1", "0.4.2"), lessThan(0));
			expect(UpdateChecker.compareVersions("1.0.0", "1.0.0"), 0);
		});

		test("缺的段視為 0", () {
			expect(UpdateChecker.compareVersions("1.0", "1.0.0"), 0);
			expect(UpdateChecker.compareVersions("1.0.1", "1.0"), greaterThan(0));
		});
	});
}
