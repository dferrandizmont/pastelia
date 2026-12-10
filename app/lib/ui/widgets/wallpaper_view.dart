import 'package:flutter/material.dart';

import '../../engine/recipe.dart';
import '../../engine/styles/styles.dart';
import '../../l10n/app_localizations.dart';
import '../../render/style_renderer.dart';
import '../theme/tokens.dart';
import 'controls.dart';

/// Draws a recipe with the shader straight onto the canvas, at the physical
/// resolution of the view. When the wallpaper itself changes (another style,
/// seed, version or palette) the old one fades out over a short time, which
/// is skipped when the system asks for no animations.
/// Styles the wallpaper treats as not built yet, whatever the registry says.
/// Every style is built now, so this is the only way to reach the notice.
/// Only tests set it.
Set<String> debugUnbuiltStyles = {};

class WallpaperView extends StatefulWidget {
  const WallpaperView({
    super.key,
    required this.recipe,
    this.fade = true,
    this.noticeInsets = EdgeInsets.zero,
    this.loadRenderer = StyleRenderer.load,
  });

  final Recipe recipe;

  /// Cross-fade between two wallpapers. Off for screens that never swap.
  final bool fade;

  /// Space the notice of a style that is not ready, or of a failed load, must
  /// leave free: a screen with a card over the wallpaper passes the card's
  /// height so the notice and its button stay above it.
  final EdgeInsets noticeInsets;

  @visibleForTesting
  final Future<StyleRenderer> Function(String id, {int? engineVersion})
  loadRenderer;

  static const fadeDuration = Duration(milliseconds: 140);

  @override
  State<WallpaperView> createState() => _WallpaperViewState();
}

/// What makes two recipes look like different wallpapers, as opposed to the
/// same one with a slider moved.
String _sceneKey(Recipe recipe) =>
    recipe.copyWith(softness: 0, grain: 0, amount: 0).toCode();

