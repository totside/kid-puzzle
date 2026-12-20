import "dart:async";

import "package:flutter/material.dart";
import "package:provider/provider.dart";
import "package:showcaseview/showcaseview.dart";

import "../../../core/analytics/analytics_service.dart";
import "../../../core/constants/asset_paths.dart";
import "../../../core/constants/ui_strings.dart";
import "../../../core/routing/app_router.dart";
import "../../../core/storage/settings_repository.dart";
import "../../../shared/widgets/click_sound.dart";
import "../../../shared/widgets/font_ready_signal.dart";
import "../../../shared/widgets/tutorial_bubble.dart";
import "../../../shared/widgets/tutorial_showcase.dart";
import "../../shared/screen_lock_option.dart";
import "../../shared/setup_layout.dart";
import "../domain/choice_question.dart";

/// 選擇題遊戲（聽音找物 / 看圖選名）的設定頁：選項數範圍（2~4）、誘答選項是否同類別。
class ChoiceGameSetupPage extends StatefulWidget {
	const ChoiceGameSetupPage({super.key, required this.kind});

	final ChoiceGameKind kind;

	@override
	State<ChoiceGameSetupPage> createState() => _ChoiceGameSetupPageState();
}

class _ChoiceGameSetupPageState extends State<ChoiceGameSetupPage> {
	static const int _absoluteMin = 2;
	static const int _absoluteMax = 4;

	double _min = 2;
	double _max = 3;
	bool _sameCategory = false;
	bool _screenLock = false;
	bool _loadedFromRepo = false;

	final GlobalKey _tutorialRangeKey = GlobalKey();
	final GlobalKey _tutorialSameCategoryKey = GlobalKey();
	final GlobalKey _tutorialScreenLockKey = GlobalKey();
	late final ShowcaseView _showcase;

	/// 設定頁教學「當前版本」。更新教學內容時 bump 此值，舊使用者會重看一次。
	static const int _setupTutorialVersion = 1;

	/// 教學紀錄與 Analytics 用的畫面名稱：listenSetup / readSetup。
	String get _tutorialScreen => "${widget.kind.name}Setup";

	@override
	void initState() {
		super.initState();
		_showcase = ShowcaseView.register(
			scope: _tutorialScreen,
			disableMovingAnimation: true,
			onFinish: () => unawaited(AnalyticsService.instance.logTutorialComplete(_tutorialScreen)),
		);
		WidgetsBinding.instance.addPostFrameCallback((_) => _maybeStartTutorial());
	}

	@override
	void dispose() {
		_showcase.unregister();
		super.dispose();
	}

	Future<void> _maybeStartTutorial() async {
		if (!mounted) return;
		final SettingsRepository repo = context.read<SettingsRepository>();
		if (repo.tutorialVersionSeen(_tutorialScreen) >= _setupTutorialVersion) return;
		await waitForFontsReady();
		if (!mounted) return;
		_showcase.startShowCase(<GlobalKey>[
			_tutorialRangeKey,
			_tutorialSameCategoryKey,
			if (showScreenLockOption) _tutorialScreenLockKey,
		]);
		unawaited(AnalyticsService.instance.logTutorialBegin(_tutorialScreen));
		unawaited(repo.setTutorialVersionSeen(_tutorialScreen, _setupTutorialVersion));
	}

	/// 把 [child] 包進教學 Showcase，點氣泡推進下一步。
	Widget _tutorialWrap({required GlobalKey key, required String text, required Widget child}) {
		return TutorialShowcase(
			builder: (_) => Showcase.withWidget(
				key: key,
				container: TutorialBubble(text: text, onTap: _showcase.next),
				targetBorderRadius: const BorderRadius.all(Radius.circular(20)),
				child: child,
			),
		);
	}

