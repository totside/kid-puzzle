import "dart:async";

import "package:flutter/material.dart";
import "package:provider/provider.dart";

import "../../../core/analytics/analytics_service.dart";
import "../../../core/audio/audio_service.dart";
import "../../../core/audio/voice_service.dart";
import "../../../core/constants/app_colors.dart";
import "../../../core/constants/ui_strings.dart";
import "../../../core/routing/app_router.dart";
import "../../../core/sprites/sprite_registry.dart";
import "../../../core/storage/settings_repository.dart";
import "../../../core/system/interop.dart";
import "../../../core/update/update_checker.dart";
import "../../../shared/widgets/click_sound.dart";
import "widgets/parent_theme.dart";

/// 家長區首頁：音效 / 語音 開關，以及圖庫入口（M8 之後）。
///
/// 必須先通過 [ParentalLockDialog] 才能進來；本頁不再加鎖。
class ParentHomePage extends StatefulWidget {
	const ParentHomePage({super.key});

	@override
	State<ParentHomePage> createState() => _ParentHomePageState();
}

class _ParentHomePageState extends State<ParentHomePage> {
	bool _audioEnabled = true;
	bool _voiceEnabled = true;
	bool _bigKidMode = false;
	bool _loaded = false;

	@override
	void didChangeDependencies() {
		super.didChangeDependencies();
		if (_loaded) return;
		_loaded = true;
		final SettingsRepository repo = context.read<SettingsRepository>();
		setState(() {
			_audioEnabled = repo.audioEnabled;
			_voiceEnabled = repo.voiceEnabled;
			_bigKidMode = repo.bigKidMode;
		});
	}

	@override
	Widget build(BuildContext context) {
		return Scaffold(
			appBar: AppBar(
				title: const Text(ParentStrings.homeTitle),
			),
			body: Center(
				// 限制內容寬度避免在桌機 / 平板橫向過寬、視覺配對失焦。
				child: ConstrainedBox(
					constraints: const BoxConstraints(maxWidth: 520),
					child: ListView(
						padding: const EdgeInsets.only(bottom: 24),
						children: <Widget>[
							// Android 有新版時，最上方顯示更新提示卡
							const _UpdateCard(),
							ParentSection(
								title: ParentStrings.sectionContent,
								children: <Widget>[
									ListTile(
										leading: const ParentIcon(Icons.category_outlined, tint: ParentTint.grass),
										title: const Text(ParentStrings.sprites),
										subtitle: const Text(ParentStrings.spritesSubtitle),
										trailing: const Icon(Icons.chevron_right),
										onTap: ClickSound.wrap(
											context,
											() => Navigator.of(context).pushNamed(AppRoutes.parentSprites),
										),
									),
									ListTile(
										leading: const ParentIcon(Icons.collections, tint: ParentTint.sky),
										title: const Text(ParentStrings.gallery),
										subtitle: const Text(ParentStrings.gallerySubtitle),
										trailing: const Icon(Icons.chevron_right),
										onTap: ClickSound.wrap(
											context,
											() => Navigator.of(context).pushNamed(AppRoutes.parentGallery),
										),
									),
									SwitchListTile(
										secondary: const ParentIcon(Icons.escalator_warning, tint: ParentTint.lavender),
										title: const Text(ParentStrings.bigKidMode),
										subtitle: const Text(ParentStrings.bigKidModeSubtitle),
										value: _bigKidMode,
										onChanged: (bool v) {
											setState(() => _bigKidMode = v);
											context.read<SettingsRepository>().setBigKidMode(v);
											unawaited(AnalyticsService.instance
													.setUserProperty("big_kid_mode", AnalyticsService.flag(v)));
											AnalyticsService.instance
													.logBigKidModeToggled(enabled: v);
										},
									),
								],
							),
							ParentSection(
								title: ParentStrings.sectionSystem,
								children: <Widget>[
									SwitchListTile(
										secondary: const ParentIcon(Icons.volume_up, tint: ParentTint.honey),
										title: const Text(ParentStrings.audio),
										subtitle: const Text(ParentStrings.audioSubtitle),
										value: _audioEnabled,
										onChanged: (bool v) {
											setState(() => _audioEnabled = v);
											context.read<AudioService>().enabled = v;
											context.read<SettingsRepository>().setAudioEnabled(v);
											unawaited(AnalyticsService.instance
													.setUserProperty("audio_enabled", AnalyticsService.flag(v)));
										},
									),
									SwitchListTile(
										secondary: const ParentIcon(Icons.record_voice_over, tint: ParentTint.rose),
										title: const Text(ParentStrings.voice),
										subtitle: const Text(ParentStrings.voiceSubtitle),
										value: _voiceEnabled,
										onChanged: (bool v) {
											setState(() => _voiceEnabled = v);
											context.read<VoiceService>().enabled = v;
											context.read<SpriteRegistry>().voiceEnabled = v;
											context.read<SettingsRepository>().setVoiceEnabled(v);
											unawaited(AnalyticsService.instance
													.setUserProperty("voice_enabled", AnalyticsService.flag(v)));
										},
									),
									ListTile(
										leading: const ParentIcon(Icons.save_alt, tint: ParentTint.sky),
										title: const Text(ParentStrings.backup),
										subtitle: const Text(ParentStrings.backupSubtitle),
										trailing: const Icon(Icons.chevron_right),
										onTap: ClickSound.wrap(
											context,
											() => Navigator.of(context).pushNamed(AppRoutes.parentBackup),
										),
									),
									ListTile(
										leading: const ParentIcon(Icons.school_outlined, tint: ParentTint.grass),
										title: const Text(ParentStrings.resetTutorial),
										subtitle: const Text(ParentStrings.resetTutorialSubtitle),
										onTap: ClickSound.wrap(context, _resetTutorials),
									),
								],
							),
							ParentSection(
								children: <Widget>[
									ListTile(
										leading: const ParentIcon(Icons.menu_book_rounded, tint: ParentTint.lavender),
										title: const Text(ParentStrings.guide),
										subtitle: const Text(ParentStrings.guideSubtitle),
										trailing: const Icon(Icons.open_in_new),
										onTap: ClickSound.wrap(
											context,
											() {
												AnalyticsService.instance.logGuideOpened();
												openExternalUrl(ParentStrings.guideUrl);
											},
										),
									),
									ListTile(
										leading: const ParentIcon(Icons.coffee, tint: ParentTint.honey),
										title: const Text(ParentStrings.tipJar),
										subtitle: const Text(ParentStrings.tipJarSubtitle),
										trailing: const Icon(Icons.open_in_new),
										onTap: ClickSound.wrap(
											context,
											() {
												AnalyticsService.instance.logTipJarOpened();
												openExternalUrl(ParentStrings.tipJarUrl);
											},
										),
									),
								],
							),
						],
					),
				),
			),
		);
	}

