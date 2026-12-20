import "dart:async";
import "dart:math";
import "dart:ui" as ui;

import "package:flutter/material.dart";
import "package:flutter_animate/flutter_animate.dart";
import "package:provider/provider.dart";

import "../../../core/analytics/analytics_service.dart";
import "../../../core/audio/audio_service.dart";
import "../../../core/audio/voice_service.dart";
import "../../../core/constants/app_colors.dart";
import "../../../core/constants/ui_strings.dart";
import "../../../core/network/background_asset_cache.dart";
import "../../../core/sprites/sprite_manifest.dart";
import "../../../core/sprites/sprite_registry.dart";
import "../../../core/sprites/sprite_selection.dart";
import "../../../core/storage/settings_repository.dart";
import "../../../core/system/media_volume.dart";
import "../../../shared/widgets/click_sound.dart";
import "../../../shared/widgets/loading_spinner_overlay.dart";
import "../../shared/board_close_button.dart";
import "../../shared/cache_aware_picker.dart";
import "../../shared/confetti_burst.dart";
import "../../shared/cooldown_picker.dart";
import "../../shared/screen_lock_option.dart";
import "../domain/choice_layout.dart";
import "../domain/choice_question.dart";
import "choice_game_setup_page.dart";

/// 選擇題共用語音（不含物件名稱，見 docs 的新遊戲規格）。
class ChoiceVoices {
	const ChoiceVoices._();

	static const String _dir = "assets/audio/voice/choice";

	/// 聽音找物出題：「哪個是……」（後面接物件名稱）
	static const String promptWhich = "$_dir/prompt_which.mp3";

	/// 看圖選名出題：「這是什麼呢？」
	static const String promptWhat = "$_dir/prompt_what.mp3";

	static const List<String> correct = <String>[
		"$_dir/correct_1.mp3",
		"$_dir/correct_2.mp3",
		"$_dir/correct_3.mp3",
	];

	static const List<String> wrong = <String>[
		"$_dir/wrong_1.mp3",
		"$_dir/wrong_2.mp3",
		"$_dir/wrong_3.mp3",
	];

	static const List<String> all = <String>[promptWhich, promptWhat, ...correct, ...wrong];
}

/// 選擇題遊戲主畫面（聽音找物 / 看圖選名共用）。
///
/// 每題流程：
/// 1. 抽一個類別、從中抽答案（有冷卻），再依設定從同類別或其他類別抽誘答選項
/// 2. 選項進場後出題：聽音找物唸「哪個是……」＋名稱；看圖選名唸「這是什麼呢？」
/// 3. 點選項（以按下為準）→ 唸出它的名稱 → 答對接短句後直接下一題；答錯接「不是這個哦」
/// 語音播放中不接受作答。按題目區重播題目。
class ChoiceGamePage extends StatefulWidget {
	const ChoiceGamePage({super.key, required this.kind});

	final ChoiceGameKind kind;

	@override
	State<ChoiceGamePage> createState() => _ChoiceGamePageState();
}

class _ChoiceGamePageState extends State<ChoiceGamePage> {
	/// 名稱與後面那句之間的間隔
	static const Duration _nameGap = Duration(milliseconds: 350);

	/// 選項進場後多久開始出題
	static const Duration _promptDelay = Duration(milliseconds: 700);

	/// 名稱語音最多等多久（語音 future 出錯或卡住時不能擋住遊戲）
	static const Duration _nameWaitLimit = Duration(seconds: 4);

	/// 看圖選名不用這些類別：選項文字一看就知道答案
	static const Set<String> _readExcludedCategories = <String>{"number", "zhuyin", "alphabet"};

	/// 文字選項的寬高比
	static const double _textOptionAspect = 2.4;

	final Random _random = Random();

	int _minOptions = 2;
	int _maxOptions = 3;
	bool _sameCategory = false;
	bool _screenLockEnabled = false;
	bool _initialized = false;