	@override
	void didChangeDependencies() {
		super.didChangeDependencies();
		if (_loadedFromRepo) return;
		_loadedFromRepo = true;
		final SettingsRepository repo = context.read<SettingsRepository>();
		int lo = 2;
		int hi = 3;
		try {
			lo = repo.choiceMinOptions(widget.kind);
			hi = repo.choiceMaxOptions(widget.kind);
			_sameCategory = repo.choiceSameCategory(widget.kind);
			_screenLock = repo.screenLockEnabled;
		} catch (_) {}
		lo = lo.clamp(_absoluteMin, _absoluteMax);
		hi = hi.clamp(_absoluteMin, _absoluteMax);
		if (lo > hi) lo = hi;
		_min = lo.toDouble();
		_max = hi.toDouble();
	}

	@override
	Widget build(BuildContext context) {
		final bool listen = widget.kind == ChoiceGameKind.listen;
		final SettingsRepository repo = context.read<SettingsRepository>();
		// 語音關閉時：聽音找物沒辦法出題，鎖住「開始」；看圖選名還能玩，只提醒
		final bool voiceOff = !repo.voiceEnabled;
		return SetupScaffold(
			title: listen ? HomeStrings.startListen : HomeStrings.startRead,
			iconAsset: listen ? AssetPaths.modeListenIcon : AssetPaths.modeReadIcon,
			notice: voiceOff
					? SetupNotice(
						icon: Icons.voice_over_off_rounded,
						text: listen ? ChoiceStrings.listenVoiceOff : ChoiceStrings.readVoiceOff,
					)
					: null,
			ranges: <Widget>[
				_tutorialWrap(
					key: _tutorialRangeKey,
					text: ChoiceStrings.rangeTutorial,
					child: SetupRangeCard(
						title: ChoiceStrings.rangeTitle,
						min: _absoluteMin.toDouble(),
						max: _absoluteMax.toDouble(),
						divisions: _absoluteMax - _absoluteMin,
						values: RangeValues(_min, _max),
						onChanged: (RangeValues v) {
							setState(() {
								_min = v.start;
								_max = v.end;
							});
							repo.setChoiceOptionRange(widget.kind, min: _min.round(), max: _max.round());
						},
					),
				),
			],
			options: <Widget>[
				SetupOptionsCard(
					children: <Widget>[
						_tutorialWrap(
							key: _tutorialSameCategoryKey,
							text: ChoiceStrings.sameCategoryTutorial,
							child: OptionCheckRow(
								label: ChoiceStrings.sameCategoryLabel,
								value: _sameCategory,
								onChanged: (bool v) {
									setState(() => _sameCategory = v);
									repo.setChoiceSameCategory(widget.kind, v);
								},
							),
						),
						if (showScreenLockOption)
							_tutorialWrap(
								key: _tutorialScreenLockKey,
								text: ChoiceStrings.screenLockTutorial,
								child: OptionCheckRow(
									label: ChoiceStrings.screenLockLabel,
									value: _screenLock,
									onChanged: (bool v) {
										setState(() => _screenLock = v);
										repo.setScreenLockEnabled(v);
									},
								),
							),
					],
				),
			],
			startButton: SetupStartButton(
				label: ChoiceStrings.startButton,
				onPressed: voiceOff && listen ? null : ClickSound.wrap(context, () {
					Navigator.of(context).pushReplacementNamed(
						listen ? AppRoutes.listenGame : AppRoutes.readGame,
						arguments: ChoiceGameArguments(
							minOptions: _min.round(),
							maxOptions: _max.round(),
							sameCategory: _sameCategory,
							screenLockEnabled: _screenLock,
						),
					);
				}),
			),
		);
	}
}

/// 進入選擇題遊戲時帶的參數。
class ChoiceGameArguments {
	const ChoiceGameArguments({
		required this.minOptions,
		required this.maxOptions,
		required this.sameCategory,
		required this.screenLockEnabled,
	});

	/// 每題選項數範圍（含答案）。
	final int minOptions;
	final int maxOptions;

	/// 誘答選項是否跟答案同類別。
	final bool sameCategory;

	/// 進入時是否啟動 app pinning（只在 Android 有效）。
	final bool screenLockEnabled;
}
