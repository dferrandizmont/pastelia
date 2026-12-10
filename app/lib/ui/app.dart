import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../app/app_scope.dart';
import '../data/settings_store.dart';
import '../l10n/app_localizations.dart';
import 'screens/gallery_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme/app_theme.dart';
import 'orientation_policy.dart';
import 'theme/tokens.dart';
import 'widgets/controls.dart';

/// Theme, locale and the first screen follow the saved settings.
class PasteliaApp extends StatelessWidget {
  const PasteliaApp({super.key, required this.services, this.onOrientations});

  final AppServices services;

  /// Receives the orientations the screen allows (phones: upright only). Left
  /// out, the app asks the system for nothing, as in the tests.
  final ValueChanged<List<DeviceOrientation>>? onOrientations;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: services,
      child: ListenableBuilder(
        listenable: services.settings,
        builder: (context, _) {
          final settings = services.settings.value;
          return MaterialApp(
            onGenerateTitle: (context) => AppL10n.of(context).appTitle,
            debugShowCheckedModeBanner: false,
            // Restores navigation when the system recreates the app.
            restorationScopeId: 'pastelia',
            localizationsDelegates: _delegates,
            supportedLocales: AppL10n.supportedLocales,
            locale: switch (settings.language) {
              AppLanguage.system => null,
              AppLanguage.es => const Locale('es'),
              AppLanguage.en => const Locale('en'),
            },
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: switch (settings.theme) {
              AppTheme.system => ThemeMode.system,
              AppTheme.light => ThemeMode.light,
              AppTheme.dark => ThemeMode.dark,
            },
            builder: (context, child) => OrientationPolicy(
              onChanged: onOrientations,
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: overlayStyleFor(Theme.of(context).brightness),
                child: child!,
              ),
            ),
            home: const _Home(),
          );
        },
      ),
    );
  }
}

const _delegates = [
  AppL10n.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

/// The welcome screen once, then the gallery.
class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  var _dismissed = false;

  @override
  Widget build(BuildContext context) {
    final seen = AppScope.of(context).settings.value.welcomeSeen;
    if (seen || _dismissed) return const GalleryScreen();
    return WelcomeScreen(onStart: () => setState(() => _dismissed = true));
  }
}

/// Opens the local stores, then starts the app. While that runs it shows the
/// background color only, so there is no flash between launch and first frame.
/// If opening fails it offers to try again.
class PasteliaBootstrap extends StatefulWidget {
  const PasteliaBootstrap({super.key, required this.load, this.onOrientations});

  final Future<AppServices> Function() load;
  final ValueChanged<List<DeviceOrientation>>? onOrientations;

  @override
  State<PasteliaBootstrap> createState() => _PasteliaBootstrapState();
}

class _PasteliaBootstrapState extends State<PasteliaBootstrap> {
  late Future<AppServices> _services = widget.load();

  void _retry() {
    final next = widget.load();
    // The callback must not return the Future.
    setState(() {
      _services = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppServices>(
      future: _services,
      builder: (context, snapshot) {
        final services = snapshot.data;
        if (services != null &&
            snapshot.connectionState == ConnectionState.done) {
          return PasteliaApp(
            services: services,
            onOrientations: widget.onOrientations,
          );
        }
        // An error of the previous try stays in the snapshot while the next
        // one runs: only a finished try can show it.
        final failed =
            snapshot.connectionState == ConnectionState.done &&
            snapshot.hasError;
        return StartupApp(failed: failed, onRetry: failed ? _retry : null);
      },
    );
  }
}

/// A plain screen in the app's own colors, for the moments before the stores
/// are open. It follows the system brightness.
class StartupApp extends StatelessWidget {
  const StartupApp({super.key, this.failed = false, this.onRetry});

  final bool failed;

  /// Opens the stores again. Without it the failure message has no way out.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: _delegates,
      supportedLocales: AppL10n.supportedLocales,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: Builder(
        builder: (context) => Scaffold(
          body: failed
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(PasteliaSpace.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            AppL10n.of(context).errorUnknown,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        if (onRetry != null) ...[
                          const SizedBox(height: PasteliaSpace.md),
                          PButton(
                            label: AppL10n.of(context).retry,
                            primary: false,
                            height: kMinTarget,
                            onPressed: onRetry,
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}
