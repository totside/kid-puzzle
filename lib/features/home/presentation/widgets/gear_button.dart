import "package:flutter/material.dart";

import "../../../../core/constants/app_dimens.dart";
import "../../../../shared/widgets/click_sound.dart";
import "../../../../shared/widgets/long_press_progress_button.dart";

/// 齒輪按鈕：需長按滿 [AppDimens.gearLongPressSeconds] 秒才觸發。
/// 視覺與互動邏輯共用 [LongPressProgressButton]。
///
/// [bigKidMode] = true 時改為「tap 立即觸發」（不需長按），給「大朋友模式」用。
/// [showBadge] = true 時在齒輪右上角加小紅點（Android 有新版時，提示家長進設定頁）。
class GearButton extends StatelessWidget {
	const GearButton({
		super.key,
		required this.onLongPressComplete,
		this.bigKidMode = false,
		this.showBadge = false,
	});

	final VoidCallback onLongPressComplete;
	final bool bigKidMode;
	final bool showBadge;

	@override
	Widget build(BuildContext context) {
		const Widget icon = Icon(
			Icons.settings,
			color: Colors.white,
			size: 32,
		);
		return LongPressProgressButton(
			seconds: bigKidMode ? 0 : AppDimens.gearLongPressSeconds,
			onComplete: ClickSound.wrap(context, onLongPressComplete)!,
			child: showBadge
					? Stack(
							clipBehavior: Clip.none,
							children: <Widget>[
								icon,
								Positioned(
									top: -2,
									right: -2,
									child: Container(
										width: 12,
										height: 12,
										decoration: BoxDecoration(
											color: Colors.red,
											shape: BoxShape.circle,
											border: Border.all(color: Colors.white, width: 1.5),
										),
									),
								),
							],
						)
					: icon,
		);
	}
}