	late final CooldownPicker<String> _categoryPicker = CooldownPicker<String>(random: _random);
	final Map<String, CooldownPicker<String>> _itemPickers = <String, CooldownPicker<String>>{};
	bool _firstLevel = true;

	_ChoiceRound? _round;
	int _roundCount = 0;

	/// 正在出題（含選項進場）：選項呈現不能按的樣子，不接受作答與重播
	bool _prompting = true;

	/// 每次作答 / 重播 +1；非同步流程醒來時比對，被新的操作取代就不再往下做
	/// （例如點錯後還沒唸「不是這個哦」就點了下一個）
	int _flow = 0;

	/// 正在準備下一題（載入素材）：顯示 spinner
	bool _loadingNext = false;

	/// 答對時的彩帶拉炮：每答對一次 +1（當 key 重播動畫）
	int _confetti = 0;

	/// Android 媒體音量是 0：顯示「請把音量調大」（每秒查一次，調大就消失）
	bool _muted = false;
	Timer? _volumeTimer;

	bool get _listen => widget.kind == ChoiceGameKind.listen;

	@override
	void didChangeDependencies() {
		super.didChangeDependencies();
		if (_initialized) return;
		_initialized = true;
		final Object? args = ModalRoute.of(context)?.settings.arguments;
		if (args is ChoiceGameArguments) {
			_minOptions = args.minOptions;
			_maxOptions = args.maxOptions;
			_sameCategory = args.sameCategory;
			_screenLockEnabled = args.screenLockEnabled;
		}
		WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
		if (MediaVolume.supported) {
			unawaited(_checkVolume());
			_volumeTimer = Timer.periodic(const Duration(seconds: 1), (_) => _checkVolume());
		}
	}

	Future<void> _checkVolume() async {
		final bool muted = await MediaVolume.isMuted();
		if (mounted && muted != _muted) setState(() => _muted = muted);
	}

	@override
	void dispose() {
		_volumeTimer?.cancel();
		unawaited(_round?.tracker.exit());
		disableScreenLockGuard();
		super.dispose();
	}

	Future<void> _bootstrap() async {
		await maybeEnableScreenLock(_screenLockEnabled);
		if (!mounted) return;
		final SpriteRegistry registry = context.read<SpriteRegistry>();
		final VoiceService voice = context.read<VoiceService>();
		await Future.wait(<Future<void>>[
			if (!registry.isLoaded) registry.load(),
			for (final String a in ChoiceVoices.all) voice.preloadClip(a),
		]);
		if (!mounted) return;
		await _nextRound();
	}

	/// 當下可用的 (類別, 物件 id)；看圖選名排除數字、注音、字母。
	List<({SpriteCategory category, Set<String> itemIds})> _usableCategories(SpriteRegistry registry) {
		final Set<String> resolved = SpriteSelection.resolveSelected(
			stored: context.read<SettingsRepository>().spriteSelections,
			categories: registry.categories,
		);
		return <({SpriteCategory category, Set<String> itemIds})>[
			for (final SpriteCategory c in registry.categories)
				if (_listen || !_readExcludedCategories.contains(c.id))
					if (SpriteSelection.usableItemIds(c, resolved).isNotEmpty)
						(category: c, itemIds: SpriteSelection.usableItemIds(c, resolved)),
		];
	}

	Future<void> _nextRound() async {
		if (_loadingNext) return;
		setState(() {
			_loadingNext = true;
			_prompting = true;
		});
		_ChoiceRound? round;
		try {
			round = await _buildRound();
		} finally {
			if (mounted) setState(() => _loadingNext = false);
		}
		if (!mounted) return;
		if (round == null) {
			await _showNoCategoryThenExit();
			return;
		}
		setState(() => _round = round);
		unawaited(round.tracker.start());
		await Future<void>.delayed(_promptDelay);
		if (!mounted || _round != round) return;
		await _playPrompt(round);
		if (!mounted || _round != round) return;
		setState(() => _prompting = false);
	}

