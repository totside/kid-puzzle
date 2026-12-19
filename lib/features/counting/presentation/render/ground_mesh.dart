import "dart:typed_data";

import "package:flutter_scene/scene.dart";
import "package:vector_math/vector_math.dart";

import "../../domain/ground_shape.dart";

/// 圓角長方形的地面平台：頂面 + 側邊（不畫底面，攝影機看不到）。中心在原點，頂面 y = [height] / 2。
/// 頂點順序與 flutter_scene 的 CylinderGeometry 相同（頂面朝上、側邊朝外為正面）。
MeshGeometry groundSlabGeometry(GroundShape shape, {double height = 0.05}) {
	final List<({Vector2 point, Vector2 normal})> rim = shape.outlineWithNormals(16);
	final int n = rim.length;
	final double top = height / 2, bottom = -height / 2;
	final List<double> positions = <double>[];
	final List<double> normals = <double>[];
	final List<int> indices = <int>[];
	void vert(double x, double y, double z, double nx, double ny, double nz) {
		positions.addAll(<double>[x, y, z]);
		normals.addAll(<double>[nx, ny, nz]);
	}

	// 側邊：上一圈、下一圈，首尾相接
	for (final double y in <double>[top, bottom]) {
		for (final ({Vector2 point, Vector2 normal}) v in rim) {
			vert(v.point.x, y, v.point.y, v.normal.x, 0, v.normal.y);
		}
	}
	for (int s = 0; s < n; s++) {
		final int a = s, b = (s + 1) % n, c = s + n, d = (s + 1) % n + n;
		indices.addAll(<int>[a, b, c, b, d, c]);
	}
	// 頂面：中心 + 一圈的扇形
	final int center = positions.length ~/ 3;
	vert(0, top, 0, 0, 1, 0);
	for (final ({Vector2 point, Vector2 normal}) v in rim) {
		vert(v.point.x, top, v.point.y, 0, 1, 0);
	}
	for (int s = 0; s < n; s++) {
		indices.addAll(<int>[center, center + 1 + (s + 1) % n, center + 1 + s]);
	}
	return MeshGeometry.fromArrays(
		positions: Float32List.fromList(positions),
		normals: Float32List.fromList(normals),
		indices: indices,
	);
}

/// 平面的圓角長方形（y = 0、朝上），給接影平面用。
MeshGeometry groundPlaneGeometry(GroundShape shape) {
	final List<Vector2> rim = shape.outline(16);
	final List<double> positions = <double>[0, 0, 0];
	final List<double> normals = <double>[0, 1, 0];
	final List<int> indices = <int>[];
	for (final Vector2 p in rim) {
		positions.addAll(<double>[p.x, 0, p.y]);
		normals.addAll(<double>[0, 1, 0]);
	}
	for (int s = 0; s < rim.length; s++) {
		indices.addAll(<int>[0, 1 + (s + 1) % rim.length, 1 + s]);
	}
	return MeshGeometry.fromArrays(
		positions: Float32List.fromList(positions),
		normals: Float32List.fromList(normals),
		indices: indices,
	);
}