	Future<void> _resetTutorials() async {
		final bool? confirmed = await showDialog<bool>(
			context: context,
			builder: (BuildContext ctx) => AlertDialog(
				title: const Text(ParentStrings.resetTutorialConfirmTitle),
				content: const Text(ParentStrings.resetTutorialConfirmBody),
				actions: <Widget>[
					TextButton(
						onPressed: ClickSound.wrap(
							ctx,
							() => Navigator.of(ctx).pop(false),
						),
						child: const Text(ParentStrings.resetTutorialConfirmCancel),
					),
					TextButton(
						onPressed: ClickSound.wrap(
							ctx,
							() => Navigator.of(ctx).pop(true),
						),
						child: const Text(ParentStrings.resetTutorialConfirmOk),
					),
				],
			),
		);
		if (confirmed != true) return;
		if (!mounted) return;
		unawaited(AnalyticsService.instance.logResetTutorials());
		final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
		await context.read<SettingsRepository>().resetAllTutorials();
		if (!mounted) return;
		messenger.showSnackBar(
			const SnackBar(
				content: Text(ParentStrings.resetTutorialDone),
				duration: Duration(seconds: 2),
			),
		);
	}
}

/// 更新提示卡（Android 限定）：沒有新版時不佔空間。
///
/// 「下載新版」交給系統 DownloadManager 下載（見 UpdateDownloader.kt），卡片顯示進度；
/// 下載完成後按鈕變成「安裝新版」。在這頁按下載、下載完時還停在這頁的話，直接開啟安裝畫面。
class _UpdateCard extends StatefulWidget {
	const _UpdateCard();