	/// 出一題；沒有可用素材時回 null。
	Future<_ChoiceRound?> _buildRound() async {
		final SpriteRegistry registry = context.read<SpriteRegistry>();
		final BackgroundAssetCache cache = context.read<BackgroundAssetCache>();
		final List<({SpriteCategory category, Set<String> itemIds})> usable = _usableCategories(registry);
		// 聽音找物的答案一定要有名稱語音；類別裡都沒有的話換一個類別（最多試幾次）
		for (int attempt = 0; attempt < 4 && usable.isNotEmpty; attempt++) {
			final bool isFirst = _firstLevel;
			_firstLevel = false;
			final String? catId = CacheAwarePicker.pick<String>(
				picker: _categoryPicker,
				candidates: usable.map((({SpriteCategory category, Set<String> itemIds}) e) => e.category.id),
				isCached: cache.isSpriteCategoryCached,
				firstLevel: isFirst,
			);
			final ({SpriteCategory category, Set<String> itemIds}) selected = catId != null
					? usable.firstWhere((({SpriteCategory category, Set<String> itemIds}) e) => e.category.id == catId)
					: usable[_random.nextInt(usable.length)];
			final SpriteCategory category = selected.category;
			await registry.preloadCategory(category);
			if (!mounted) return null;
			final List<SpriteItem> answers = <SpriteItem>[
				for (final SpriteItem it in category.items)
					if (selected.itemIds.contains(it.id) && (!_listen || registry.hasNameVoice(it))) it,
			];
			if (answers.isEmpty) {
				usable.remove(selected);
				continue;
			}
			final CooldownPicker<String> itemPicker =
					_itemPickers.putIfAbsent(category.id, () => CooldownPicker<String>(random: _random));
			final String answerId = itemPicker.pick(answers.map((SpriteItem it) => it.id)) ?? answers.first.id;
			final SpriteItem answer = answers.firstWhere((SpriteItem it) => it.id == answerId);

			final int count = pickOptionCount(_minOptions, _maxOptions, _random);
			final ChoiceQuestion<SpriteItem> question = buildChoiceQuestion<SpriteItem>(
				answer: answer,
				distractorPool: _distractorPool(registry, usable, selected, count),
				count: count,
				random: _random,
				nameOf: (SpriteItem it) => it.name,
			);
			if (question.options.length < 2) {
				usable.remove(selected);
				continue;
			}
			// 誘答選項來自其他類別時，那些類別的圖與語音也要載
			final Set<SpriteCategory> categories = <SpriteCategory>{
				for (final SpriteItem it in question.options) registry.categoryOfItem(it.id)!,
			};
			await Future.wait(<Future<void>>[
				for (final SpriteCategory c in categories)
					if (c != category) registry.preloadCategory(c),
			]);
			if (!mounted) return null;
			final Map<String, ui.Image> images = <String, ui.Image>{};
			for (final SpriteItem it in question.options) {
				final ui.Image? img = registry.atlas.cachedImage(registry.categoryOfItem(it.id)!.sheet.file);
				if (img != null) images[it.id] = img;
			}
			if (images.length != question.options.length) {
				usable.remove(selected);
				continue;
			}
			return _ChoiceRound(
				id: (_round?.id ?? 0) + 1,
				question: question,
				images: images,
				srcRects: <String, Rect>{
					for (final SpriteItem it in question.options) it.id: registry.srcRectOf(it),
				},
				tracker: LevelTracker(
					gameMode: _listen ? AnalyticsService.gameModeListen : AnalyticsService.gameModeRead,
					pieceCount: question.options.length,
					levelIndex: ++_roundCount,
					rangeMin: _minOptions,
					rangeMax: _maxOptions,
					screenLock: _screenLockEnabled,
					extra: <String, Object?>{
						"category": category.id,
						"same_category": AnalyticsService.flag(_sameCategory),
					},
				),
			);
		}
		return null;
	}

