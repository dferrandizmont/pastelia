import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../app/app_scope.dart';
import '../../engine/recipe.dart';
import '../../render/thumbnail_service.dart';
import '../theme/tokens.dart';
import 'controls.dart';
import 'icons.dart';

/// A wallpaper tile with small corners, fed by [ThumbnailService]. It asks for the cell
/// size times the pixel ratio, and cancels the request when it scrolls away.
class ThumbnailTile extends StatefulWidget {
  const ThumbnailTile({
    super.key,
    required this.recipe,
    required this.semanticsLabel,
    required this.radius,
    this.onTap,
    this.selected,
    this.overlay,
    this.semanticActions,
  });

  final Recipe recipe;
  final String semanticsLabel;
  final double radius;
  final VoidCallback? onTap;

  /// Whether this is the chosen one of a set, for screen readers.
  final bool? selected;

  /// Extra content stacked over the image, such as a remove button.
  final Widget? overlay;

  /// Screen reader alternatives to dragging, such as «Mover antes».
  final Map<CustomSemanticsAction, VoidCallback>? semanticActions;

  @override
  State<ThumbnailTile> createState() => _ThumbnailTileState();
}

class _ThumbnailTileState extends State<ThumbnailTile> {
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final recipe = widget.recipe;
    final radius = widget.radius;
    final onTap = widget.onTap;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          // The keyboard focus is a thick ink line on the edge of the tile;
          // otherwise only the thin edge that keeps pale wallpapers visible.
          side: _focused
              ? BorderSide(color: t.ink, width: 3)
              : BorderSide(color: t.wallpaperEdge),
        ),
      ),
      child: Material(
        color: t.placeholder,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The overlay stays outside this node so its buttons keep their
            // own semantics.
            Semantics(
              container: true,
              button: onTap != null,
              selected: widget.selected,
              image: true,
              focusable: onTap != null,
              focused: _focused,
              label: widget.semanticsLabel,
              customSemanticsActions: widget.semanticActions,
              excludeSemantics: true,
              onTap: onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ThumbnailImage(recipe: recipe),
                  if (onTap != null)
                    Positioned.fill(
                      child: InkWell(
                        customBorder: shape,
                        onTap: onTap,
                        onFocusChange: (focused) =>
                            setState(() => _focused = focused),
                      ),
                    ),
                ],
              ),
            ),
            ?widget.overlay,
          ],
        ),
      ),
    );
  }
}

/// The thumbnail of a recipe at the size it is laid out, fed by
/// [ThumbnailService]. It draws nothing until the image arrives, then fades in.
class ThumbnailImage extends StatefulWidget {
  const ThumbnailImage({super.key, required this.recipe});

  final Recipe recipe;

  @override
  State<ThumbnailImage> createState() => _ThumbnailImageState();
}

class _ThumbnailImageState extends State<ThumbnailImage>
    with WidgetsBindingObserver {
  ThumbnailRequest? _request;
  void Function()? _cancelRetry;
  ui.Image? _image;
  String? _requestedCode;
  ui.Size? _requestedSize;
  double? _requestedRatio;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelRetry?.call();
    _cancelRetry = null;
    _request?.cancel();
    _image?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The service drops its work in the background. Ask again on return.
    if (state == AppLifecycleState.resumed && _image == null && mounted) {
      _cancelRetry?.call();
      _cancelRetry = null;
      _requestedCode = null;
      setState(() {});
    }
  }

  void _ensureRequested(ui.Size size, double ratio) {
    final code = widget.recipe.toCode();
    if (size.isEmpty ||
        (_requestedCode == code &&
            _requestedSize == size &&
            _requestedRatio == ratio)) {
      return;
    }
    _cancelRetry?.call();
    _cancelRetry = null;
    _request?.cancel();
    if (_requestedCode != code && _image != null) {
      _image!.dispose();
      _image = null;
      setState(() {});
    }
    _requestedCode = code;
    _requestedSize = size;
    _requestedRatio = ratio;
    _failed = false;
    final thumbnails = AppScope.of(context).thumbnails;
    final request = thumbnails.request(widget.recipe, size, pixelRatio: ratio);
    _request = request;
    unawaited(
      request.image.then(
        (image) {
          if (!mounted || !identical(_request, request)) {
            image?.dispose();
            return;
          }
          if (image == null) {
            if (request.wasEvicted) {
              _request = null;
              _cancelRetry?.call();
              _cancelRetry = thumbnails.onCapacityAvailable(() {
                _cancelRetry = null;
                if (!mounted) return;
                _requestedCode = null;
                _ensureRequested(size, ratio);
              }, after: request);
            }
            return;
          }
          setState(() {
            _image?.dispose();
            _image = image;
          });
        },
        onError: (Object _) {
          if (mounted && identical(_request, request)) {
            setState(() => _failed = true);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (size.isFinite) {
          // Requests start after layout, never during a build.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _ensureRequested(size, ratio);
          });
        }
        final image = _image;
        if (image == null) {
          return SizedBox.expand(
            child: _failed ? const Center(child: _FailedMark()) : null,
          );
        }
        return TweenAnimationBuilder<double>(
          key: ValueKey(image),
          tween: Tween(begin: 0, end: 1),
          duration: shortDuration(context, 220),
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: RawImage(
            image: image,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
          ),
        );
      },
    );
  }
}

class _FailedMark extends StatelessWidget {
  const _FailedMark();

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return PIcon(PIcons.photos, size: 22, color: t.inkSecondary);
  }
}
