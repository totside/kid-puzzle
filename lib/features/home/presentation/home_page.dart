import "dart:async";
import "dart:math" as math;

import "package:flutter/material.dart";
import "package:provider/provider.dart";
import "package:showcaseview/showcaseview.dart";

import "../../../core/analytics/analytics_service.dart";
import "../../../core/constants/app_colors.dart";
import "../../../core/constants/asset_paths.dart";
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

	/// 首頁左下角的吉祥物（tools/build_art.py 產生，已裁到外框）
	static const String _mascotAsset = "assets/images/ui/mascot_home.png";

	/// 首頁背景（1:1 房間插圖）
	static const String _backgroundAsset = "assets/images/ui/home_bg.webp";

	/// 首頁的所有圖片：web/index.html 也有對應的 preload，改這裡要一起改
	static const List<String> _homeImages = <String>[
		_backgroundAsset,
		_mascotAsset,
		_ModeCard.insetIcon,
		_ModeCard.puzzleIcon,
		_ModeCard.memoryIcon,
		_ModeCard.countingIcon,
		AssetPaths.modeListenIcon,
		AssetPaths.modeReadIcon,
	];

	/// 首頁圖片是否已預先解碼（只在第一次進首頁時做）
	static bool _imagesPrecached = false;

	/// 吉祥物圖的寬高比（334 × 480）
	static const double _mascotAspect = 334 / 480;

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
		if (!_imagesPrecached) {
			_imagesPrecached = true;
			unawaited(_precacheHomeImages());
		}
	}

	/// 首頁圖片全部解碼好才通知網頁版的載入畫面淡出，免得淡出後圖片才一張張冒出來。
	/// 最多等 5 秒（index.html 另有自己的逾時保護）。
	Future<void> _precacheHomeImages() async {
		try {
			await Future.wait(<Future<void>>[
				for (final String path in _homeImages) precacheImage(AssetImage(path), context),
			]).timeout(const Duration(seconds: 5));
		} catch (_) {}
		dispatchHomeReadyEvent();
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
		// 模式卡片：直向 2 欄 × 3 列、橫向 3 欄 × 2 列。卡片大小同時受寬、高限制：
		// 上下留給齒輪與標題、左右留邊。
		final Size screen = MediaQuery.sizeOf(context);
		final EdgeInsets safe = MediaQuery.paddingOf(context);
		final bool portrait = screen.height > screen.width;
		final int columns = portrait ? 2 : 3;
		final int rows = portrait ? 3 : 2;
		final bool landscapePhone = !portrait && screen.shortestSide < 600;
		// 左下角的吉祥物
		final double mascotHeight = landscapePhone
				? (screen.height * 0.42).clamp(110.0, 200.0)
				: (screen.shortestSide * 0.3).clamp(120.0, 240.0);
		final double mascotWidth = mascotHeight * _mascotAspect;
		final _MascotPlacement placement = _MascotPlacement.compute(
			screen: screen,
			safe: safe,
			mascotHeight: mascotHeight,
			preferredU: landscapePhone ? 0.12 : 0.15,
			// 直向時卡片下方空間有限，盡量站在地毯靠下的地方，免得被卡片擋住
			rugDepth: portrait ? 0.8 : 0.35,
		);
		final double gap = landscapePhone ? 14 : _gap;
		final double contentWidth = screen.width - safe.horizontal;
		final double mascotRight = placement.left + mascotWidth - safe.left + 8;
		// 直向時卡片排在吉祥物上方（三列卡片會一路排到地毯，壓到吉祥物）：
		// 卡片區的下緣留到吉祥物頭頂（SafeArea 內、從下方算起）
		final double portraitBottom = portrait
				? math.max(_topBottomReserve / 2, screen.height - safe.bottom - placement.top + 8)
				: 0;
		final double availH = portrait
				? screen.height - safe.vertical - _topBottomReserve / 2 - portraitBottom
				: screen.height - safe.vertical - _topBottomReserve;
		double cardHeightFor(double availW) => math.min(
			(availW - (columns - 1) * gap) / (columns * _ModeCard.aspect),
			(availH - (rows - 1) * gap) / rows,
		).clamp(80.0, 210.0);
		double cardHeight = cardHeightFor(contentWidth - 2 * _sideMargin);
		double cardsWidth = columns * cardHeight * _ModeCard.aspect + (columns - 1) * gap;
		// 卡片區整個畫面置中；橫向時若會壓到吉祥物，就往右推到剛好避開（SafeArea 內的座標）。
		// 推到右邊仍放不下時，縮小卡片到吉祥物右邊的空間放得下為止。
		double leftReserve = 0;
		if (!portrait) {
			leftReserve = math.max(0, 2 * mascotRight + cardsWidth - contentWidth);
			if (mascotRight + cardsWidth > contentWidth - _sideMargin) {
				cardHeight = cardHeightFor(contentWidth - mascotRight - _sideMargin);
				cardsWidth = columns * cardHeight * _ModeCard.aspect + (columns - 1) * gap;
				leftReserve = math.max(0, 2 * mascotRight + cardsWidth - contentWidth);
			}
		}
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
			card(HomeStrings.startListen, AssetPaths.modeListenIcon, AppRoutes.listenGameSetup),
			card(HomeStrings.startRead, AssetPaths.modeReadIcon, AppRoutes.readGameSetup),
		];
		final Widget modeButtons = Column(
			mainAxisSize: MainAxisSize.min,
			children: <Widget>[
				for (int r = 0; r < rows; r++) ...<Widget>[
					if (r > 0) SizedBox(height: gap),
					Row(
						mainAxisSize: MainAxisSize.min,
						children: <Widget>[
							for (int c = 0; c < columns; c++) ...<Widget>[
								if (c > 0) SizedBox(width: gap),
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
				// 垂直位置由 _MascotPlacement 決定：橫向時必要時往下裁，讓吉祥物的腳踩得到地毯。
				decoration: BoxDecoration(
					image: DecorationImage(
						image: const AssetImage(_backgroundAsset),
						fit: BoxFit.cover,
						alignment: Alignment(0, placement.backgroundAlignY),
					),
				),
				child: Stack(
					children: <Widget>[
						// 左下：吉祥物站在地毯上，開心地往右上看著模式卡片（純裝飾，不接收點擊）。
						// 位置以整個畫面為座標（跟背景圖一致），不在 SafeArea 裡。
						Positioned(
							left: placement.left,
							top: placement.top,
							child: IgnorePointer(
								child: Image.asset(
									_mascotAsset,
									height: mascotHeight,
									width: mascotWidth,
									excludeFromSemantics: true,
								),
							),
						),
						SafeArea(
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
									// 橫向時置中於吉祥物右邊的區域，直向時置中於吉祥物上方的區域。
									Positioned.fill(
										left: leftReserve,
										top: portrait ? _topBottomReserve / 2 : 0,
										bottom: portraitBottom,
										child: Center(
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
					],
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

	static const String insetIcon = AssetPaths.modeInsetIcon;
	static const String puzzleIcon = AssetPaths.modePuzzleIcon;
	static const String memoryIcon = AssetPaths.modeMemoryIcon;
	static const String countingIcon = AssetPaths.modeCountingIcon;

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

/// 吉祥物的位置與背景圖的垂直裁切：讓吉祥物的腳踩在背景插圖的地毯上，且整隻都在畫面內。
///
/// 背景是 1:1 的插圖，以 `BoxFit.cover` 鋪滿畫面（邊長 = 畫面長邊）；地毯的範圍用插圖上的
/// 比例座標描述（u 往右、v 往下，0～1）。座標都以整個畫面為準（不扣 SafeArea）。
class _MascotPlacement {
	const _MascotPlacement({required this.left, required this.top, required this.backgroundAlignY});

	final double left;
	final double top;

	/// 背景圖的 `Alignment.y`：橫向時決定裁切的上下位置
	final double backgroundAlignY;

	/// 背景平常的垂直位置（中間偏下，窗戶、玩具櫃、地毯都看得到）；腳踩不到地毯時才再往下
	static const double _defaultAlignY = 0.2;

	/// 吉祥物圖上的「腳底中心」（比例座標；圖的最下方是影子）
	static const double _footX = 0.49;
	static const double _footY = 0.93;

	static _MascotPlacement compute({
		required Size screen,
		required EdgeInsets safe,
		required double mascotHeight,
		required double preferredU,
		required double rugDepth,
	}) {
		final double w = screen.width;
		final double h = screen.height;
		final double side = math.max(w, h);
		final double mascotWidth = mascotHeight * _HomePageState._mascotAspect;
		// 水平方向置中裁切（直向時左右會被裁掉）
		final double hOffset = (side - w) / 2;
		// 腳的位置：盡量靠左，但整隻要在畫面（與左側安全區）內
		final double minU = (hOffset + safe.left + 4 + _footX * mascotWidth) / side;
		final double u = math.max(preferredU, minU).clamp(0.0, 0.5);
		final ({double top, double bottom}) rug = _rugSpan(u);
		// rugDepth：站在地毯上下範圍的哪個位置（0 = 上緣、1 = 下緣）。橫向站偏上，
		// 需要往下裁的量比較少；直向站偏下，離卡片遠一點
		final double v = rug.top + (rug.bottom - rug.top) * rugDepth;

		double alignY = _defaultAlignY;
		double vOffset = 0;
		if (side > h) {
			// 橫向：腳要落在畫面內，且腳下的影子不超出畫面底
			final double bottomLimit = h - safe.bottom - 2;
			final double needed = v * side + (1 - _footY) * mascotHeight - bottomLimit;
			alignY = (2 * needed / (side - h) - 1).clamp(_defaultAlignY, 1.0);
			vOffset = (side - h) * (alignY + 1) / 2;
		}
		final double footScreenY = v * side - vOffset;
		final double top = math.min(
			footScreenY - _footY * mascotHeight,
			h - safe.bottom - mascotHeight,
		);
		final double left = u * side - hOffset - _footX * mascotWidth;
		return _MascotPlacement(left: left, top: top, backgroundAlignY: alignY);
	}

	/// 背景插圖上，地毯在 u 這條垂直線上的上下範圍（依插圖目測的折線近似）。
	/// 地毯左角約在 (0.07, 0.82)，上緣往右上升到 (0.20, 0.725) 後大致水平，
	/// 下緣往右下到 (0.40, 0.99)。
	static ({double top, double bottom}) _rugSpan(double u) {
		final double t = ((u - 0.07) / 0.13).clamp(0.0, 1.0);
		final double b = ((u - 0.07) / 0.33).clamp(0.0, 1.0);
		return (top: 0.82 - 0.095 * t, bottom: 0.82 + 0.17 * b);
	}
}