	/// 誘答選項的候選：同類別就是同類別的其他物件；跨類別則每個其他類別各抽一個
	/// （輪幾輪湊夠），讓選項盡量來自不同類別。只有一個類別可用時退回同類別。
	List<SpriteItem> _distractorPool(
		SpriteRegistry registry,
		List<({SpriteCategory category, Set<String> itemIds})> usable,
		({SpriteCategory category, Set<String> itemIds}) selected,
		int count,
	) {
		List<SpriteItem> itemsOf(({SpriteCategory category, Set<String> itemIds}) e) =>
				<SpriteItem>[for (final SpriteItem it in e.category.items) if (e.itemIds.contains(it.id)) it];
		final List<({SpriteCategory category, Set<String> itemIds})> others =
				usable.where((({SpriteCategory category, Set<String> itemIds}) e) => e != selected).toList();
		if (_sameCategory || others.isEmpty) return itemsOf(selected);
		others.shuffle(_random);
		final List<List<SpriteItem>> lists = <List<SpriteItem>>[
			for (final ({SpriteCategory category, Set<String> itemIds}) e in others) itemsOf(e)..shuffle(_random),
		];
		final List<SpriteItem> pool = <SpriteItem>[];
		for (int round = 0; pool.length < count * 2 && round < 4; round++) {
			for (final List<SpriteItem> l in lists) {
				if (round < l.length) pool.add(l[round]);
			}
		}
		return pool;
	}

	/// 出題語音。聽音找物：「哪個是……」＋名稱；看圖選名：「這是什麼呢？」
	Future<void> _playPrompt(_ChoiceRound round) async {
		final VoiceService voice = context.read<VoiceService>();
		if (_listen) {
			await voice.speakClipAndWait(ChoiceVoices.promptWhich);
			await Future<void>.delayed(_nameGap);
			if (!mounted || _round != round) return;
			await _playName(round.question.answer);
		} else {
			await voice.speakClipAndWait(ChoiceVoices.promptWhat);
		}
	}

	/// 唸物件名稱；沒有語音（或語音關閉）時放 snap 音效。
	Future<void> _playName(SpriteItem item) async {
		final SpriteRegistry registry = context.read<SpriteRegistry>();
		if (registry.voiceEnabled && registry.hasNameVoice(item)) {
			try {
				await registry.playName(item).timeout(_nameWaitLimit);
			} on TimeoutException {
				unawaited(AnalyticsService.instance.logTechFallback("voice_wait_timeout"));
			} catch (_) {}
		} else {
			context.read<AudioService>().play(SfxKind.snap);
			await Future<void>.delayed(const Duration(milliseconds: 400));
		}
	}

	/// 可以作答：沒在出題、沒有選項正在唸名稱、還沒答對
	bool _canAnswer(_ChoiceRound round) =>
			_round == round && !_prompting && !_loadingNext && round.activeIndex == null && !round.solved;

	Future<void> _replay() async {
		final _ChoiceRound? round = _round;
		if (round == null || !_canAnswer(round)) return;
		final int flow = ++_flow;
		// 點錯後的「不是這個哦」還在唸的話先停掉
		unawaited(context.read<VoiceService>().stop());
		setState(() => _prompting = true);
		await _playPrompt(round);
		if (!mounted || _round != round || _flow != flow) return;
		setState(() => _prompting = false);
	}

