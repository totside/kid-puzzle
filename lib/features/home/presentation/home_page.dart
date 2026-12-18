import "dart:async";
import "dart:math" as math;

import "package:flutter/material.dart";
import "package:provider/provider.dart";
import "package:showcaseview/showcaseview.dart";

import "../../../core/analytics/analytics_service.dart";
import "../../../core/constants/app_colors.dart";
import "../../../core/constants/ui_strings.dart";
import "../../../core/routing/app_router.dart";
import "../../../core/routing/route_observer.dart";
import "../../../core/storage/settings_repository.dart";
import "../../../core/system/interop.dart";
import "../../../core/update/update_checker.dart";
import "../../../shared/widgets/centered_showcase_bubble.dart";
import "../../../shared/widgets/click_sound.dart";
import "../../../shared/widgets/font_ready_signal.dart";
import "../../../shared/widgets/tutorial_bubble.dart";
import "../../../shared/widgets/tutorial_showcase.dart";
// 家長鎖暫時停用、保留 import 以便日後恢復（見 _enterParent）。
// ignore: unused_import
import "../../../shared/widgets/parental_lock_dialog.dart";
import "widgets/gear_button.dart";

/// 首頁：大「開始」按鈕、右上長按齒輪進家長區。
///
/// 首次進入時自動播放教學流程（依序高亮遊戲模式按鈕列、齒輪按鈕）。
/// 每次更新教學內容把 [_homeTutorialVersion] +1，讓所有舊使用者重新看一次。
class HomePage extends StatefulWidget {
	const HomePage({super.key});

	/// 首頁教學「當前版本」。更新教學內容時 bump 此值，舊使用者會重看一次。
	/// v2：新增記憶遊戲、「開始」步驟改為高亮整排模式按鈕並更新文案。
	static const int _homeTutorialVersion = 2;

