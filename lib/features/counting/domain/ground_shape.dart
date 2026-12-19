import "dart:math";

import "package:vector_math/vector_math.dart";

/// 圓角長方形地面（地面座標 (x, z) 用 [Vector2] 的 (x, y) 表示，中心在原點）。
///
/// 長邊沿 x 軸；橫向畫面時長邊左右擺，直向時攝影機繞過去 90°，長邊變成畫面上下方向。
class GroundShape {
	const GroundShape({required this.halfLength, required this.halfWidth, required this.cornerRadius})
			: assert(cornerRadius <= halfWidth && halfWidth <= halfLength);

	/// 長邊（x）的一半。
	final double halfLength;

	/// 短邊（z）的一半。
	final double halfWidth;

	/// 圓角半徑。
	final double cornerRadius;

	/// 面積。
	double get area => 4 * halfLength * halfWidth - (4 - pi) * cornerRadius * cornerRadius;

	/// 外接圓半徑（中心到最遠點）。
	double get outerRadius {
		final double c = cornerRadius;
		return Vector2(halfLength - c, halfWidth - c).length + c;
	}

	/// 等比例縮放。
	GroundShape scaled(double s) =>
			GroundShape(halfLength: halfLength * s, halfWidth: halfWidth * s, cornerRadius: cornerRadius * s);

	/// 往內縮 [m]（圓角半徑跟著縮，最小 0）。[m] 為負時往外擴。
	GroundShape inset(double m) => GroundShape(
		halfLength: halfLength - m,
		halfWidth: halfWidth - m,
		cornerRadius: max(0, cornerRadius - m),
	);

	/// 點到邊緣的有號距離：內部為負。
	double signedDistance(Vector2 p) {
		final double c = cornerRadius;
		final double qx = p.x.abs() - (halfLength - c);
		final double qy = p.y.abs() - (halfWidth - c);
		final double outside = Vector2(max(qx, 0), max(qy, 0)).length;
		return outside + min(max(qx, qy), 0) - c;
	}

	bool contains(Vector2 p) => signedDistance(p) <= 0;

	/// 邊緣的多邊形頂點（逆時針、從右上角的圓角開始）：每個圓角 [perCorner] + 1 個點，
	/// 直邊不另外取點。地面是凸的，取景只要這些頂點都在畫面內就整塊都在。
	List<Vector2> outline([int perCorner = 12]) =>
			<Vector2>[for (final ({Vector2 point, Vector2 normal}) v in outlineWithNormals(perCorner)) v.point];

	/// 同 [outline]，附上各頂點朝外的法向量（畫地面側邊用）。
	List<({Vector2 point, Vector2 normal})> outlineWithNormals([int perCorner = 12]) {
		final double c = cornerRadius;
		final double sx = halfLength - c, sy = halfWidth - c;
		final List<Vector2> centers = <Vector2>[Vector2(sx, sy), Vector2(-sx, sy), Vector2(-sx, -sy), Vector2(sx, -sy)];
		return <({Vector2 point, Vector2 normal})>[
			for (int k = 0; k < 4; k++)
				for (int i = 0; i <= perCorner; i++)
					(
						point: centers[k] + _dir(k, i, perCorner) * c,
						normal: _dir(k, i, perCorner),
					),
		];
	}

	static Vector2 _dir(int corner, int i, int perCorner) {
		final double a = pi / 2 * (corner + i / perCorner);
		return Vector2(cos(a), sin(a));
	}

	/// 均勻分布的隨機點（拒絕取樣）。
	Vector2 randomPoint(Random random) {
		while (true) {
			final Vector2 p = Vector2(
				(random.nextDouble() * 2 - 1) * halfLength,
				(random.nextDouble() * 2 - 1) * halfWidth,
			);
			if (contains(p)) return p;
		}
	}
}