	@override
	State<_UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<_UpdateCard> {
	/// 在這頁按了「下載新版」、還沒自動開過安裝畫面
	bool _autoInstall = false;
	UpdateDownloadState _lastState = UpdateDownloadState.none;
	late final AppLifecycleListener _lifecycle;

	@override
	void initState() {
		super.initState();
		_lastState = UpdateChecker.instance.downloadState;
		UpdateChecker.instance.addListener(_onCheckerChanged);
		// 從通知列 / 安裝畫面回來時重新查一次（下載可能已經完成，或檔案被刪了）
		_lifecycle = AppLifecycleListener(
			onResume: () => unawaited(UpdateChecker.instance.refreshDownloadStatus()),
		);
		unawaited(UpdateChecker.instance.refreshDownloadStatus());
	}

	@override
	void dispose() {
		UpdateChecker.instance.removeListener(_onCheckerChanged);
		_lifecycle.dispose();
		super.dispose();
	}

	void _onCheckerChanged() {
		final UpdateDownloadState state = UpdateChecker.instance.downloadState;
		final bool finished = _lastState == UpdateDownloadState.running &&
				state == UpdateDownloadState.done;
		_lastState = state;
		if (state != UpdateDownloadState.running && state != UpdateDownloadState.done) {
			_autoInstall = false;
		}
		if (!finished || !_autoInstall || !mounted) return;
		_autoInstall = false;
		// 家長已經離開這頁（例如進了子頁面）或 App 在背景時不自動開，等家長自己按「安裝新版」
		final bool onTop = ModalRoute.of(context)?.isCurrent ?? false;
		final bool foreground =
				WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
		if (onTop && foreground) unawaited(_install());
	}

	Future<void> _download(String latest, String current) async {
		unawaited(AnalyticsService.instance.logUpdateDownloadTap(
			latestVersion: latest,
			currentVersion: current,
		));
		final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
		final UpdateDownloadResult result = await UpdateChecker.instance.startDownload();
		if (result == UpdateDownloadResult.started ||
				result == UpdateDownloadResult.alreadyRunning) {
			_autoInstall = true;
		}
		messenger.showSnackBar(SnackBar(
			content: Text(switch (result) {
				UpdateDownloadResult.started => ParentStrings.updateDownloadStarted,
				UpdateDownloadResult.alreadyRunning => ParentStrings.updateDownloadRunning,
				UpdateDownloadResult.browser => ParentStrings.updateDownloadBrowser,
				UpdateDownloadResult.failed => ParentStrings.updateDownloadFailed,
			}),
			duration: const Duration(seconds: 5),
		));
	}

	Future<void> _install() async {
		final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
		final UpdateInstallResult result = await UpdateChecker.instance.install();
		if (result == UpdateInstallResult.opened) return;
		messenger.showSnackBar(SnackBar(
			content: Text(result == UpdateInstallResult.missing
					? ParentStrings.updateInstallMissing
					: ParentStrings.updateInstallFailed),
			duration: const Duration(seconds: 5),
		));
	}

	@override
	Widget build(BuildContext context) {
		final UpdateChecker checker = context.watch<UpdateChecker>();
		final String? latest = checker.latestVersion;
		final String? current = checker.currentVersion;
		if (latest == null || current == null) return const SizedBox.shrink();
		final UpdateDownloadState state = checker.downloadState;
		final double? progress = checker.downloadProgress;
		return Card(
			margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
			color: ParentTint.honey.background,
			shape: RoundedRectangleBorder(
				borderRadius: BorderRadius.circular(20),
				side: BorderSide(color: AppColors.honey.withValues(alpha: 0.6)),
			),
			child: Padding(
				padding: const EdgeInsets.all(16),
				child: Column(
					crossAxisAlignment: CrossAxisAlignment.start,
					children: <Widget>[
						Row(
							children: <Widget>[
								const ParentIcon(Icons.system_update),
								const SizedBox(width: 12),
								Expanded(
									child: Text(
										ParentStrings.updateAvailable(latest, current),
										style: const TextStyle(
											fontSize: 16,
											fontWeight: FontWeight.bold,
										),
									),
								),
							],
						),
						const SizedBox(height: 8),
						const Text(ParentStrings.updateHint),
						if (state == UpdateDownloadState.failed) ...<Widget>[
							const SizedBox(height: 8),
							Text(
								ParentStrings.updateDownloadError,
								style: TextStyle(color: Theme.of(context).colorScheme.error),
							),
						],
						if (state == UpdateDownloadState.running) ...<Widget>[
							const SizedBox(height: 12),
							LinearProgressIndicator(
								value: progress,
								color: AppColors.honeyDeep,
								backgroundColor: AppColors.honey.withValues(alpha: 0.25),
								borderRadius: BorderRadius.circular(4),
							),
						],
						const SizedBox(height: 12),
						Align(
							alignment: Alignment.centerRight,
							child: switch (state) {
								UpdateDownloadState.running => FilledButton.icon(
									icon: const Icon(Icons.downloading),
									label: Text(progress == null
											? ParentStrings.updateDownloading
											: ParentStrings.updateDownloadingPercent((progress * 100).floor())),
									onPressed: null,
								),
								UpdateDownloadState.done => FilledButton.icon(
									icon: const Icon(Icons.install_mobile),
									label: const Text(ParentStrings.updateInstall),
									onPressed: ClickSound.wrap(context, _install),
								),
								_ => FilledButton.icon(
									icon: const Icon(Icons.download),
									label: const Text(ParentStrings.updateDownload),
									onPressed: ClickSound.wrap(context, () => _download(latest, current)),
								),
							},
						),
					],
				),
			),
		);
	}
}