	@override
	State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with RouteAware {
	/// 模式卡片之間的間距
	static const double _gap = 20;

	/// 卡片區左右至少留的邊
	static const double _sideMargin = 24;

	/// 卡片區上下保留給齒輪（上）與標題（下）的總高度
	static const double _topBottomReserve = 132;

	final GlobalKey _welcomeKey = GlobalKey();
	final GlobalKey _pwaHintKey = GlobalKey();
	final GlobalKey _startKey = GlobalKey();
	final GlobalKey _gearKey = GlobalKey();
	late final ShowcaseView _showcase;

	/// PWA 安裝引導文案；null 表示不顯示（非 web 或已 standalone）。
	/// `_maybeStartTutorial` 啟動時固定一次，避免步驟陣列在中途變動。
	String? _pwaHint;

	@override
	void initState() {
		super.initState();
		// 全域關掉套件的上下飄動動畫：實作每幀 markNeedsPaint 整個 tooltip
		// 子樹，連 RepaintBoundary 都擋不住、在 web 上重繪文字 + shadow 很重。
		// 改由 TutorialBubble / CenteredShowcaseBubble 自行做動畫（有 RB 保護）。
		_showcase = ShowcaseView.register(
			scope: "home",
			disableMovingAnimation: true,
			onFinish: () => unawaited(
					AnalyticsService.instance.logTutorialComplete("home")),
		);
		// 等第一幀畫完才能取得各 widget 的實際 rect、再啟動教學
		WidgetsBinding.instance.addPostFrameCallback((_) => _maybeStartTutorial());
	}

	@override
	void didChangeDependencies() {
		super.didChangeDependencies();
		// 訂閱 RouteObserver：當從家長頁 pop 回來時觸發 didPopNext，
		// 重新檢查教學版本（家長頁有「重新觀看教學」按鈕會清掉版本紀錄）。
		final ModalRoute<void>? route = ModalRoute.of(context);
		if (route != null) {
			appRouteObserver.subscribe(this, route);
		}
	}

	@override
	void dispose() {
		appRouteObserver.unsubscribe(this);
		_showcase.unregister();
		super.dispose();
	}

	@override
	void didPopNext() {
		// 從子頁面 pop 回首頁：教學版本可能被重設，重跑一次檢查。
		_maybeStartTutorial();
	}

	Future<void> _maybeStartTutorial() async {
		if (!mounted) return;
		final SettingsRepository repo = context.read<SettingsRepository>();
		final int seen = repo.tutorialVersionSeen("home");
		if (seen >= HomePage._homeTutorialVersion) return;
		// Web：等 FontReadyProbe 量到中文字寬度正常才啟動，避免 TextPainter
		// 與 RenderBox 量到 fallback tofu 寬度導致氣泡 layout / target rect 失準。
		await waitForFontsReady();
		if (!mounted) return;

		// 依平台/瀏覽器決定是否插入 PWA 安裝引導步驟（welcome 之後）。
		// interop 只回 "safari" / "generic" / null 標籤，文案在本檔對應。
		final String? kind = pwaInstallHint();
		final String? hint = switch (kind) {
			"safari" => HomeStrings.pwaHintSafari,
			"generic" => HomeStrings.pwaHintGeneric,
			_ => null,
		};
		setState(() => _pwaHint = hint);

		final List<GlobalKey> steps = <GlobalKey>[
			_welcomeKey,
			if (hint != null) _pwaHintKey,
			_startKey,
			_gearKey,
		];
		_showcase.startShowCase(steps);
		unawaited(AnalyticsService.instance.logTutorialBegin("home"));
		// 不等使用者真的看完，直接記為「已看過」— 避免使用者中途離開又每次都被
		// 強塞同一輪教學。要重看請從家長區提供入口（後續實作）。
		unawaited(
				repo.setTutorialVersionSeen("home", HomePage._homeTutorialVersion));
	}

	@override
	Widget build(BuildContext context) {
		// 在這裡建好再交給 TutorialShowcase：它的 builder 會在首頁沒有重建時單獨
		// 執行（尺寸變動、字型載入），不能在裡面用首頁的 context 做 watch。
		final Widget gearButton = GearButton(
			onLongPressComplete: () => _enterParent(context),
			bigKidMode: context.read<SettingsRepository>().bigKidMode,
			// Android 有新版時加小紅點（不跳對話框，首頁是小朋友在點的）
			showBadge: context.watch<UpdateChecker>().hasUpdate,
		);
		// 模式卡片：橫向手機排成一排四張（高度不夠排兩排），其餘（直向、平板以上）排成 2 × 2。
		// 卡片大小同時受寬、高限制：上下留給齒輪與標題、左右留邊。
		final Size screen = MediaQuery.sizeOf(context);
		final EdgeInsets safe = MediaQuery.paddingOf(context);
		final double availW = screen.width - safe.horizontal - 2 * _sideMargin;
		final double availH = screen.height - safe.vertical - _topBottomReserve;
		final bool landscapePhone =
				screen.width > screen.height && screen.shortestSide < 600;
		final int columns = landscapePhone ? 4 : 2;
		final int rows = 4 ~/ columns;
		final double cardHeight = math.min(
			(availW - (columns - 1) * _gap) / (columns * _ModeCard.aspect),
			(availH - (rows - 1) * _gap) / rows,
		).clamp(90.0, 210.0);
		Widget card(String label, String icon, String route) => _ModeCard(
					label: label,
					iconAsset: icon,
					height: cardHeight,
					onPressed: () => _openMode(route),
				);
		final List<Widget> cards = <Widget>[
			card(HomeStrings.startInsetPuzzle, _ModeCard.insetIcon, AppRoutes.insetPuzzleSetup),
			card(HomeStrings.startMultiPuzzle, _ModeCard.puzzleIcon, AppRoutes.puzzleSetup),
			card(HomeStrings.startMemoryGame, _ModeCard.memoryIcon, AppRoutes.memoryGameSetup),
			// 瀏覽器不支援 3D 時照樣顯示，進去後提示升級（見 CountingPage）
			card(HomeStrings.startCounting, _ModeCard.countingIcon, AppRoutes.countingSetup),
		];
		final Widget modeButtons = Column(
			mainAxisSize: MainAxisSize.min,
			children: <Widget>[
				for (int r = 0; r < rows; r++) ...<Widget>[
					if (r > 0) const SizedBox(height: _gap),
					Row(
						mainAxisSize: MainAxisSize.min,
						children: <Widget>[
							for (int c = 0; c < columns; c++) ...<Widget>[
								if (c > 0) const SizedBox(width: _gap),
								cards[r * columns + c],
							],
						],
					),
				],
			],
		);
		return Scaffold(
			backgroundColor: AppColors.cream,
			body: DecoratedBox(
				// 背景是 1:1 的房間插圖（牆角視角），依畫面比例裁切：橫向取中間偏下的
				// 橫條（窗戶、玩具櫃、地墊都看得到），直向取中間的直條。
				decoration: const BoxDecoration(
					image: DecorationImage(
						image: AssetImage("assets/images/ui/home_bg.webp"),
						fit: BoxFit.cover,
						alignment: Alignment(0, 0.2),
					),
				),
				child: SafeArea(
					child: Stack(
						children: <Widget>[
							// 右上：家長入口
							Positioned(
								top: 12,
								right: 12,
								child: TutorialShowcase(
									builder: (_) => Showcase.withWidget(
										key: _gearKey,
										targetShapeBorder: const CircleBorder(),
										container: TutorialBubble(
											text: HomeStrings.gearTutorial,
											onTap: _showcase.next,
										),
										child: gearButton,
									),
								),
							),
							// 中央：模式按鈕。教學氣泡高亮整排按鈕、文案不綁特定模式。
							Center(
								child: TutorialShowcase(
									builder: (_) => Showcase.withWidget(
										key: _startKey,
										targetBorderRadius:
												const BorderRadius.all(Radius.circular(_ModeCard.radius)),
										container: TutorialBubble(
											text: HomeStrings.startTutorial,
											onTap: _showcase.next,
										),
										child: modeButtons,
									),
								),
							),
							// 底部標題
							const Positioned(
								bottom: 16,
								left: 0,
								right: 0,
								child: Center(
									child: Text(
										HomeStrings.appTitle,
										style: TextStyle(
											fontSize: 22,
											color: AppColors.ink,
											fontWeight: FontWeight.bold,
											// 底下是淺色地墊，加一圈米白光暈確保看得清楚
											shadows: <Shadow>[
												Shadow(blurRadius: 6, color: AppColors.cream),
												Shadow(blurRadius: 12, color: AppColors.cream),
											],
										),
									),
								),
							),
							// 教學流程第一步：歡迎訊息純氣泡
							CenteredShowcaseBubble(
								showcaseKey: _welcomeKey,
								message: HomeStrings.welcomeMessage,
								// 點任意處：先請求全螢幕橫向（user gesture context 內），
								// 再推進到下一步教學。
								onTap: () {
									requestFullscreenLandscape();
									_showcase.next();
								},
							),
							// 教學第二步（僅 web 且非 standalone）：PWA 安裝引導純氣泡。
							// _pwaHint == null 時 _maybeStartTutorial 不會把這個 key
							// 加進 steps，CenteredShowcaseBubble 雖仍掛在 tree 上但不會
							// 被觸發；message 給空字串避免 build 期 layout 計算。
							CenteredShowcaseBubble(
								showcaseKey: _pwaHintKey,
								message: _pwaHint ?? "",
								onTap: _showcase.next,
							),
						],
					),
				),
			),
		);
	}

	/// 進入某個遊戲模式的設定頁：先在 user gesture 內請求全螢幕橫向。
	Future<void> _openMode(String routeName) async {
		await requestFullscreenLandscape();
		if (!mounted) return;
		unawaited(Navigator.of(context).pushNamed(routeName));
	}

	Future<void> _enterParent(BuildContext context) async {
		final NavigatorState navigator = Navigator.of(context);
		// 家長鎖數字問答暫時停用：直接進家長頁。長按齒輪 [gearLongPressSeconds]
		// 秒這層門檻已足夠擋住幼兒誤觸。未來若要恢復，取消下面兩行的註解、
		// 並移除 navigator 變數宣告下方的 `// ignore` 行即可。
		// final bool passed = await ParentalLockDialog.show(context);
		// if (!passed) return;
		await navigator.pushNamed(AppRoutes.parentHome);
	}
}

/// 首頁的遊戲模式卡片：上方圖示、下方名稱。
///
/// 點擊用 ElevatedButton 的 onPressed（瀏覽器 click 事件），因為進入模式時要
/// 請求全螢幕，pointerdown 不算 user gesture。
class _ModeCard extends StatelessWidget {
	const _ModeCard({
		required this.label,
		required this.iconAsset,
		required this.height,
		required this.onPressed,
	});

