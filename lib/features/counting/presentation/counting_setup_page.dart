import "dart:async";
import "dart:math";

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
import "../domain/counting_round.dart";
import "../domain/counting_species.dart";
import "counting_page.dart";
import "counting_voice_loader.dart";

/// 練習數數設定頁：要數的動物 / 其他動物的隻數範圍、已數過提示、作答方式、鎖定畫面。
class CountingSetupPage extends StatefulWidget {
	const CountingSetupPage({super.key});

	@override
	State<CountingSetupPage> createState() => _CountingSetupPageState();
}

class _CountingSetupPageState extends State<CountingSetupPage> {
	static const int _targetMin = 1;
	static const int _targetMax = 20;
	static const int _othersMin = 0;
	static const int _othersMax = 10;

	RangeValues _target = const RangeValues(1, 7);
	RangeValues _others = const RangeValues(0, 3);
	bool _glow = true;
	bool _chooseNumber = false;
	bool _screenLock = false;
	bool _loadedFromRepo = false;

	/// 第一關的題目動物：設定頁一打開就先抽好，趁家長調設定時預載它的開場白
	/// 與數字語音包，進遊戲時第一句就能馬上唸。
	final CountingSpecies _firstTarget = kCountingSpecies[Random().nextInt(kCountingSpecies.length)];

	final GlobalKey _tutorialTargetKey = GlobalKey();
	final GlobalKey _tutorialOthersKey = GlobalKey();
	final GlobalKey _tutorialGlowKey = GlobalKey();
	final GlobalKey _tutorialAnswerModeKey = GlobalKey();
	final GlobalKey _tutorialScreenLockKey = GlobalKey();
	late final ShowcaseView _showcase;

	/// 設定頁教學「當前版本」。更新教學內容時 bump 此值，舊使用者會重看一次。
	/// v2：作答方式從家長頁移到這裡。
	static const int _tutorialVersion = 2;
	static const String _tutorialScreen = "countingSetup";

	@override
	void initState() {
		super.initState();
		_showcase = ShowcaseView.register(
			scope: _tutorialScreen,
			disableMovingAnimation: true,
			onFinish: () => unawaited(AnalyticsService.instance.logTutorialComplete(_tutorialScreen)),
		);
		WidgetsBinding.instance.addPostFrameCallback((_) {
			if (!mounted) return;
			CountingVoiceLoader.of(context)
				..prefetch(<String>[howManyVoice(_firstTarget)], urgent: true)
				..loadNumbers();
			_maybeStartTutorial();
		});
	}

	@override
	void dispose() {
		_showcase.unregister();
		super.dispose();
	}

	Future<void> _maybeStartTutorial() async {
		if (!mounted) return;
		final SettingsRepository repo = context.read<SettingsRepository>();
		if (repo.tutorialVersionSeen(_tutorialScreen) >= _tutorialVersion) return;
		await waitForFontsReady();
		if (!mounted) return;
		_showcase.startShowCase(<GlobalKey>[
			_tutorialTargetKey,
			_tutorialOthersKey,
			_tutorialGlowKey,
			_tutorialAnswerModeKey,
			if (showScreenLockOption) _tutorialScreenLockKey,
		]);
		unawaited(AnalyticsService.instance.logTutorialBegin(_tutorialScreen));
		unawaited(repo.setTutorialVersionSeen(_tutorialScreen, _tutorialVersion));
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
		try {
			_target = _clampRange(repo.countingTargetMin, repo.countingTargetMax, _targetMin, _targetMax);
			_others = _clampRange(repo.countingOthersMin, repo.countingOthersMax, _othersMin, _othersMax);
			_glow = repo.countingGlow;
			_chooseNumber = repo.countingAnswerMode == CountingAnswerMode.chooseNumber;
			_screenLock = repo.screenLockEnabled;
		} catch (_) {}
	}

	static RangeValues _clampRange(int lo, int hi, int min, int max) {
		final int h = hi.clamp(min, max);
		final int l = lo.clamp(min, h);
		return RangeValues(l.toDouble(), h.toDouble());
	}

	void _persistRanges() {
		context.read<SettingsRepository>().setCountingRanges(
					targetMin: _target.start.round(),
					targetMax: _target.end.round(),
					othersMin: _others.start.round(),
					othersMax: _others.end.round(),
				);
	}

	void _start() {
		Navigator.of(context).pushReplacementNamed(
			AppRoutes.counting,
			arguments: CountingArguments(
				targetMin: _target.start.round(),
				targetMax: _target.end.round(),
				othersMin: _others.start.round(),
				othersMax: _others.end.round(),
				answerMode: _chooseNumber ? CountingAnswerMode.chooseNumber : CountingAnswerMode.autoComplete,
				glow: _glow,
				screenLockEnabled: _screenLock,
				firstTarget: _firstTarget,
			),
		);
	}

	@override
	Widget build(BuildContext context) {
		return SetupScaffold(
			title: HomeStrings.startCounting,
			iconAsset: AssetPaths.modeCountingIcon,
			ranges: <Widget>[
				_tutorialWrap(
					key: _tutorialTargetKey,
					text: CountingStrings.targetRangeTutorial,
					child: SetupRangeCard(
						title: CountingStrings.targetRangeTitle,
						min: _targetMin.toDouble(),
						max: _targetMax.toDouble(),
						divisions: _targetMax - _targetMin,
						values: _target,
						onChanged: (RangeValues v) {
							setState(() => _target = v);
							_persistRanges();
						},
					),
				),
				_tutorialWrap(
					key: _tutorialOthersKey,
					text: CountingStrings.othersRangeTutorial,
					child: SetupRangeCard(
						title: CountingStrings.othersRangeTitle,
						min: _othersMin.toDouble(),
						max: _othersMax.toDouble(),
						divisions: _othersMax - _othersMin,
						values: _others,
						onChanged: (RangeValues v) {
							setState(() => _others = v);
							_persistRanges();
						},
					),
				),
			],
			options: <Widget>[
				SetupOptionsCard(
					children: <Widget>[
						_tutorialWrap(
							key: _tutorialGlowKey,
							text: CountingStrings.glowTutorial,
							child: OptionCheckRow(
								label: CountingStrings.glowLabel,
								value: _glow,
								onChanged: (bool v) {
									setState(() => _glow = v);
									context.read<SettingsRepository>().setCountingGlow(v);
								},
							),
						),
						_tutorialWrap(
							key: _tutorialAnswerModeKey,
							text: CountingStrings.answerModeTutorial,
							child: OptionCheckRow(
								label: CountingStrings.answerModeChoose,
								value: _chooseNumber,
								onChanged: (bool v) {
									setState(() => _chooseNumber = v);
									context.read<SettingsRepository>().setCountingAnswerMode(
												v ? CountingAnswerMode.chooseNumber : CountingAnswerMode.autoComplete,
											);
								},
							),
						),
						if (showScreenLockOption)
							_tutorialWrap(
								key: _tutorialScreenLockKey,
								text: CountingStrings.screenLockTutorial,
								child: OptionCheckRow(
									label: CountingStrings.screenLockLabel,
									value: _screenLock,
									onChanged: (bool v) {
										setState(() => _screenLock = v);
										context.read<SettingsRepository>().setScreenLockEnabled(v);
									},
								),
							),
					],
				),
			],
			startButton: SetupStartButton(
				label: CountingStrings.startButton,
				onPressed: ClickSound.wrap(context, _start),
			),
		);
	}
}
