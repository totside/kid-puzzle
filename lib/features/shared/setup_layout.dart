// 遊戲設定頁共用的外框與零件（四個遊戲模式的設定頁共用）。
//
// 風格跟首頁、家長區一致：米白底、紙色圓角卡片、深棕文字、蜂蜜橘強調。
// 版面依方向切換：
// - 橫向：範圍卡片並排（只有一張就滿寬），下方「選項卡片 + 開始按鈕」一排
// - 直向：全部由上往下排，開始按鈕置中放最下面

import "package:flutter/material.dart";

import "../../core/constants/app_colors.dart";
import "../../shared/widgets/click_sound.dart";
import "../parent/presentation/widgets/parent_theme.dart";

class SetupScaffold extends StatelessWidget {
	const SetupScaffold({
		super.key,
		required this.title,
		required this.iconAsset,
		required this.ranges,
		required this.options,
		required this.startButton,
		this.notice,
	});

	/// 遊戲名稱（與首頁卡片相同）。
	final String title;

	/// 模式圖示（與首頁卡片相同）。
	final String iconAsset;

	/// 範圍設定，通常是 [SetupRangeCard]（可以已經包好教學 Showcase）。
	final List<Widget> ranges;

	/// 選項卡片（[SetupOptionsCard] 等）；可以是空的。
	final List<Widget> options;

	/// 通常是 [SetupStartButton]。
	final Widget startButton;

	/// 標題下方的提示（例如「這個遊戲需要開啟語音」）；null 不顯示。
	final Widget? notice;

	@override
	Widget build(BuildContext context) {
		final Size screen = MediaQuery.sizeOf(context);
		final bool portrait = screen.height > screen.width;
		final bool compact = screen.shortestSide < 600;
		const double gap = 16;

		final Widget rangeArea;
		if (portrait || ranges.length == 1) {
			rangeArea = Column(
				crossAxisAlignment: CrossAxisAlignment.stretch,
				children: <Widget>[
					for (int i = 0; i < ranges.length; i++) ...<Widget>[
						if (i > 0) const SizedBox(height: gap),
						ranges[i],
					],
				],
			);
		} else {
			// 不用 IntrinsicHeight：教學 Showcase 內部可能有 LayoutBuilder，不支援 intrinsic 量測。
			// 各範圍卡片內容結構相同，高度自然一致。
			rangeArea = Row(
				crossAxisAlignment: CrossAxisAlignment.start,
				children: <Widget>[
					for (int i = 0; i < ranges.length; i++) ...<Widget>[
						if (i > 0) const SizedBox(width: gap),
						Expanded(child: ranges[i]),
					],
				],
			);
		}

		final List<Widget> body = <Widget>[
			_SetupHeader(title: title, iconAsset: iconAsset, iconSize: compact && !portrait ? 52 : 72),
			SizedBox(height: compact && !portrait ? 12 : 20),
			if (notice != null) ...<Widget>[notice!, const SizedBox(height: gap)],
			rangeArea,
			const SizedBox(height: gap),
			if (portrait) ...<Widget>[
				if (options.isNotEmpty) ...<Widget>[
					Wrap(
						alignment: WrapAlignment.center,
						spacing: gap,
						runSpacing: gap,
						children: options,
					),
					const SizedBox(height: 24),
				],
				// 維持按鈕本身的大小（不撐滿寬度，撐滿會有壓迫感）
				Center(child: startButton),
			] else
				Wrap(
					alignment: WrapAlignment.center,
					crossAxisAlignment: WrapCrossAlignment.center,
					spacing: gap,
					runSpacing: gap,
					children: <Widget>[...options, startButton],
				),
		];

		return Theme(
			data: buildParentTheme(Theme.of(context)),
			child: Scaffold(
				backgroundColor: AppColors.cream,
				body: SafeArea(
					child: Stack(
						children: <Widget>[
							Center(
								child: SingleChildScrollView(
									padding: EdgeInsets.fromLTRB(24, compact ? 12 : 24, 24, 24),
									child: ConstrainedBox(
										constraints: BoxConstraints(maxWidth: portrait ? 520 : 760),
										child: Column(
											mainAxisSize: MainAxisSize.min,
											crossAxisAlignment: CrossAxisAlignment.stretch,
											children: body,
										),
									),
								),
							),
							const Positioned(top: 12, right: 12, child: _SetupCloseButton()),
						],
					),
				),
			),
		);
	}
}

/// 模式圖示 + 遊戲名稱。
class _SetupHeader extends StatelessWidget {
	const _SetupHeader({required this.title, required this.iconAsset, required this.iconSize});

	final String title;
	final String iconAsset;
	final double iconSize;

	@override
	Widget build(BuildContext context) {
		return Row(
			mainAxisAlignment: MainAxisAlignment.center,
			children: <Widget>[
				Image.asset(iconAsset, width: iconSize, height: iconSize, fit: BoxFit.contain),
				const SizedBox(width: 12),
				Text(
					title,
					style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppColors.ink),
				),
			],
		);
	}
}