	/// 按下選項：唸它的名稱，唸的期間其他選項不能按；唸完之後
	/// 答對 → 彩帶拉炮＋短句 → 下一題；答錯 → 解鎖，再接「不是這個哦」（可以直接點下一個，會把這句截掉）。
	Future<void> _onOptionDown(_ChoiceRound round, int index) async {
		if (!_canAnswer(round)) return;
		final int flow = ++_flow;
		final SpriteItem item = round.question.options[index];
		final bool correct = round.question.isCorrect(item);
		final VoiceService voice = context.read<VoiceService>();
		unawaited(voice.stop());
		setState(() {
			round.activeIndex = index;
			round.taps[index] = (round.taps[index] ?? 0) + 1;
		});
		await _playName(item);
		if (!mounted || _round != round || _flow != flow) return;
		if (correct) {
			unawaited(round.tracker.complete());
			await Future<void>.delayed(_nameGap);
			if (!mounted || _round != round) return;
			setState(() {
				round.solved = true;
				_confetti++;
			});
			await Future.wait(<Future<void>>[
				voice.speakClipAndWait(ChoiceVoices.correct[_random.nextInt(ChoiceVoices.correct.length)]),
				// 語音關閉時也讓答對的效果停留一下
				Future<void>.delayed(const Duration(milliseconds: 800)),
			]);
			if (!mounted || _round != round) return;
			await _nextRound();
		} else {
			round.tracker.mismatchCount++;
			setState(() => round.activeIndex = null);
			await Future<void>.delayed(_nameGap);
			if (!mounted || _round != round || _flow != flow) return;
			unawaited(voice.speakClipAndWait(ChoiceVoices.wrong[_random.nextInt(ChoiceVoices.wrong.length)]));
		}
	}

	Future<void> _showNoCategoryThenExit() async {
		await showDialog<void>(
			context: context,
			barrierDismissible: false,
			builder: (BuildContext ctx) => AlertDialog(
				title: const Text(ChoiceStrings.noCategoryTitle),
				content: Text(_listen ? ChoiceStrings.noCategoryDesc : ChoiceStrings.readNoCategoryDesc),
				actions: <Widget>[
					ElevatedButton(
						onPressed: ClickSound.wrap(ctx, () => Navigator.of(ctx).pop()),
						child: const Text(ChoiceStrings.ok),
					),
				],
			),
		);
		if (!mounted) return;
		unawaited(Navigator.of(context).maybePop());
	}

	@override
	Widget build(BuildContext context) {
		final _ChoiceRound? round = _round;
		final EdgeInsets safe = MediaQuery.paddingOf(context);
		return Scaffold(
			backgroundColor: AppColors.cream,
			body: LayoutBuilder(
				builder: (BuildContext context, BoxConstraints constraints) {
					final Size size = Size(constraints.maxWidth, constraints.maxHeight);
					// 每個 child 都給 key：題目換了、選項數不同時，Stack 才不會把彩帶拉炮
					// 對應到別的 element（state 重建 → 動畫重播）
					return Stack(
						children: <Widget>[
							Positioned.fill(
								key: const ValueKey<String>("choice-round"),
								child: round == null ? const SizedBox.shrink() : Stack(children: _buildRoundWidgets(round, size, safe)),
							),
							// 彩帶拉炮蓋在選項上，換下一題時繼續落完
							Positioned.fill(
								key: const ValueKey<String>("choice-confetti"),
								child: _confetti > 0 ? ConfettiBurst(key: ValueKey<int>(_confetti)) : const SizedBox.shrink(),
							),
							if (_loadingNext) const LoadingSpinnerOverlay(),
							if (_muted)
								Positioned(
									key: const ValueKey<String>("choice-muted"),
									top: 16 + safe.top,
									left: 16 + safe.left,
									child: const IgnorePointer(child: _MutedBadge()),
								),
							Positioned(
								top: 12,
								right: 12,
								child: BoardCloseButton(
									repaint: null,
									bigKidMode: context.read<SettingsRepository>().bigKidMode,
									shouldHide: () => false,
									onClose: () => Navigator.of(context).maybePop(),
								),
							),
						],
					);
				},
			),
		);
	}