	static const String insetIcon = "assets/images/ui/mode_inset.png";
	static const String puzzleIcon = "assets/images/ui/mode_puzzle.png";
	static const String memoryIcon = "assets/images/ui/mode_memory.png";
	static const String countingIcon = "assets/images/ui/mode_counting.png";

	/// 卡片的寬高比（寬 / 高）
	static const double aspect = 1.3;

	/// 卡片圓角（教學高亮整排卡片時也用這個）
	static const double radius = 24;

	final String label;
	final String iconAsset;
	final double height;
	final VoidCallback onPressed;

	@override
	Widget build(BuildContext context) {
		final double iconSize = height * 0.62;
		return SizedBox(
			width: height * aspect,
			height: height,
			child: ElevatedButton(
				onPressed: ClickSound.wrap(context, onPressed),
				style: ElevatedButton.styleFrom(
					backgroundColor: Colors.white.withValues(alpha: 0.92),
					foregroundColor: AppColors.ink,
					overlayColor: AppColors.accent,
					padding: EdgeInsets.symmetric(vertical: height * 0.06),
					shape: RoundedRectangleBorder(
						borderRadius: BorderRadius.circular(radius),
						side: BorderSide(color: AppColors.ink.withValues(alpha: 0.12), width: 1.5),
					),
					elevation: 4,
					shadowColor: AppColors.ink.withValues(alpha: 0.4),
				),
				child: Column(
					mainAxisAlignment: MainAxisAlignment.center,
					children: <Widget>[
						Image.asset(iconAsset, width: iconSize, height: iconSize),
						SizedBox(height: height * 0.03),
						Text(
							label,
							style: TextStyle(
								fontSize: (height * 0.14).clamp(16.0, 26.0),
								fontWeight: FontWeight.bold,
							),
						),
					],
				),
			),
		);
	}
}
