import "package:flutter/material.dart";
import "package:provider/provider.dart";

import "../../../core/constants/asset_paths.dart";
import "../../../core/constants/ui_strings.dart";
import "../../../core/routing/app_router.dart";
import "../../../core/storage/settings_repository.dart";
import "../../../shared/widgets/click_sound.dart";
import "../../shared/screen_lock_option.dart";
import "../../shared/setup_layout.dart";

/// 嵌入拼圖設定頁：只選每關物件數（2~12）。
class InsetPuzzleSetupPage extends StatefulWidget {
	const InsetPuzzleSetupPage({super.key});

	@override
	State<InsetPuzzleSetupPage> createState() => _InsetPuzzleSetupPageState();
}

class _InsetPuzzleSetupPageState extends State<InsetPuzzleSetupPage> {
	static const int _absoluteMin = 2;
	static const int _absoluteMax = 12;

	double _min = 4;
	double _max = 8;
	bool _allowSimilar = false;
	bool _screenLock = false;
	bool _loadedFromRepo = false;

	@override
	void didChangeDependencies() {
		super.didChangeDependencies();
		if (_loadedFromRepo) return;
		_loadedFromRepo = true;
		final SettingsRepository repo = context.read<SettingsRepository>();
		int lo = 4;
		int hi = 8;
		bool allowSimilar = false;
		bool screenLock = false;
		try {
			lo = repo.insetMinPieces;
			hi = repo.insetMaxPieces;
			allowSimilar = repo.insetAllowSimilarSilhouette;
			screenLock = repo.screenLockEnabled;
		} catch (_) {}
		if (lo < _absoluteMin) lo = _absoluteMin;
		if (hi > _absoluteMax) hi = _absoluteMax;
		if (lo > hi) lo = hi;
		final double loD = lo.toDouble();
		final double hiD = hi.toDouble();
		setState(() {
			_min = loD;
			_max = hiD;
			_allowSimilar = allowSimilar;
			_screenLock = screenLock;
		});
	}

	void _persist() {
		context.read<SettingsRepository>().setInsetPieceRange(
					minPieces: _min.round(),
					maxPieces: _max.round(),
				);
	}

	void _persistAllowSimilar() {
		context
				.read<SettingsRepository>()
				.setInsetAllowSimilarSilhouette(_allowSimilar);
	}

	void _persistScreenLock() {
		context.read<SettingsRepository>().setScreenLockEnabled(_screenLock);
	}

	@override
	Widget build(BuildContext context) {
		final int minInt = _min.round();
		final int maxInt = _max.round();
		return SetupScaffold(
			title: HomeStrings.startInsetPuzzle,
			iconAsset: AssetPaths.modeInsetIcon,
			ranges: <Widget>[
				SetupRangeCard(
					title: "選擇片數範圍",
					min: _absoluteMin.toDouble(),
					max: _absoluteMax.toDouble(),
					divisions: _absoluteMax - _absoluteMin,
					values: RangeValues(_min, _max),
					onChanged: (RangeValues v) {
						setState(() {
							_min = v.start;
							_max = v.end;
						});
						_persist();
					},
				),
			],
			options: <Widget>[
				SetupOptionsCard(
					children: <Widget>[
						OptionCheckRow(
							label: "允許剪影相似",
							value: _allowSimilar,
							onChanged: (bool v) {
								setState(() => _allowSimilar = v);
								_persistAllowSimilar();
							},
						),
						if (showScreenLockOption)
							OptionCheckRow(
								label: "鎖定畫面",
								value: _screenLock,
								onChanged: (bool v) {
									setState(() => _screenLock = v);
									_persistScreenLock();
								},
							),
					],
				),
			],
			startButton: SetupStartButton(
				label: "開始",
				onPressed: ClickSound.wrap(context, () {
					Navigator.of(context).pushReplacementNamed(
						AppRoutes.insetPuzzle,
						arguments: InsetPuzzleArguments(
							minPieces: minInt,
							maxPieces: maxInt,
							allowSimilarSilhouette: _allowSimilar,
							screenLockEnabled: _screenLock,
						),
					);
				}),
			),
		);
	}
}

/// 進入 [InsetPuzzlePage] 時帶的參數。
class InsetPuzzleArguments {
	const InsetPuzzleArguments({
		required this.minPieces,
		required this.maxPieces,
		required this.allowSimilarSilhouette,
		required this.screenLockEnabled,
	});
	final int minPieces;
	final int maxPieces;

	/// 是否允許剪影相似的物件同關出現。
	/// false（預設）→ 抽 item 時門檻 0.85、嚴格排除相似剪影；
	/// true → 門檻放寬到 0.95、只擋幾乎完全相同的剪影。
	final bool allowSimilarSilhouette;

	/// 進入關卡時是否啟動 app pinning（只在 Android 有效）。
	final bool screenLockEnabled;
}