	List<Widget> _buildRoundWidgets(_ChoiceRound round, Size size, EdgeInsets safe) {
		final ChoiceLayout layout = ChoiceLayout.compute(
			size: size,
			safe: safe,
			optionCount: round.question.options.length,
			optionAspect: _listen ? 1 : _textOptionAspect,
		);
		final SpriteItem answer = round.question.answer;
		return <Widget>[
			Positioned.fromRect(
				key: ValueKey<String>("choice-q-${round.id}"),
				rect: layout.question,
				child: _QuestionCard(
					replayEnabled: _canAnswer(round),
					onReplay: _replay,
					child: _listen
							? const _ListenQuestionMark()
							: _SpriteView(image: round.images[answer.id]!, srcRect: round.srcRects[answer.id]!),
				).animate().fadeIn(duration: 250.ms),
			),
			for (int i = 0; i < round.question.options.length; i++)
				Positioned.fromRect(
					key: ValueKey<String>("choice-${round.id}-$i"),
					rect: layout.options[i],
					child: _buildOption(round, i, layout.options[i])
							// 選項進場：依序彈出
							.animate(delay: (150 + i * 90).ms)
							.fadeIn(duration: 200.ms)
							.scale(
								duration: 350.ms,
								curve: Curves.easeOutBack,
								begin: const Offset(0.5, 0.5),
								end: const Offset(1, 1),
							),
				),
		];
	}

	Widget _buildOption(_ChoiceRound round, int index, Rect rect) {
		final SpriteItem item = round.question.options[index];
		final bool isAnswer = round.question.isCorrect(item);
		final bool highlight = round.solved && isAnswer;
		// 出題中、或別的選項正在唸名稱時，呈現不能按的樣子
		final bool locked = _prompting || (round.activeIndex != null && round.activeIndex != index);
		final double opacity = round.solved ? (isAnswer ? 1 : 0.35) : (locked ? 0.45 : 1);
		Widget card = AnimatedContainer(
			duration: const Duration(milliseconds: 200),
			decoration: BoxDecoration(
				color: AppColors.paper,
				borderRadius: BorderRadius.circular(rect.shortestSide * 0.16),
				border: Border.all(
					color: highlight ? AppColors.honey : AppColors.ink.withValues(alpha: 0.12),
					width: highlight ? 6 : 1.5,
				),
				boxShadow: <BoxShadow>[
					BoxShadow(
						color: (highlight ? AppColors.honey : AppColors.ink).withValues(alpha: highlight ? 0.6 : 0.18),
						blurRadius: highlight ? 18 : 8,
						offset: const Offset(0, 3),
					),
				],
			),
			padding: EdgeInsets.all(rect.shortestSide * 0.1),
			child: _listen
					? _SpriteView(image: round.images[item.id]!, srcRect: round.srcRects[item.id]!)
					: Center(
							child: FittedBox(
								fit: BoxFit.scaleDown,
								child: Text(
									item.name,
									maxLines: 1,
									softWrap: false,
									style: TextStyle(
										fontSize: rect.height * 0.5,
										fontWeight: FontWeight.bold,
										color: AppColors.ink,
									),
								),
							),
						),
		);
		card = AnimatedOpacity(
			duration: const Duration(milliseconds: 250),
			opacity: opacity,
			child: AnimatedScale(
				duration: const Duration(milliseconds: 250),
				curve: Curves.easeOutBack,
				scale: highlight ? 1.08 : 1,
				child: card,
			),
		);
		// 點一下彈一下（每次點都重播）
		final int taps = round.taps[index] ?? 0;
		if (taps > 0) {
			card = card
					.animate(key: ValueKey<int>(taps))
					.scale(duration: 110.ms, curve: Curves.easeOut, begin: const Offset(1, 1), end: const Offset(1.1, 1.1))
					.then()
					.scale(duration: 180.ms, curve: Curves.easeIn, begin: const Offset(1, 1), end: const Offset(1 / 1.1, 1 / 1.1));
		}
		return Listener(
			behavior: HitTestBehavior.opaque,
			onPointerDown: (_) => _onOptionDown(round, index),
			child: card,
		);
	}
}

/// 題目區：圓角卡片，整張按下去就重播題目（以按下為準）。不能重播時（出題中、作答中）變淡。
class _QuestionCard extends StatelessWidget {
	const _QuestionCard({required this.replayEnabled, required this.onReplay, required this.child});

	final bool replayEnabled;
	final VoidCallback onReplay;
	final Widget child;

