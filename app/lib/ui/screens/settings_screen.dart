import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/app_scope.dart';
import '../../app/version.dart';
import '../../data/favorites_store.dart';
import '../../data/settings_store.dart';
import '../../engine/recipe.dart';
import '../../engine/styles/styles.dart' as registry;
import '../../l10n/app_localizations.dart';
import '../../platform/favorites_backup_files.dart';
import '../config.dart';
import '../theme/tokens.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
import '../widgets/rotation_entry.dart';
import 'detail_screen.dart';
import 'rotation_screen.dart';

/// Opens a link outside the app. Replaced in tests.
Future<bool> Function(Uri uri) openExternalLink = (uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

Future<void> _save(
  BuildContext context,
  AppSettings Function(AppSettings) change,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = AppL10n.of(context).storageReadOnly;
  try {
    await AppScope.of(context).settings.update(change);
  } on Object {
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}

String _languageName(AppL10n l10n, AppLanguage language) => switch (language) {
  AppLanguage.system => l10n.languageSystem,
  AppLanguage.es => l10n.languageSpanish,
  AppLanguage.en => l10n.languageEnglish,
};

@pragma('vm:entry-point')
Route<void> _settingsRoute(BuildContext context, Object? arguments) =>
    fadeRoute((_) => const SettingsScreen());

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  static void open(BuildContext context) =>
      Navigator.of(context).restorablePush<void>(_settingsRoute);

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _files = FavoritesBackupFiles();

  /// One picker at a time: a second tap while the system's is open (or the
  /// copy is being read) does nothing.
  var _backupBusy = false;

  @override
  void initState() {
    super.initState();
    // Android may recreate the app while the system's file picker is open.
    // The answer of the picker then arrives here, not in the tap that asked.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_recoverLostSelection());
    });
  }

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      // The summary of an import can take a few sentences to read.
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 7)),
      );
  }

  String _fileError(AppL10n l10n, FavoritesBackupFileError code, bool saving) =>
      switch (code) {
        FavoritesBackupFileError.tooLarge =>
          saving ? l10n.backupExportTooLarge : l10n.backupTooLarge,
        FavoritesBackupFileError.notText => l10n.backupInvalid,
        FavoritesBackupFileError.busy ||
        FavoritesBackupFileError.unavailable => l10n.backupPickerUnavailable,
        FavoritesBackupFileError.io =>
          saving ? l10n.backupSaveFailed : l10n.backupReadFailed,
      };

  String _importSummary(AppL10n l10n, FavoritesImportResult result) {
    if (result.added == 0 &&
        result.alreadyPresent == 0 &&
        result.preservedUnreadable == 0) {
      return l10n.backupImportEmpty;
    }
    return [
      if (result.added > 0) l10n.backupImportAdded(result.added),
      if (result.alreadyPresent > 0)
        l10n.backupImportDuplicates(result.alreadyPresent),
      if (result.preservedUnreadable > 0)
        l10n.backupImportNewer(result.preservedUnreadable),
    ].join(' ');
  }

  /// Imports the text of a backup and returns the summary. The store calls
  /// `onImported` itself, so the review service stays quiet for this session
  /// without a second call from here.
  Future<String> _importText(
    String json,
    FavoritesStore favorites,
    AppL10n l10n,
  ) async {
    try {
      return _importSummary(l10n, await favorites.importJson(json));
    } on FavoritesImportException {
      return l10n.backupInvalid;
    } on Object {
      return l10n.favoriteUpdateFailed;
    }
  }

  Future<void> _export() async {
    if (_backupBusy) return;
    final l10n = AppL10n.of(context);
    final favorites = AppScope.of(context).favorites;
    if (!favorites.hasExportableFavorites) return;
    setState(() => _backupBusy = true);
    String? message;
    try {
      // false never comes back: the picker either saves (true), is closed
      // (null, silent) or throws.
      if (await _files.save(
            favorites.exportJson(),
            baseName: l10n.backupFileBaseName,
          ) ??
          false) {
        message = l10n.backupSaved;
      }
    } on FavoritesBackupFileException catch (error) {
      message = _fileError(l10n, error.code, true);
    } on Object {
      message = l10n.backupSaveFailed;
    }
    if (!mounted) return;
    setState(() => _backupBusy = false);
    if (message != null) _say(message);
  }

  Future<void> _import() async {
    if (_backupBusy) return;
    final l10n = AppL10n.of(context);
    final favorites = AppScope.of(context).favorites;
    setState(() => _backupBusy = true);
    String? message;
    try {
      final json = await _files.open();
      if (json != null) message = await _importText(json, favorites, l10n);
    } on FavoritesBackupFileException catch (error) {
      message = _fileError(l10n, error.code, false);
    } on Object {
      message = l10n.backupReadFailed;
    }
    if (!mounted) return;
    setState(() => _backupBusy = false);
    if (message != null) _say(message);
  }

  Future<void> _recoverLostSelection() async {
    if (_backupBusy) return;
    final l10n = AppL10n.of(context);
    final favorites = AppScope.of(context).favorites;
    setState(() => _backupBusy = true);
    String? message;
    try {
      switch (await _files.recoverLostSelection()) {
        case RecoveredFavoritesBackupOpen(:final json):
          message = await _importText(json, favorites, l10n);
        case RecoveredFavoritesBackupSave():
          message = l10n.backupSaved;
        case null:
          break;
      }
    } on FavoritesBackupFileException catch (error) {
      if (error.code != FavoritesBackupFileError.unavailable) {
        message = _fileError(l10n, error.code, false);
      }
    } on Object {
      message = l10n.backupReadFailed;
    }
    if (!mounted) return;
    setState(() => _backupBusy = false);
    if (message != null) _say(message);
  }

  Future<void> _openRecipe() async {
    final recipe = await showDialog<Recipe>(
      context: context,
      builder: (_) => const _OpenRecipeDialog(),
    );
    if (recipe != null && mounted) DetailScreen.open(context, recipe);
  }

  Future<void> _open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = AppL10n.of(context).linkOpenFailed;
    var opened = false;
    try {
      opened = await openExternalLink(Uri.parse(url));
    } on Object {
      opened = false;
    }
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showAbout(BuildContext context) {
    final l10n = AppL10n.of(context);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.appTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.aboutVersion(appVersion),
              style: PasteliaText.style(
                14,
                20,
                600,
                PasteliaTokens.of(dialogContext).ink,
              ),
            ),
            const SizedBox(height: PasteliaSpace.xs),
            Text(l10n.aboutDescription),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.aboutClose),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final services = AppScope.of(context);
    final settings = services.settings.value;
    final hasFavorites = services.favorites.hasExportableFavorites;
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    return PStatusScrim(
      child: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            PasteliaSpace.lg,
            top,
            20,
            media.padding.bottom + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PScreenHeader(title: l10n.settingsTitle),
              if (services.settings.isReadOnly) ...[
                const SizedBox(height: 14),
                PStatusLine(message: l10n.storageReadOnly, isError: true),
              ],
              const SizedBox(height: PasteliaSpace.lg),
              // Android only: iOS has no animated wallpaper to rotate.
              if (services.showRotationSettings) ...[
                RotationEntry(
                  favorites: services.favorites.value.map(
                    (favorite) => favorite.recipe,
                  ),
                  onTap: () => Navigator.of(
                    context,
                  ).push(fadeRoute((_) => const RotationScreen())),
                ),
                const SizedBox(height: PasteliaSpace.md),
              ],
              PCard(
                bordered: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PSectionTitle(l10n.settingsAppearance),
                    const SizedBox(height: 10),
                    Text(l10n.settingsTheme, style: PasteliaText.row(t)),
                    const SizedBox(height: PasteliaSpace.xs),
                    PSegmented<AppTheme>(
                      groupLabel: l10n.settingsTheme,
                      value: settings.theme,
                      onChanged: (theme) =>
                          _save(context, (s) => s.copyWith(theme: theme)),
                      options: [
                        (value: AppTheme.light, label: l10n.themeLight),
                        (value: AppTheme.dark, label: l10n.themeDark),
                        (value: AppTheme.system, label: l10n.themeSystem),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _Row(
                      title: l10n.settingsLanguage,
                      trailing: _languageName(l10n, settings.language),
                      onTap: () => Navigator.of(
                        context,
                      ).push(fadeRoute((_) => const _LanguageScreen())),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PasteliaSpace.md),
              PCard(
                bordered: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PSectionTitle(l10n.settingsBackupSection),
                    const SizedBox(height: PasteliaSpace.xxs),
                    _Row(
                      icon: PIcons.upload,
                      title: l10n.backupExport,
                      // With nothing to save, the row says why it is off.
                      subtitle: hasFavorites
                          ? l10n.backupExportDesc
                          : l10n.backupExportEmpty,
                      onTap: hasFavorites ? _export : null,
                    ),
                    _Row(
                      icon: PIcons.download,
                      title: l10n.backupImport,
                      subtitle: l10n.backupImportDesc,
                      onTap: _import,
                    ),
                    _Row(
                      icon: PIcons.document,
                      title: l10n.openRecipe,
                      subtitle: l10n.openRecipeDesc,
                      onTap: _openRecipe,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PasteliaSpace.md),
              PCard(
                bordered: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PSectionTitle(l10n.settingsAbout),
                    const SizedBox(height: PasteliaSpace.xxs),
                    _Row(
                      icon: PIcons.info,
                      title: l10n.aboutPastelia,
                      subtitle: l10n.aboutVersion(appVersion),
                      onTap: () => _showAbout(context),
                    ),
                    _Row(
                      icon: PIcons.star,
                      title: l10n.rateApp,
                      subtitle: l10n.rateAppDesc,
                      // The service is silent where there is no store.
                      onTap: () =>
                          unawaited(services.review.openStoreListing()),
                    ),
                    _Row(
                      icon: PIcons.document,
                      title: l10n.settingsLicenses,
                      onTap: () => showLicensePage(
                        context: context,
                        applicationName: l10n.appTitle,
                        applicationVersion: appVersion,
                      ),
                    ),
                    _Row(
                      icon: PIcons.document,
                      title: l10n.settingsPrivacy,
                      subtitle: l10n.settingsPrivacyDesc,
                      onTap: () => _open(context, kPrivacyUrl),
                    ),
                    // App Store 3.1.1: no donations inside the iOS app.
                    if (defaultTargetPlatform != TargetPlatform.iOS)
                      _Row(
                        icon: PIcons.cup,
                        title: l10n.settingsDonate,
                        subtitle: l10n.settingsDonateDesc,
                        onTap: () => _open(context, kDonationUrl),
                      ),
                    if (kSourceUrl case final url?)
                      _Row(
                        icon: PIcons.code,
                        title: l10n.settingsGithub,
                        subtitle: l10n.settingsGithubDesc,
                        onTap: () => _open(context, url),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: PasteliaSpace.sm),
              Text(l10n.settingsFootnote, style: PasteliaText.caption(t)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tappable row: optional disc icon, title, subtitle and a trailing value.
class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.onTap,
    this.icon,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final String? trailing;
  final PIconData? icon;

  /// Null turns the row off. Its subtitle still says why.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final enabled = onTap != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: [title, ?trailing, ?subtitle].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PasteliaRadius.button),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: icon == null ? 52 : 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                if (icon != null) ...[
                  Opacity(
                    opacity: enabled ? 1 : 0.45,
                    child: PIconTile(icon!, size: 36),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Opacity(
                        opacity: enabled ? 1 : 0.6,
                        child: Text(title, style: PasteliaText.row(t)),
                      ),
                      if (subtitle != null)
                        Text(subtitle!, style: PasteliaText.caption(t)),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: PasteliaSpace.sm),
                  Text(
                    trailing!,
                    style: PasteliaText.style(14, 20, 400, t.inkSecondary),
                  ),
                ],
                if (enabled) ...[
                  const SizedBox(width: PasteliaSpace.sm),
                  PIcon(PIcons.chevron, size: 18, color: t.inkSecondary),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// «Abrir receta»: a field where the code is pasted by hand. The clipboard is
/// never read by the app itself, only by the paste of the person.
class _OpenRecipeDialog extends StatefulWidget {
  const _OpenRecipeDialog();

  @override
  State<_OpenRecipeDialog> createState() => _OpenRecipeDialogState();
}

class _OpenRecipeDialogState extends State<_OpenRecipeDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppL10n.of(context);
    // A note or a chat may break a long code over lines or add spaces.
    final code = _controller.text.replaceAll(RegExp(r'\s+'), '');
    if (code.isEmpty) {
      setState(() => _error = l10n.recipeEmpty);
      return;
    }
    try {
      final recipe = Recipe.fromCode(code);
      if (registry.styleFor(
            recipe.style,
            engineVersion: recipe.engineVersion,
          ) ==
          null) {
        throw const FormatException('Style not available');
      }
      Navigator.of(context).pop(recipe);
    } on Object {
      setState(
        () => _error = Recipe.hasUnsupportedCodePrefix(code)
            ? l10n.recipeNewer
            : l10n.recipeInvalid,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    return AlertDialog(
      title: Text(l10n.openRecipe),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.openRecipeBody, style: PasteliaText.caption(t)),
          const SizedBox(height: PasteliaSpace.sm),
          TextField(
            controller: _controller,
            autofocus: true,
            minLines: 2,
            maxLines: 4,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.done,
            style: PasteliaText.style(15, 22, 500, t.ink),
            decoration: InputDecoration(
              labelText: l10n.recipeCodeField,
              errorText: _error,
              errorMaxLines: 3,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(onPressed: _submit, child: Text(l10n.openWallpaperButton)),
      ],
    );
  }
}

/// The language list, a screen of its own with the same top bar as Ajustes.
class _LanguageScreen extends StatelessWidget {
  const _LanguageScreen();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final current = AppScope.of(context).settings.value.language;
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + PasteliaSpace.xs;
    return PStatusScrim(
      child: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            PasteliaSpace.lg,
            top,
            PasteliaSpace.lg,
            media.padding.bottom + PasteliaSpace.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PScreenHeader(title: l10n.settingsLanguage),
              const SizedBox(height: PasteliaSpace.xl),
              PCardGroup(
                children: [
                  for (final language in AppLanguage.values)
                    PRadioRow(
                      label: _languageName(l10n, language),
                      selected: language == current,
                      onTap: () {
                        _save(context, (s) => s.copyWith(language: language));
                        Navigator.of(context).maybePop();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