class _SetupCloseButton extends StatelessWidget {
	const _SetupCloseButton();

	@override
	Widget build(BuildContext context) {
		return Material(
			color: AppColors.paper,
			shape: CircleBorder(side: BorderSide(color: AppColors.ink.withValues(alpha: 0.1))),
			elevation: 1,
			shadowColor: AppColors.ink.withValues(alpha: 0.3),
			child: IconButton(
				onPressed: ClickSound.wrap(context, () => Navigator.of(context).maybePop()),
				icon: const Icon(Icons.close_rounded),
				iconSize: 28,
				color: AppColors.ink,
			),
		);
	}
}

/// 紙色圓角卡片（設定頁的各區塊）。
class SetupCard extends StatelessWidget {
	const SetupCard({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

	final Widget child;
	final EdgeInsetsGeometry padding;

	@override
	Widget build(BuildContext context) {
		return Card(child: Padding(padding: padding, child: child));
	}
}

/// 標題 + 目前範圍 + 範圍滑桿。
class SetupRangeCard extends StatelessWidget {
	const SetupRangeCard({
		super.key,
		required this.title,
		required this.min,
		required this.max,
		required this.divisions,
		required this.values,
		required this.onChanged,
	});

	final String title;
	final double min;
	final double max;
	final int divisions;
	final RangeValues values;
	final ValueChanged<RangeValues> onChanged;

	@override
	Widget build(BuildContext context) {
		final int lo = values.start.round();
		final int hi = values.end.round();
		return SetupCard(
			padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
			child: Column(
				mainAxisSize: MainAxisSize.min,
				crossAxisAlignment: CrossAxisAlignment.stretch,
				children: <Widget>[
					Row(
						children: <Widget>[
							Expanded(
								child: Text(
									title,
									style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: AppColors.ink),
								),
							),
							Container(
								padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
								decoration: BoxDecoration(
									color: AppColors.honey.withValues(alpha: 0.16),
									borderRadius: BorderRadius.circular(20),
								),
								child: Text(
									lo == hi ? "$lo" : "$lo ～ $hi",
									style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.honeyDeep),
								),
							),
						],
					),
					SliderTheme(
						data: SliderThemeData(
							trackHeight: 8,
							activeTrackColor: AppColors.honey,
							inactiveTrackColor: const Color(0xFFEDE3D3),
							thumbColor: AppColors.honeyDeep,
							overlayColor: AppColors.honey.withValues(alpha: 0.2),
							activeTickMarkColor: Colors.white.withValues(alpha: 0.6),
							inactiveTickMarkColor: AppColors.ink.withValues(alpha: 0.15),
							valueIndicatorColor: AppColors.honeyDeep,
							valueIndicatorTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
							rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 12),
						),
						child: RangeSlider(
							min: min,
							max: max,
							divisions: divisions,
							values: values,
							labels: RangeLabels("$lo", "$hi"),
							onChanged: onChanged,
						),
					),
				],
			),
		);
	}
}

/// 勾選選項卡片：內容通常是幾個 OptionCheckRow。
class SetupOptionsCard extends StatelessWidget {
	const SetupOptionsCard({super.key, required this.children});

	final List<Widget> children;

	@override
	Widget build(BuildContext context) {
		return SetupCard(
			padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
			child: Column(
				mainAxisSize: MainAxisSize.min,
				crossAxisAlignment: CrossAxisAlignment.start,
				children: children,
			),
		);
	}
}

/// 設定頁的提示卡片：淡蜂蜜色底 + 圖示 + 文字。
class SetupNotice extends StatelessWidget {
	const SetupNotice({super.key, required this.icon, required this.text});

	final IconData icon;
	final String text;

	@override
	Widget build(BuildContext context) {
		return Container(
			padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
			decoration: BoxDecoration(
				color: AppColors.honey.withValues(alpha: 0.18),
				borderRadius: BorderRadius.circular(16),
				border: Border.all(color: AppColors.honey.withValues(alpha: 0.6)),
			),
			child: Row(
				children: <Widget>[
					Icon(icon, color: AppColors.honeyDeep, size: 28),
					const SizedBox(width: 12),
					Expanded(
						child: Text(text, style: const TextStyle(fontSize: 16, color: AppColors.ink, height: 1.4)),
					),
				],
			),
		);
	}
}

/// 大「開始」按鈕；直向時由 [SetupScaffold] 置中放在最下面。
class SetupStartButton extends StatelessWidget {
	const SetupStartButton({super.key, required this.label, required this.onPressed});

	final String label;
	final VoidCallback? onPressed;

	@override
	Widget build(BuildContext context) {
		return ElevatedButton.icon(
			onPressed: onPressed,
			style: ElevatedButton.styleFrom(
				backgroundColor: AppColors.honeyDeep,
				foregroundColor: Colors.white,
				padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
				elevation: 3,
				shadowColor: AppColors.honeyDeep.withValues(alpha: 0.5),
				shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
			),
			icon: const Icon(Icons.play_arrow_rounded, size: 32),
			label: Text(label, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
		);
	}
}
