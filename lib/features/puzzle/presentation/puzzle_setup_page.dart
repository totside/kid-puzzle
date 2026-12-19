import "dart:async";

import "package:flutter/material.dart";
import "package:provider/provider.dart";
import "package:showcaseview/showcaseview.dart";

import "../../../core/analytics/analytics_service.dart";
import "../../../core/audio/audio_service.dart";
import "../../../core/constants/asset_paths.dart";
import "../../../core/constants/ui_strings.dart";
import "../../../core/routing/app_router.dart";
import "../../../core/storage/settings_repository.dart";
import "../../../shared/widgets/click_sound.dart";
import "../../../shared/widgets/tutorial_bubble.dart";
import "../../../shared/widgets/tutorial_showcase.dart";
import "../../shared/screen_lock_option.dart";
import "../../shared/setup_layout.dart";
import "../domain/services/cell_planner.dart";
import "../puzzle_dimens.dart";

/// 進入拼圖前的設定頁：選擇片數的下限與上限。
///
/// 進入遊戲後每關會從 [min, max] 範圍內隨機選一個片數。
///
/// 排版：
/// - 第一排：「最小數字 ── slider ── 最大數字」
/// - 第二排：「玩法選項 card + 切割模式 card + 開始按鈕」
class PuzzleSetupPage extends StatefulWidget {
	const PuzzleSetupPage({super.key});

	@override
	State<PuzzleSetupPage> createState() => _PuzzleSetupPageState();
}

class _PuzzleSetupPageState extends State<PuzzleSetupPage> {
	double _min = PuzzleDimens.defaultMinPieces.toDouble();
	double _max = PuzzleDimens.defaultMaxPieces.toDouble();
	bool _showHint = true;
	Set<CutMode> _cutModes = <CutMode>{CutMode.grid, CutMode.voronoi};
	bool _rotation = false;
	bool _screenLock = false;
	bool _bigKidMode = false;
	bool _loadedFromRepo = false;

	// 完整教學流程 key（首次進入或從家長區重設後，依序播放）
	final GlobalKey _tutorialRangeKey = GlobalKey();
	final GlobalKey _tutorialHintKey = GlobalKey();
	final GlobalKey _tutorialRotationKey = GlobalKey();
	final GlobalKey _tutorialScreenLockKey = GlobalKey();
	final GlobalKey _tutorialCutModeKey = GlobalKey();

	/// 開始按鈕點下、但切割模式空集合 → 觸發這個 showcase 提醒（與完整教學流程獨立）。
	final GlobalKey _cutModeRequiredKey = GlobalKey();

	late final ShowcaseView _showcase;

	/// setup 頁教學「當前版本」。更新教學內容時 bump 此值，舊使用者會重看一次。
	static const int _setupTutorialVersion = 1;

