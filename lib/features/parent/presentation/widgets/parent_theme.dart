import "package:flutter/material.dart";

import "../../../../core/constants/app_colors.dart";

/// 家長區的主題：跟首頁同一套溫暖米白 + 深棕 + 蜂蜜橘，取代 Material 預設的藍色工具風。
///
/// 由 AppRouter 包在每個家長區頁面外層；對話框、選單會沿用呼叫處的主題。
class ParentTheme extends StatelessWidget {
	const ParentTheme({super.key, required this.child});

	final Widget child;

	@override
	Widget build(BuildContext context) {
		return Theme(data: buildParentTheme(Theme.of(context)), child: child);
	}
}

ThemeData buildParentTheme(ThemeData base) {
	final ColorScheme scheme = ColorScheme.fromSeed(seedColor: AppColors.honey).copyWith(
		primary: AppColors.honeyDeep,
		onPrimary: Colors.white,
		secondary: AppColors.honey,
		surface: AppColors.cream,
		onSurface: AppColors.ink,
		onSurfaceVariant: AppColors.ink.withValues(alpha: 0.7),
		surfaceContainerHighest: const Color(0xFFEDE3D3),
		surfaceContainerHigh: AppColors.paper,
		outline: AppColors.ink.withValues(alpha: 0.35),
		outlineVariant: AppColors.ink.withValues(alpha: 0.12),
	);
	final RoundedRectangleBorder pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(24));
	return base.copyWith(
		colorScheme: scheme,
		scaffoldBackgroundColor: AppColors.cream,
		appBarTheme: const AppBarTheme(
			backgroundColor: AppColors.cream,
			foregroundColor: AppColors.ink,
			surfaceTintColor: Colors.transparent,
			elevation: 0,
			scrolledUnderElevation: 0,
			titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.ink),
		),
		cardTheme: CardThemeData(
			color: AppColors.paper,
			surfaceTintColor: Colors.transparent,
			elevation: 0,
			margin: EdgeInsets.zero,
			shape: RoundedRectangleBorder(
				borderRadius: BorderRadius.circular(20),
				side: BorderSide(color: AppColors.ink.withValues(alpha: 0.08)),
			),
		),
		listTileTheme: ListTileThemeData(
			iconColor: AppColors.ink.withValues(alpha: 0.75),
			textColor: AppColors.ink,
			titleTextStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.ink),
			subtitleTextStyle: TextStyle(fontSize: 13.5, height: 1.35, color: AppColors.ink.withValues(alpha: 0.65)),
			contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
		),
		dividerTheme: DividerThemeData(color: AppColors.ink.withValues(alpha: 0.08), space: 1, thickness: 1),
		switchTheme: SwitchThemeData(
			thumbColor: const WidgetStatePropertyAll<Color>(Colors.white),
			trackColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) =>
					s.contains(WidgetState.selected) ? AppColors.honey : const Color(0xFFDCD0BE)),
			trackOutlineColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
		),
		checkboxTheme: CheckboxThemeData(
			fillColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) =>
					s.contains(WidgetState.selected) ? AppColors.honey : Colors.transparent),
			checkColor: const WidgetStatePropertyAll<Color>(Colors.white),
			side: BorderSide(color: AppColors.ink.withValues(alpha: 0.45), width: 2),
			shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
		),
		filledButtonTheme: FilledButtonThemeData(
			style: FilledButton.styleFrom(
				backgroundColor: AppColors.honeyDeep,
				foregroundColor: Colors.white,
				shape: pill,
				textStyle: const TextStyle(fontWeight: FontWeight.bold),
			),
		),
		elevatedButtonTheme: ElevatedButtonThemeData(
			style: ElevatedButton.styleFrom(
				backgroundColor: AppColors.honeyDeep,
				foregroundColor: Colors.white,
				elevation: 0,
				shape: pill,
				textStyle: const TextStyle(fontWeight: FontWeight.bold),
			),
		),
		textButtonTheme: TextButtonThemeData(
			style: TextButton.styleFrom(foregroundColor: AppColors.honeyDeep, shape: pill),
		),
		floatingActionButtonTheme: FloatingActionButtonThemeData(
			backgroundColor: AppColors.honey,
			foregroundColor: Colors.white,
			elevation: 2,
			shape: pill,
		),
		dialogTheme: DialogThemeData(
			backgroundColor: AppColors.paper,
			surfaceTintColor: Colors.transparent,
			shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
			titleTextStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.ink),
			contentTextStyle: TextStyle(fontSize: 15, height: 1.45, color: AppColors.ink.withValues(alpha: 0.85)),
		),
		popupMenuTheme: PopupMenuThemeData(
			color: AppColors.paper,
			surfaceTintColor: Colors.transparent,
			shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
		),
		progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.honey),
		inputDecorationTheme: InputDecorationTheme(
			focusedBorder: OutlineInputBorder(
				borderRadius: BorderRadius.circular(12),
				borderSide: const BorderSide(color: AppColors.honeyDeep, width: 2),
			),
			border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
		),
	);
}

/// 家長區的區塊：小標題 + 圓角卡片，卡片內各列以細線分隔。
class ParentSection extends StatelessWidget {
	const ParentSection({super.key, this.title, required this.children});

	final String? title;
	final List<Widget> children;

	@override
	Widget build(BuildContext context) {
		final List<Widget> rows = <Widget>[];
		for (int i = 0; i < children.length; i++) {
			if (i > 0) rows.add(const Divider(indent: 72, endIndent: 16));
			rows.add(children[i]);
		}
		return Padding(
			padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
			child: Column(
				crossAxisAlignment: CrossAxisAlignment.stretch,
				children: <Widget>[
					if (title != null)
						Padding(
							padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
							child: Text(
								title!,
								style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.honeyDeep),
							),
						),
					Card(
						clipBehavior: Clip.antiAlias,
						child: Column(children: rows),
					),
				],
			),
		);
	}
}

/// 列表前方的圖示：淡色圓角方塊襯底，配色取自首頁插圖（天空、草地、蜂蜜、玫瑰、薰衣草）。
class ParentIcon extends StatelessWidget {
	const ParentIcon(this.icon, {super.key, this.tint = ParentTint.honey});

	final IconData icon;
	final ParentTint tint;

	@override
	Widget build(BuildContext context) {
		return Container(
			width: 40,
			height: 40,
			decoration: BoxDecoration(color: tint.background, borderRadius: BorderRadius.circular(12)),
			child: Icon(icon, size: 22, color: tint.foreground),
		);
	}
}

enum ParentTint {
	sky(Color(0xFFDCEEFA), Color(0xFF3F86B8)),
	grass(Color(0xFFE3F1D4), Color(0xFF5E8F35)),
	honey(Color(0xFFFCEBD4), Color(0xFFC07025)),
	rose(Color(0xFFF9E1DC), Color(0xFFB95E50)),
	lavender(Color(0xFFEAE4F5), Color(0xFF7A65A8));

	const ParentTint(this.background, this.foreground);

	final Color background;
	final Color foreground;
}
