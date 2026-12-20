import "dart:math";

import "package:flutter/material.dart";

/// 彩色紙片拉炮：從畫面左下、右下兩角往中間上方噴出紙片，受空氣阻力減速、重力落下，
/// 邊轉邊翻（寬度隨翻面縮放），最後淡出。蓋在畫面最上層、不接收點擊。
///
/// 每次要重放就換一個 key（例如遞增的計數）。
class ConfettiBurst extends StatefulWidget {
	const ConfettiBurst({super.key, this.duration = const Duration(milliseconds: 2200)});

	final Duration duration;

	@override
	State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
	late final AnimationController _controller = AnimationController(vsync: this, duration: widget.duration);
	late final List<_Piece> _pieces = _Piece.generate(Random());

	@override
	void initState() {
		super.initState();
		_controller.forward();
	}

	@override
	void dispose() {
		_controller.dispose();
		super.dispose();
	}

	@override
	Widget build(BuildContext context) {
		return IgnorePointer(
			child: RepaintBoundary(
				child: CustomPaint(
					size: Size.infinite,
					painter: _ConfettiPainter(
						pieces: _pieces,
						progress: _controller,
						seconds: widget.duration.inMilliseconds / 1000,
					),
				),
			),
		);
	}
}

/// 一片紙片的參數（速度以「畫面高度」、大小以「畫面短邊」為單位，畫的時候再乘上實際尺寸）。
class _Piece {
	_Piece({
		required this.fromLeft,
		required this.vx,
		required this.vy,
		required this.width,
		required this.height,
		required this.color,
		required this.angle,
		required this.spin,
		required this.flipSpeed,
		required this.flipPhase,
		required this.delay,
	});

	final bool fromLeft;
	final double vx;
	final double vy;
	final double width;
	final double height;
	final Color color;
	final double angle;
	final double spin;
	final double flipSpeed;
	final double flipPhase;

	/// 出發時間（秒）：同一邊的紙片稍微錯開，像一團噴出來
	final double delay;

	static const List<Color> _palette = <Color>[
		Color(0xFFFF5A5F), // 紅
		Color(0xFFFFC23C), // 黃
		Color(0xFF3FA9F5), // 藍
		Color(0xFF4CC38A), // 綠
		Color(0xFFFF7EB6), // 粉紅
		Color(0xFF9B6CF2), // 紫
		Color(0xFFFF9A3C), // 橘
	];

	/// 每邊幾片
	static const int perSide = 55;

	static List<_Piece> generate(Random random) {
		final List<_Piece> list = <_Piece>[];
		for (final bool left in <bool>[true, false]) {
			for (int i = 0; i < perSide; i++) {
				// 發射角：從水平往上 50°～80°，朝畫面中間
				final double deg = 50 + random.nextDouble() * 30;
				final double rad = deg * pi / 180;
				// 速度對應最高點約在畫面高度的 50%～100%
				final double speed = 2.8 + random.nextDouble() * 1.0;
				list.add(_Piece(
					fromLeft: left,
					vx: cos(rad) * speed * (left ? 1 : -1),
					vy: -sin(rad) * speed,
					width: 0.022 + random.nextDouble() * 0.018,
					height: 0.011 + random.nextDouble() * 0.008,
					color: _palette[random.nextInt(_palette.length)],
					angle: random.nextDouble() * pi * 2,
					spin: (random.nextDouble() - 0.5) * 14,
					flipSpeed: 6 + random.nextDouble() * 10,
					flipPhase: random.nextDouble() * pi * 2,
					delay: random.nextDouble() * 0.12,
				));
			}
		}
		return list;
	}
}

class _ConfettiPainter extends CustomPainter {
	_ConfettiPainter({required this.pieces, required this.progress, required this.seconds}) : super(repaint: progress);

	final List<_Piece> pieces;
	final Animation<double> progress;
	final double seconds;

	/// 空氣阻力（每秒衰減率）與重力（畫面高度／秒²）
	static const double _drag = 2.4;
	static const double _gravity = 1.6;

	@override
	void paint(Canvas canvas, Size size) {
		final double unit = size.height;
		final double pieceUnit = size.shortestSide;
		final double time = progress.value * seconds;
		// 最後 30% 淡出
		final double fade = (1 - (progress.value - 0.7) / 0.3).clamp(0.0, 1.0);
		if (fade <= 0) return;
		final Paint paint = Paint();
		for (final _Piece p in pieces) {
			final double t = time - p.delay;
			if (t <= 0) continue;
			// 有阻力的拋體（y 往下為正）：dv/dt = g - k·v，終端速度 g / k 往下
			final double decay = (1 - exp(-_drag * t)) / _drag;
			final double x = p.vx * decay;
			final double y = (p.vy - _gravity / _drag) * decay + _gravity * t / _drag;
			final Offset origin = Offset(p.fromLeft ? 0 : size.width, size.height);
			final Offset at = Offset(origin.dx + x * unit, origin.dy + y * unit);
			if (at.dy > size.height + 40) continue;
			canvas.save();
			canvas.translate(at.dx, at.dy);
			canvas.rotate(p.angle + p.spin * t);
			// 翻面：寬度隨 cos 變化，正反兩面深淺不同
			final double flip = cos(p.flipPhase + p.flipSpeed * t);
			final double w = p.width * pieceUnit * flip.abs().clamp(0.15, 1.0);
			final double h = p.height * pieceUnit;
			paint.color = (flip >= 0 ? p.color : Color.lerp(p.color, Colors.black, 0.18)!).withValues(alpha: fade);
			canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: w, height: h), paint);
			canvas.restore();
		}
	}

	@override
	bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => oldDelegate.pieces != pieces;
}