	@override
	void initState() {
		super.initState();
		_showcase = ShowcaseView.register(
			scope: "puzzleSetup",
			disableMovingAnimation: true,
			onFinish: () => unawaited(
					AnalyticsService.instance.logTutorialComplete("puzzleSetup")),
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
		final int seen = repo.tutorialVersionSeen("puzzleSetup");
		if (seen >= _setupTutorialVersion) return;
		final List<GlobalKey> sequence = <GlobalKey>[
			_tutorialRangeKey,
			_tutorialHintKey,
			_tutorialRotationKey,
			if (_showScreenLockOption) _tutorialScreenLockKey,
			_tutorialCutModeKey,
		];
		_showcase.startShowCase(sequence);
		unawaited(AnalyticsService.instance.logTutorialBegin("puzzleSetup"));
		unawaited(
				repo.setTutorialVersionSeen("puzzleSetup", _setupTutorialVersion));
	}

	/// 只有 Android 才顯示「鎖定畫面」選項。
	bool get _showScreenLockOption => showScreenLockOption;

	// 範圍與步進依「大朋友模式」切換：
	// - 一般：2 ~ 30，step 1
	// - 大朋友：20 ~ 300，step 10
	double get _absoluteMin => _bigKidMode ? 20 : 2;
	double get _absoluteMax => _bigKidMode ? 300 : 30;
	int get _rangeStep => _bigKidMode ? 10 : 1;
	int get _rangeDivisions =>
			((_absoluteMax - _absoluteMin) / _rangeStep).round();

	/// 把 [v] snap 到 step 倍數、再夾到 [_absoluteMin, _absoluteMax]。
	int _snapToStep(num v) {
		final int step = _rangeStep;
		final int snapped = (v / step).round() * step;
		final int lo = _absoluteMin.toInt();
		final int hi = _absoluteMax.toInt();
		if (snapped < lo) return lo;
		if (snapped > hi) return hi;
		return snapped;
	}

	/// 把目前 UI 狀態寫回 [SettingsRepository]。任何欄位改動都會呼叫此方法、
	/// 確保使用者就算直接返回也不會丟失調整。Hive 的 put 是 async 但這裡不
	/// await，重排隊由 Hive 自行處理即可（後送的覆蓋先送的，最終值穩定）。
	void _persist() {
		context.read<SettingsRepository>().saveSetupConfig(
					minPieces: _min.round(),
					maxPieces: _max.round(),
					showHint: _showHint,
					cutModes: _cutModes,
					rotationEnabled: _rotation,
					screenLockEnabled: _screenLock,
				);
	}

	void _click() {
		try {
			context.read<AudioService>().play(SfxKind.click);
		} catch (_) {}
	}

	@override
	void didChangeDependencies() {
		super.didChangeDependencies();
		if (_loadedFromRepo) return;
		_loadedFromRepo = true;
		final SettingsRepository repo = context.read<SettingsRepository>();
		setState(() {
			// bigKidMode 要先讀，後面的 _snapToStep 與 _absoluteMin/Max 都依賴它。
			_bigKidMode = repo.bigKidMode;
			_min = _snapToStep(repo.minPieces).toDouble();
			_max = _snapToStep(repo.maxPieces).toDouble();
			if (_min > _max) _max = _min;
			_showHint = repo.showHint;
			final Set<CutMode> loaded = repo.cutModes;
			if (loaded.isNotEmpty) _cutModes = loaded;
			_rotation = repo.rotationEnabled;
			_screenLock = repo.screenLockEnabled;
		});
	}

	@override
	Widget build(BuildContext context) {
		final int minInt = _min.round();
		final int maxInt = _max.round();
		// helper：把某個 child 用 Showcase.withWidget 包起來，tooltip 點氣泡推進。
		Widget tutorialWrap({
			required GlobalKey key,
			required String text,
			required Widget child,
			TooltipPosition position = TooltipPosition.bottom,
		}) {
			return TutorialShowcase(
				builder: (_) => Showcase.withWidget(
					key: key,
					container: TutorialBubble(text: text, onTap: _showcase.next),
					tooltipPosition: position,
					targetBorderRadius: const BorderRadius.all(Radius.circular(20)),
					child: child,
				),
			);
		}
		return SetupScaffold(
			title: HomeStrings.startMultiPuzzle,
			iconAsset: AssetPaths.modePuzzleIcon,
			ranges: <Widget>[
				tutorialWrap(
					key: _tutorialRangeKey,
					text: SetupStrings.rangeTutorial,
					child: SetupRangeCard(
						title: SetupStrings.rangeTitle,
						min: _absoluteMin,
						max: _absoluteMax,
						divisions: _rangeDivisions,
						values: RangeValues(_min, _max),
						onChanged: (RangeValues v) {
							setState(() {
								_min = v.start;
								_max = v.end;
							});
							_persist();
						},
					),
				),
			],
			options: <Widget>[
				_OptionsCard(
					showHint: _showHint,
					rotation: _rotation,
					screenLock: _screenLock,
					showScreenLockOption: _showScreenLockOption,
					onShowHintChanged: (bool v) {
						_click();
						setState(() => _showHint = v);
						_persist();
					},
					onRotationChanged: (bool v) {
						_click();
						setState(() => _rotation = v);
						_persist();
					},
					onScreenLockChanged: (bool v) {
						_click();
						setState(() => _screenLock = v);
						_persist();
					},
					wrapShowHintRow: (Widget row) => tutorialWrap(
						key: _tutorialHintKey,
						text: SetupStrings.hintTutorial,
						child: row,
					),
					wrapRotationRow: (Widget row) => tutorialWrap(
						key: _tutorialRotationKey,
						text: SetupStrings.rotationTutorial,
						child: row,
					),
					wrapScreenLockRow: (Widget row) => tutorialWrap(
						key: _tutorialScreenLockKey,
						text: SetupStrings.screenLockTutorial,
						child: row,
					),
				),
				// 兩層 Showcase 並存：外層教學流程（startShowCase 帶 [_tutorialCutModeKey]
				// 時觸發）、內層「至少選一種」提示（_cutModeRequiredKey）。兩個 key 永遠
				// 不會同時 active，套件靠 active key 找對應 widget，不會混淆。
				tutorialWrap(
					key: _tutorialCutModeKey,
					text: SetupStrings.cutModeTutorial,
					position: TooltipPosition.top,
					child: TutorialShowcase(
						builder: (_) => Showcase.withWidget(
							key: _cutModeRequiredKey,
							container: TutorialBubble(
								text: SetupStrings.cutModeRequired,
								onTap: _showcase.next,
							),
							tooltipPosition: TooltipPosition.top,
							targetBorderRadius: const BorderRadius.all(Radius.circular(20)),
							child: _CutModeCard(
								selected: _cutModes,
								onChanged: (Set<CutMode> sel) {
									_click();
									setState(() => _cutModes = Set<CutMode>.from(sel));
									_persist();
								},
							),
						),
					),
				),
			],
			startButton: SetupStartButton(
				label: SetupStrings.startButton,
				onPressed: ClickSound.wrap(context, () {
					// 切割模式必選一種；沒選就以 showcase 提示而非導頁。
					if (_cutModes.isEmpty) {
						_showcase.startShowCase(<GlobalKey>[_cutModeRequiredKey]);
						return;
					}
					// 設定變更已即時存（_persist），這裡只需導頁。
					Navigator.of(context).pushReplacementNamed(
						AppRoutes.puzzle,
						arguments: PuzzleArguments(
							minPieces: minInt,
							maxPieces: maxInt,
							showHint: _showHint,
							cutModes: _cutModes,
							rotationEnabled: _rotation,
							screenLockEnabled: _screenLock,
							bigKidMode: _bigKidMode,
						),
					);
				}),
			),
		);
	}
}

/// 玩法選項白卡：提示線 / 旋轉 / （Android）鎖定畫面 上下並排。
///
/// 每個 row 可以接一個 builder（傳入該 row 的 widget、回傳已包好 Showcase 的 widget）。
/// 沒傳 builder 時用 row 原樣。這樣外層可以把對應 row 包進 [Showcase]、
/// 而 `_OptionsCard` 內部不需要認識 Showcase 細節。
class _OptionsCard extends StatelessWidget {
	const _OptionsCard({
		required this.showHint,
		required this.rotation,
		required this.screenLock,
		required this.showScreenLockOption,
		required this.onShowHintChanged,
		required this.onRotationChanged,
		required this.onScreenLockChanged,
		this.wrapShowHintRow,
		this.wrapRotationRow,
		this.wrapScreenLockRow,
	});

