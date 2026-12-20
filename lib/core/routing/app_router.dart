import "package:flutter/material.dart";

import "../../features/choice_game/domain/choice_question.dart";
import "../../features/choice_game/presentation/choice_game_page.dart";
import "../../features/choice_game/presentation/choice_game_setup_page.dart";
import "../../features/counting/presentation/counting_page.dart";
import "../../features/counting/presentation/counting_setup_page.dart";
import "../../features/home/presentation/home_page.dart";
import "../../features/inset_puzzle/presentation/inset_puzzle_page.dart";
import "../../features/inset_puzzle/presentation/inset_puzzle_setup_page.dart";
import "../../features/memory_game/presentation/memory_game_page.dart";
import "../../features/memory_game/presentation/memory_game_setup_page.dart";
import "../../features/parent/presentation/backup_page.dart";
import "../../features/parent/presentation/gallery_detail_page.dart";
import "../../features/parent/presentation/gallery_page.dart";
import "../../features/parent/presentation/image_crop_page.dart";
import "../../features/parent/presentation/parent_home_page.dart";
import "../../features/parent/presentation/sprites_detail_page.dart";
import "../../features/parent/presentation/sprites_page.dart";
import "../../features/parent/presentation/widgets/parent_theme.dart";
import "../../features/puzzle/presentation/puzzle_page.dart";
import "../../features/puzzle/presentation/puzzle_setup_page.dart";

/// App 路由名稱常數
class AppRoutes {
	AppRoutes._();

	static const String home = "/";
	static const String puzzleSetup = "/puzzle/setup";
	static const String puzzle = "/puzzle";
	static const String insetPuzzleSetup = "/inset-puzzle/setup";
	static const String insetPuzzle = "/inset-puzzle";
	static const String memoryGameSetup = "/memory/setup";
	static const String memoryGame = "/memory";
	static const String countingSetup = "/counting/setup";
	static const String counting = "/counting";
	static const String listenGameSetup = "/listen/setup";
	static const String listenGame = "/listen";
	static const String readGameSetup = "/read/setup";
	static const String readGame = "/read";
	static const String parentHome = "/parent";
	static const String parentGallery = "/parent/gallery";
	static const String parentGalleryDetail = "/parent/gallery/detail";
	static const String parentSettings = "/parent/settings";
	static const String parentImageCrop = "/parent/gallery/crop";
	static const String parentSprites = "/parent/sprites";
	static const String parentSpritesDetail = "/parent/sprites/detail";
	static const String parentBackup = "/parent/backup";
}

/// 路由表
class AppRouter {
	AppRouter._();

	static final Map<String, WidgetBuilder> routes = <String, WidgetBuilder>{
		AppRoutes.home: (BuildContext context) => const HomePage(),
		AppRoutes.puzzleSetup: (BuildContext context) => const PuzzleSetupPage(),
		AppRoutes.puzzle: (BuildContext context) => const PuzzlePage(),
		AppRoutes.parentHome: (BuildContext context) => const ParentTheme(child: ParentHomePage()),
		AppRoutes.parentGallery: (BuildContext context) => const ParentTheme(child: GalleryPage()),
		AppRoutes.parentGalleryDetail: (BuildContext context) =>
				const ParentTheme(child: GalleryDetailPage()),
		AppRoutes.parentImageCrop: (BuildContext context) => const ParentTheme(child: ImageCropPage()),
		AppRoutes.parentBackup: (BuildContext context) => const ParentTheme(child: BackupPage()),
		AppRoutes.insetPuzzleSetup: (BuildContext context) =>
				const InsetPuzzleSetupPage(),
		AppRoutes.insetPuzzle: (BuildContext context) => const InsetPuzzlePage(),
		AppRoutes.memoryGameSetup: (BuildContext context) =>
				const MemoryGameSetupPage(),
		AppRoutes.memoryGame: (BuildContext context) => const MemoryGamePage(),
		AppRoutes.countingSetup: (BuildContext context) => const CountingSetupPage(),
		AppRoutes.counting: (BuildContext context) => const CountingPage(),
		AppRoutes.listenGameSetup: (BuildContext context) =>
				const ChoiceGameSetupPage(kind: ChoiceGameKind.listen),
		AppRoutes.listenGame: (BuildContext context) => const ChoiceGamePage(kind: ChoiceGameKind.listen),
		AppRoutes.readGameSetup: (BuildContext context) =>
				const ChoiceGameSetupPage(kind: ChoiceGameKind.read),
		AppRoutes.readGame: (BuildContext context) => const ChoiceGamePage(kind: ChoiceGameKind.read),
		AppRoutes.parentSprites: (BuildContext context) => const ParentTheme(child: SpritesPage()),
		AppRoutes.parentSpritesDetail: (BuildContext context) =>
				const ParentTheme(child: SpritesDetailPage()),
	};

	/// 未知路由 fallback
	static Route<dynamic> onUnknownRoute(RouteSettings settings) {
		return MaterialPageRoute<void>(
			settings: settings,
			builder: (BuildContext context) => Scaffold(
				appBar: AppBar(title: const Text("找不到頁面")),
				body: Center(child: Text("未知路由：${settings.name}")),
			),
		);
	}
}