class _WallpaperViewState extends State<WallpaperView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: WallpaperView.fadeDuration,
  )..addStatusListener(_onFadeStatus);
  Recipe? _outgoing;

  void _onFadeStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _outgoing != null && mounted) {
      setState(() => _outgoing = null);
    }
  }

  @override
  void didUpdateWidget(WallpaperView old) {
    super.didUpdateWidget(old);
    if (!widget.fade ||
        MediaQuery.disableAnimationsOf(context) ||
        _sceneKey(old.recipe) == _sceneKey(widget.recipe)) {
      return;
    }
    // The old wallpaper stays fully visible until the new one can be drawn,
    // then fades out. A change while waiting keeps what is on screen; one
    // mid-fade starts from the wallpaper that is on screen.
    final waiting =
        _outgoing != null && _fade.status == AnimationStatus.dismissed;
    if (!waiting) {
      _outgoing = old.recipe;
      _fade.value = 0;
    }
  }

  /// The current wallpaper has something final to show: a drawing, or a notice.
  void _currentReady() {
    if (!mounted || _outgoing == null) return;
    if (_fade.status == AnimationStatus.dismissed) _fade.forward(from: 0);
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outgoing = _outgoing;
    return Stack(
      fit: StackFit.expand,
      children: [
        _WallpaperLayer(
          // A layer per scene, so the state of the outgoing one is not reused.
          key: const ValueKey('current'),
          recipe: widget.recipe,
          noticeInsets: widget.noticeInsets,
          onReady: _currentReady,
          loadRenderer: widget.loadRenderer,
        ),
        if (outgoing != null)
          IgnorePointer(
            child: ExcludeSemantics(
              child: FadeTransition(
                opacity: ReverseAnimation(_fade),
                child: _WallpaperLayer(
                  key: const ValueKey('outgoing'),
                  recipe: outgoing,
                  noticeInsets: widget.noticeInsets,
                  loadRenderer: widget.loadRenderer,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _WallpaperLayer extends StatefulWidget {
  const _WallpaperLayer({
    super.key,
    required this.recipe,
    required this.noticeInsets,
    required this.loadRenderer,
    this.onReady,
  });

  final Recipe recipe;
  final EdgeInsets noticeInsets;

  /// Called, after the frame, once there is something final to show.
  final VoidCallback? onReady;
  final Future<StyleRenderer> Function(String id, {int? engineVersion})
  loadRenderer;

  @override
  State<_WallpaperLayer> createState() => _WallpaperLayerState();
}

class _WallpaperLayerState extends State<_WallpaperLayer> {
  StyleRenderer? _renderer;
  (String, int)? _rendererKey;
  Object? _error;
  var _pending = false;
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(_WallpaperLayer old) {
    super.didUpdateWidget(old);
    if (old.recipe.style != widget.recipe.style ||
        old.recipe.engineVersion != widget.recipe.engineVersion) {
      _resolve();
    } else if (_renderer != null || _pending || _error != null) {
      _notifyReady();
    }
  }

  void _notifyReady() {
    final onReady = widget.onReady;
    if (onReady == null) return;
    // A later load may start before this callback runs: then this answer is
    // about a wallpaper that is no longer the current one.
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _generation) onReady();
    });
  }

  /// Gets the renderer of the recipe's style. A renderer that already loaded is
  /// used on this very frame, so changing style never shows a blank one.
  void _resolve() {
    final recipe = widget.recipe;
    final style = styleFor(recipe.style, engineVersion: recipe.engineVersion)!;
    final key = (style.id, style.engineVersion);
    final generation = ++_generation;
    _error = null;
    _pending = !style.available || debugUnbuiltStyles.contains(style.id);
    if (_pending) {
      _renderer = null;
      _rendererKey = null;
      _notifyReady();
      return;
    }
    final peeked = widget.loadRenderer == StyleRenderer.load
        ? StyleRenderer.peek(style.id, engineVersion: style.engineVersion)
        : null;
    if (peeked != null) {
      _renderer = peeked;
      _rendererKey = key;
      _notifyReady();
      return;
    }
    if (_rendererKey != key) {
      _renderer = null;
      _rendererKey = null;
    }
    widget
        .loadRenderer(style.id, engineVersion: style.engineVersion)
        .then(
          (renderer) {
            if (!mounted || generation != _generation) return;
            setState(() {
              _renderer = renderer;
              _rendererKey = key;
            });
            _notifyReady();
          },
          onError: (Object error) {
            if (!mounted || generation != _generation) return;
            setState(() => _error = error);
            _notifyReady();
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final l10n = AppL10n.of(context);
    if (_pending) {
      return _Notice(
        message: l10n.wallpaperStylePending,
        insets: widget.noticeInsets,
      );
    }
    if (_error != null) {
      return _Notice(
        message: l10n.wallpaperLoadFailed,
        insets: widget.noticeInsets,
        onRetry: () => setState(_resolve),
      );
    }
    final renderer = _renderer;
    if (renderer == null) return ColoredBox(color: t.placeholder);
    // Only the canvas is hidden from screen readers; the notices above are not.
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _WallpaperPainter(
            renderer,
            widget.recipe,
            MediaQuery.devicePixelRatioOf(context),
          ),
          size: Size.infinite,
          isComplex: true,
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message, required this.insets, this.onRetry});

  final String message;
  final EdgeInsets insets;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return ColoredBox(
      color: t.placeholder,
      child: Padding(
        padding: insets,
        // In a short window or with large text the notice scrolls inside the
        // free space, so its button can always be reached.
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(PasteliaSpace.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          message,
                          style: PasteliaText.body(t),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (onRetry != null) ...[
                        const SizedBox(height: PasteliaSpace.sm),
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _WallpaperPainter extends CustomPainter {
  _WallpaperPainter(this.renderer, this.recipe, this.pixelRatio);

  final StyleRenderer renderer;
  final Recipe recipe;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) =>
      renderer.draw(canvas, size, recipe, pixelRatio: pixelRatio);

  @override
  bool shouldRepaint(_WallpaperPainter old) =>
      old.recipe != recipe ||
      old.pixelRatio != pixelRatio ||
      old.renderer != renderer;
}