	final bool showHint;
	final bool rotation;
	final bool screenLock;
	final bool showScreenLockOption;
	final ValueChanged<bool> onShowHintChanged;
	final ValueChanged<bool> onRotationChanged;
	final ValueChanged<bool> onScreenLockChanged;

	/// 對「顯示提示線」row 額外包一層（一般用來放 [Showcase]）。
	final Widget Function(Widget)? wrapShowHintRow;
	final Widget Function(Widget)? wrapRotationRow;
	final Widget Function(Widget)? wrapScreenLockRow;

	@override
	Widget build(BuildContext context) {
		Widget wrap(Widget Function(Widget)? f, Widget child) =>
				f == null ? child : f(child);
		return SetupOptionsCard(
			children: <Widget>[
				wrap(
					wrapShowHintRow,
					OptionCheckRow(
						label: SetupStrings.showHintLabel,
						value: showHint,
						onChanged: onShowHintChanged,
					),
				),
				wrap(
					wrapRotationRow,
					OptionCheckRow(
						label: SetupStrings.rotationLabel,
						value: rotation,
						onChanged: onRotationChanged,
					),
				),
				if (showScreenLockOption)
					wrap(
						wrapScreenLockRow,
						OptionCheckRow(
							label: SetupStrings.screenLockLabel,
							value: screenLock,
							onChanged: onScreenLockChanged,
						),
					),
			],
		);
	}
}

/// 切割模式選擇卡（方格 / 不規則，可複選）。
class _CutModeCard extends StatelessWidget {
	const _CutModeCard({required this.selected, required this.onChanged});

	final Set<CutMode> selected;
	final ValueChanged<Set<CutMode>> onChanged;

	@override
	Widget build(BuildContext context) {
		return SetupCard(
			padding: const EdgeInsets.all(10),
			child: SegmentedButton<CutMode>(
				multiSelectionEnabled: true,
				emptySelectionAllowed: true,
				direction: Axis.vertical,
				style: ButtonStyle(
					shape: WidgetStateProperty.all(
						RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
					),
					textStyle: const WidgetStatePropertyAll<TextStyle>(
						TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
					),
				),
				segments: const <ButtonSegment<CutMode>>[
					ButtonSegment<CutMode>(
						value: CutMode.grid,
						label: Text(SetupStrings.cutModeGrid),
						icon: Icon(Icons.grid_view_rounded),
					),
					ButtonSegment<CutMode>(
						value: CutMode.voronoi,
						label: Text(SetupStrings.cutModeVoronoi),
						icon: Icon(Icons.scatter_plot_rounded),
					),
				],
				selected: selected,
				onSelectionChanged: onChanged,
			),
		);
	}
}

/// 進入 [PuzzlePage] 時帶的參數。
class PuzzleArguments {
	const PuzzleArguments({
		required this.minPieces,
		required this.maxPieces,
		required this.showHint,
		required this.cutModes,
		required this.rotationEnabled,
		required this.screenLockEnabled,
		required this.bigKidMode,
	});

	final int minPieces;
	final int maxPieces;
	final bool showHint;

	/// 啟用的切割模式集合（非空）；每關隨機抽一個。
	final Set<CutMode> cutModes;

	/// 是否啟用旋轉模式：散落時隨機角度、第二指控制旋轉、融合需角度一致、
	/// 鎖定需角度為 0。
	final bool rotationEnabled;

	/// 是否在進入拼圖頁時啟用「鎖定畫面」（Android app pinning）。只有 Android
	/// 平台會生效；其他平台即使勾選也 no-op。
	final bool screenLockEnabled;

	/// 是否啟用「大朋友模式」。painter 用此 flag 決定是否減半邊框寬度。
	final bool bigKidMode;
}