	@override
	Widget build(BuildContext context) {
		return LayoutBuilder(
			builder: (BuildContext context, BoxConstraints c) {
				final double side = min(c.maxWidth, c.maxHeight);
				return Center(
					child: Listener(
						behavior: HitTestBehavior.opaque,
						onPointerDown: (_) {
							if (replayEnabled) onReplay();
						},
						child: Container(
							width: side,
							height: side,
							decoration: BoxDecoration(
								color: AppColors.paper,
								borderRadius: BorderRadius.circular(side * 0.12),
								border: Border.all(color: AppColors.ink.withValues(alpha: 0.12), width: 1.5),
								boxShadow: <BoxShadow>[
									BoxShadow(color: AppColors.ink.withValues(alpha: 0.18), blurRadius: 10, offset: const Offset(0, 4)),
								],
							),
							padding: EdgeInsets.all(side * 0.12),
							child: AnimatedOpacity(
								duration: const Duration(milliseconds: 200),
								opacity: replayEnabled ? 1 : 0.5,
								child: child,
							),
						),
					),
				);
			},
		);
	}
}

/// 媒體音量為 0 時的提示（給旁邊的家長看）。
class _MutedBadge extends StatelessWidget {
	const _MutedBadge();

	@override
	Widget build(BuildContext context) {
		return Container(
			padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
			decoration: BoxDecoration(
				color: AppColors.honeyDeep,
				borderRadius: BorderRadius.circular(24),
				boxShadow: <BoxShadow>[
					BoxShadow(color: AppColors.ink.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 3)),
				],
			),
			child: const Row(
				mainAxisSize: MainAxisSize.min,
				children: <Widget>[
					Icon(Icons.volume_off_rounded, color: Colors.white, size: 26),
					SizedBox(width: 8),
					Text(
						ChoiceStrings.volumeMuted,
						style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
					),
				],
			),
		).animate().fadeIn(duration: 250.ms).shake(hz: 3, offset: const Offset(3, 0), duration: 600.ms);
	}
}

/// 聽音找物的題目區：耳朵圖案（不寫文字，題目只用聽的；按下去重播）。
class _ListenQuestionMark extends StatelessWidget {
	const _ListenQuestionMark();

	@override
	Widget build(BuildContext context) {
		return const FittedBox(child: Icon(Icons.hearing_rounded, color: AppColors.honey));
	}
}

/// 畫 sprite sheet 上的一格（置中、等比）。
class _SpriteView extends StatelessWidget {
	const _SpriteView({required this.image, required this.srcRect});

	final ui.Image image;
	final Rect srcRect;

	@override
	Widget build(BuildContext context) => CustomPaint(painter: _SpritePainter(image: image, srcRect: srcRect));
}

class _SpritePainter extends CustomPainter {
	_SpritePainter({required this.image, required this.srcRect});

	final ui.Image image;
	final Rect srcRect;

	@override
	void paint(Canvas canvas, Size size) {
		final double side = size.shortestSide;
		final Rect dst = Rect.fromCenter(center: size.center(Offset.zero), width: side, height: side);
		canvas.drawImageRect(image, srcRect, dst, Paint()..filterQuality = FilterQuality.medium);
	}

	@override
	bool shouldRepaint(covariant _SpritePainter oldDelegate) =>
			oldDelegate.image != image || oldDelegate.srcRect != srcRect;
}

/// 一題的資料與進行中狀態。以 identity 判斷 async callback 是否已過期。
class _ChoiceRound {
	_ChoiceRound({
		required this.id,
		required this.question,
		required this.images,
		required this.srcRects,
		required this.tracker,
	});

	final int id;
	final ChoiceQuestion<SpriteItem> question;

	/// 物件 id → 所屬 sheet 的圖
	final Map<String, ui.Image> images;
	final Map<String, Rect> srcRects;
	final LevelTracker tracker;

	/// 選項 index → 被點了幾次（觸發「彈一下」動畫）
	final Map<int, int> taps = <int, int>{};

	/// 正在唸名稱的選項（唸完前其他選項不能按）
	int? activeIndex;

	bool solved = false;
}
