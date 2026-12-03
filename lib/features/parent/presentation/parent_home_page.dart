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
import "../../counting/domain/counting_round.dart";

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
	CountingAnswerMode _countingAnswerMode = CountingAnswerMode.autoComplete;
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
			_countingAnswerMode = repo.countingAnswerMode;
		});
	}

	@override
	Widget build(BuildContext context) {
		return Scaffold(
			appBar: AppBar(
				title: const Text(ParentStrings.homeTitle),
				backgroundColor: AppColors.primary,
				foregroundColor: Colors.white,
			),
			body: Center(
				// 限制內容寬度避免在桌機 / 平板橫向過寬、視覺配對失焦。
				child: ConstrainedBox(
					constraints: const BoxConstraints(maxWidth: 480),
					child: ListView(
						padding: const EdgeInsets.symmetric(vertical: 8),
						children: <Widget>[
							// Android 有新版時，最上方顯示更新提示卡
							const _UpdateCard(),
							_SectionTitle(text: ParentStrings.sectionContent),
							ListTile(
								leading: const Icon(Icons.category_outlined),
								title: const Text(ParentStrings.sprites),
								subtitle: const Text(ParentStrings.spritesSubtitle),
								trailing: const Icon(Icons.chevron_right),
								onTap: ClickSound.wrap(
									context,
									() => Navigator.of(context).pushNamed(AppRoutes.parentSprites),
								),
							),
							ListTile(
								leading: const Icon(Icons.collections),
								title: const Text(ParentStrings.gallery),
								subtitle: const Text(ParentStrings.gallerySubtitle),
								trailing: const Icon(Icons.chevron_right),
								onTap: ClickSound.wrap(
									context,
									() => Navigator.of(context).pushNamed(AppRoutes.parentGallery),
								),
							),
							SwitchListTile(
								secondary: const Icon(Icons.escalator_warning),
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
							// 練習數數：點完全部自動過關，或點完再從幾個數字裡選答案
							SwitchListTile(
								secondary: const Icon(Icons.pin_outlined),
								title: const Text(CountingStrings.answerModeChoose),
								subtitle: const Text(CountingStrings.answerModeSubtitle),
								value: _countingAnswerMode == CountingAnswerMode.chooseNumber,
								onChanged: (bool v) {
									final CountingAnswerMode m = v ? CountingAnswerMode.chooseNumber : CountingAnswerMode.autoComplete;
									setState(() => _countingAnswerMode = m);
									context.read<SettingsRepository>().setCountingAnswerMode(m);
								},
							),
							const Divider(),
							_SectionTitle(text: ParentStrings.sectionSystem),
							SwitchListTile(
								secondary: const Icon(Icons.volume_up),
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
								secondary: const Icon(Icons.record_voice_over),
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
								leading: const Icon(Icons.save_alt),
								title: const Text(ParentStrings.backup),
								subtitle: const Text(ParentStrings.backupSubtitle),
								trailing: const Icon(Icons.chevron_right),
								onTap: ClickSound.wrap(
									context,
									() => Navigator.of(context).pushNamed(AppRoutes.parentBackup),
								),
							),
							ListTile(
								leading: const Icon(Icons.school_outlined),
								title: const Text(ParentStrings.resetTutorial),
								subtitle: const Text(ParentStrings.resetTutorialSubtitle),
								onTap: ClickSound.wrap(context, _resetTutorials),
							),
							ListTile(
								leading: const Icon(Icons.coffee),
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
/// 「下載新版」用外部瀏覽器開 GitHub 上最新 Release 的 APK，
/// 不在 App 內下載安裝（也就不需要 REQUEST_INSTALL_PACKAGES 權限）。
class _UpdateCard extends StatelessWidget {
	const _UpdateCard();

	@override
	Widget build(BuildContext context) {
		final UpdateChecker checker = context.watch<UpdateChecker>();
		final String? latest = checker.latestVersion;
		final String? current = checker.currentVersion;
		if (latest == null || current == null) return const SizedBox.shrink();
		return Card(
			margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
			color: AppColors.primary.withValues(alpha: 0.08),
			shape: RoundedRectangleBorder(
				borderRadius: BorderRadius.circular(12),
				side: const BorderSide(color: AppColors.primary),
			),
			child: Padding(
				padding: const EdgeInsets.all(16),
				child: Column(
					crossAxisAlignment: CrossAxisAlignment.start,
					children: <Widget>[
						Row(
							children: <Widget>[
								const Icon(Icons.system_update, color: AppColors.primary),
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
						const SizedBox(height: 12),
						Align(
							alignment: Alignment.centerRight,
							child: FilledButton.icon(
								style: FilledButton.styleFrom(
									backgroundColor: AppColors.primary,
									foregroundColor: Colors.white,
								),
								icon: const Icon(Icons.download),
								label: const Text(ParentStrings.updateDownload),
								onPressed: ClickSound.wrap(context, () async {
									unawaited(AnalyticsService.instance.logUpdateDownloadTap(
										latestVersion: latest,
										currentVersion: current,
									));
									final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
									final UpdateDownloadResult result =
											await UpdateChecker.instance.startDownload();
									messenger.showSnackBar(SnackBar(
										content: Text(switch (result) {
											UpdateDownloadResult.started => ParentStrings.updateDownloadStarted,
											UpdateDownloadResult.alreadyRunning => ParentStrings.updateDownloadRunning,
											UpdateDownloadResult.browser => ParentStrings.updateDownloadBrowser,
											UpdateDownloadResult.failed => ParentStrings.updateDownloadFailed,
										}),
										duration: const Duration(seconds: 5),
									));
								}),
							),
						),
					],
				),
			),
		);
	}
}

class _SectionTitle extends StatelessWidget {
	const _SectionTitle({required this.text});

	final String text;

	@override
	Widget build(BuildContext context) {
		return Padding(
			padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
			child: Text(
				text,
				style: const TextStyle(
					fontSize: 14,
					fontWeight: FontWeight.bold,
					color: AppColors.primary,
				),
			),
		);
	}
}
