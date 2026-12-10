import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../engine/oklab.dart';
import '../../engine/user_color.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/photo_color_source.dart';
import '../color_names.dart';
import '../theme/color_utils.dart';
import '../theme/tokens.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';

/// The user's photo with a dropper: tap or drag, and the color under the
/// finger is read through [PhotoColorSource], with a magnifier while it is
/// down. For whoever cannot aim at a photo, a row of swatches holds the main
/// colors of the picture, each one a button with the name of its color and its
/// HEX. Pops with the chosen color.
class PhotoPickScreen extends StatefulWidget {
  const PhotoPickScreen({super.key, required this.image, required this.source});

  /// The screen owns the image and disposes it when it closes.
  final ui.Image image;
  final PhotoColorSource source;

  @override
  State<PhotoPickScreen> createState() => _PhotoPickScreenState();
}

class _PhotoPickScreenState extends State<PhotoPickScreen> {
  /// How many swatches stand in for the dropper.
  static const _swatchCount = 6;

  /// How far above the finger the magnifier floats.
  static const _magnifierLift = 84.0;
  static const _magnifierSize = 96.0;

  late final List<OkLch> _swatches = _dominant();
  OkLch? _picked;
  Offset? _marker;
  int? _swatch;
  int? _pointer;
  var _magnifying = false;

  List<OkLch> _dominant() {
    try {
      return widget.source.dominantColors(widget.image, count: _swatchCount);
    } on Object {
      // The swatches are a help: without them the dropper still works.
      return const [];
    }
  }

  @override
  void dispose() {
    widget.image.dispose();
    super.dispose();
  }

  /// The rectangle the photo takes in [box], fitted and centred.
  Rect _fit(Size box) {
    final image = widget.image;
    final scale = math.min(box.width / image.width, box.height / image.height);
    final size = Size(image.width * scale, image.height * scale);
    return (Offset(box.width, box.height) / 2 - size.center(Offset.zero)) &
        size;
  }

  void _pick(Offset local, Size box) {
    final rect = _fit(box);
    if (!rect.contains(local)) return;
    // The source takes the position across the picture, from 0 to 1.
    final x = (local.dx - rect.left) / rect.width;
    final y = (local.dy - rect.top) / rect.height;
    setState(() {
      _marker = local;
      // The lens is up while a finger reads the photo.
      _magnifying = true;
      _swatch = null;
      _picked = widget.source.sampleColor(widget.image, x, y);
    });
  }

  void _choose(int index) => setState(() {
    _marker = null;
    _swatch = index;
    _picked = _swatches[index];
  });

  void _release(int pointer) {
    if (pointer != _pointer) return;
    _pointer = null;
    if (_magnifying) setState(() => _magnifying = false);
  }

  /// A lens above the finger (below it near the top edge) that shows the spot
  /// being read, so a fingertip does not hide it.
  Widget _magnifier(Offset at, Size box) {
    final above = at.dy - _magnifierLift - _magnifierSize / 2 >= 0;
    final lift = above ? -_magnifierLift : _magnifierLift;
    final left = (at.dx - _magnifierSize / 2)
        .clamp(0.0, math.max(0.0, box.width - _magnifierSize))
        .toDouble();
    return Positioned(
      left: left,
      top: at.dy + lift - _magnifierSize / 2,
      width: _magnifierSize,
      height: _magnifierSize,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: Stack(
            fit: StackFit.expand,
            children: [
              RawMagnifier(
                size: const Size.square(_magnifierSize),
                magnificationScale: 3,
                // Where the lens looks, from its own centre: at the finger.
                focalPointOffset: Offset(
                  at.dx - left - _magnifierSize / 2,
                  -lift,
                ),
                decoration: const MagnifierDecoration(
                  shape: CircleBorder(
                    side: BorderSide(color: Color(0xFFFFFFFF), width: 3),
                  ),
                  shadows: [BoxShadow(color: Color(0x66000000), blurRadius: 6)],
                ),
              ),
              // The crosshair: the pixel the lens is centred on.
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFFFFFFF),
                      width: 2,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Color(0x80000000), blurRadius: 2),
                    ],
                  ),
                  child: const SizedBox.square(dimension: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    final picked = _picked;
    final cancelButton = PButton(
      primary: false,
      label: l10n.cancel,
      onPressed: () => Navigator.of(context).maybePop(),
    );
    final useButton = PButton(
      label: l10n.photoUse,
      onPressed: picked == null
          ? null
          : () => Navigator.of(context).pop(picked),
    );
    return Scaffold(
      backgroundColor: t.page,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              PasteliaSpace.edge,
              top,
              PasteliaSpace.edge,
              PasteliaSpace.xs,
            ),
            child: PScreenHeader(title: l10n.photoTitle),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final box = constraints.biggest;
                final rect = _fit(box);
                return Semantics(
                  image: true,
                  label: l10n.photoImageLabel,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) {
                      if (_pointer != null) return;
                      _pointer = e.pointer;
                      _pick(e.localPosition, box);
                    },
                    onPointerMove: (e) {
                      if (e.pointer == _pointer) _pick(e.localPosition, box);
                    },
                    onPointerUp: (e) => _release(e.pointer),
                    onPointerCancel: (e) => _release(e.pointer),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned.fromRect(
                          rect: rect,
                          child: RawImage(
                            image: widget.image,
                            fit: BoxFit.fill,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                        if (_magnifying && _marker != null)
                          _magnifier(_marker!, box),
                        if (_marker case final marker?)
                          Positioned(
                            left: marker.dx - 18,
                            top: marker.dy - 18,
                            width: 36,
                            height: 36,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: picked == null
                                      ? null
                                      : colorOf(picked).withValues(alpha: 0.9),
                                  border: Border.all(
                                    color: const Color(0xFFFFFFFF),
                                    width: 3,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x66000000),
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              PasteliaSpace.edge,
              PasteliaSpace.xs,
              PasteliaSpace.edge,
              PasteliaSpace.edge + media.padding.bottom,
            ),
            // The card never takes more than half the screen: with large text
            // it scrolls and the photo keeps its room.
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: media.size.height * 0.5),
              child: PCard(
                bordered: true,
                padding: EdgeInsets.zero,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (picked != null)
                        Semantics(
                          liveRegion: true,
                          container: true,
                          label: l10n.photoPickedLabel(
                            colorNameLabel(l10n, picked),
                            toHex(picked),
                          ),
                          excludeSemantics: true,
                          child: Row(
                            children: [
                              PSwatch(colorOf(picked), size: 36, radius: 4),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      toHex(picked),
                                      style: PasteliaText.style(
                                        17,
                                        22,
                                        700,
                                        t.ink,
                                      ),
                                    ),
                                    Text(
                                      colorNameLabel(l10n, picked),
                                      style: PasteliaText.caption(t),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Text(
                          _swatches.isEmpty
                              ? l10n.photoHint
                              : l10n.photoHintSwatches,
                          style: PasteliaText.caption(t),
                        ),
                      if (_swatches.isNotEmpty) ...[
                        const SizedBox(height: PasteliaSpace.sm),
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.photoSwatchesTitle,
                            style: PasteliaText.style(12, 16, 600, t.ink),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Semantics(
                          container: true,
                          explicitChildNodes: true,
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final (i, color) in _swatches.indexed)
                                _PhotoSwatch(
                                  key: ValueKey('photo-swatch-$i'),
                                  color: color,
                                  label: l10n.photoSwatchLabel(
                                    i + 1,
                                    _swatches.length,
                                    colorNameLabel(l10n, color),
                                    toHex(color),
                                  ),
                                  selected: _swatch == i,
                                  onTap: () => _choose(i),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: PasteliaSpace.sm),
                      // With large system text two buttons side by side leave no
                      // room for a whole word, so they stack, the main one first.
                      if (MediaQuery.textScalerOf(context).scale(15) >
                          17.5) ...[
                        useButton,
                        const SizedBox(height: PasteliaSpace.xs),
                        cancelButton,
                      ] else
                        Row(
                          children: [
                            Expanded(child: cancelButton),
                            const SizedBox(width: PasteliaSpace.xs),
                            Expanded(child: useButton),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One main color of the photo: a button that reads as «rosa claro, #F4A7A7»
/// and answers to touch, to the keyboard and to a screen reader.
class _PhotoSwatch extends StatefulWidget {
  const _PhotoSwatch({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final OkLch color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_PhotoSwatch> createState() => _PhotoSwatchState();
}

class _PhotoSwatchState extends State<_PhotoSwatch> {
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final fill = colorOf(widget.color);
    final mark = readableOn(
      fill,
      light: PasteliaTokens.light.surface,
      dark: PasteliaTokens.light.ink,
    );
    final radius = BorderRadius.circular(PasteliaRadius.chip);
    // The semantics of the InkWell (tap, focusable, focused) stay in this
    // node, so a screen reader and a keyboard hear and see the same button.
    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: SizedBox.square(
        dimension: kMinTarget,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            Material(
              color: fill,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(
                  color: widget.selected ? t.ink : t.wallpaperEdge,
                  width: widget.selected ? 3 : 1,
                ),
              ),
              child: InkWell(
                onTap: widget.onTap,
                onFocusChange: (focused) => setState(() => _focused = focused),
                customBorder: RoundedRectangleBorder(borderRadius: radius),
                child: widget.selected
                    ? Center(child: PIcon(PIcons.check, size: 22, color: mark))
                    : null,
              ),
            ),
            // The focus ring sits outside the swatch, over the card, so it
            // reads the same on the palest and the darkest color.
            if (_focused)
              Positioned(
                left: -5,
                right: -5,
                top: -5,
                bottom: -5,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: t.ink, width: 2.5),
                      borderRadius: BorderRadius.circular(
                        PasteliaRadius.chip + 3,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
