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
import '../widgets/dashed_border.dart';
import '../widgets/icons.dart';

/// The user's photo with a dropper: tap or drag, and the color under the
/// finger is read through [PhotoColorSource], with a magnifier while it is
/// down. «Añadir» puts it in the palette strip at the top. For whoever cannot
/// aim at a photo, a row of swatches holds the main colors of the picture,
/// each one a button with the name of its color and its HEX that adds or
/// removes it. From one to [maxColors] colors are chosen in one visit; a tap
/// on a color of the strip removes it. Pops with the chosen colors in the
/// order they were picked, or with nothing when the user cancels.
class PhotoPickScreen extends StatefulWidget {
  const PhotoPickScreen({super.key, required this.image, required this.source});

  /// The most colors one photo gives: the same as «Tus colores» holds.
  static const maxColors = 4;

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

  /// The palette so far, in the order the colors were picked.
  final List<OkLch> _palette = [];

  /// The lens is drawn over the whole screen, not inside the photo area, which
  /// can be a few dozen dp tall with large text: the screen's body.
  final _bodyKey = GlobalKey();

  /// The color under the finger, not in the palette until it is added.
  OkLch? _picked;
  Offset? _marker;

  /// The finger, in the coordinates of the screen's body.
  Offset? _fingerInBody;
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

  bool get _full => _palette.length >= PhotoPickScreen.maxColors;

  /// Two samples are the same color when they read the same HEX: the one the
  /// user sees, hears and gets in the field.
  int _indexOf(OkLch color) {
    final hex = toHex(color);
    return _palette.indexWhere((other) => toHex(other) == hex);
  }

  void _add(OkLch color) {
    if (_full || _indexOf(color) >= 0) return;
    setState(() => _palette.add(color));
  }

  void _toggle(OkLch color) {
    final at = _indexOf(color);
    if (at >= 0) {
      _removeAt(at);
    } else {
      _add(color);
    }
  }

  /// A color leaves the palette. A color on the finger that was never added
  /// goes too: left in place, its marker and its «Añadir» would disagree with
  /// the ticks of the swatches (QA 1.3.0, F5). The one exception is the color
  /// that was waiting for room in a full palette, whose message asks for this
  /// very removal: it stays, and its button comes on.
  void _removeAt(int index) => setState(() {
    final waitingForRoom = _full && _picked != null && _indexOf(_picked!) < 0;
    _palette.removeAt(index);
    final picked = _picked;
    if (picked != null && !waitingForRoom && _indexOf(picked) < 0) {
      _picked = null;
      _marker = null;
    }
  });

  /// The rectangle the photo takes in [box], fitted and centred.
  Rect _fit(Size box) {
    final image = widget.image;
    final scale = math.min(box.width / image.width, box.height / image.height);
    final size = Size(image.width * scale, image.height * scale);
    return (Offset(box.width, box.height) / 2 - size.center(Offset.zero)) &
        size;
  }

  void _pick(Offset local, Size box, Offset global) {
    final rect = _fit(box);
    if (!rect.contains(local)) return;
    final body = _bodyKey.currentContext?.findRenderObject();
    // The source takes the position across the picture, from 0 to 1.
    final x = (local.dx - rect.left) / rect.width;
    final y = (local.dy - rect.top) / rect.height;
    setState(() {
      _marker = local;
      _fingerInBody = body is RenderBox ? body.globalToLocal(global) : local;
      // The lens is up while a finger reads the photo.
      _magnifying = true;
      _picked = widget.source.sampleColor(widget.image, x, y);
    });
  }

  void _release(int pointer) {
    if (pointer != _pointer) return;
    _pointer = null;
    if (_magnifying) setState(() => _magnifying = false);
  }

  /// A lens above the finger (below it near the top edge) that shows the spot
  /// being read, so a fingertip does not hide it. It floats over the whole
  /// screen, so a photo with little height left does not cut it, and it stays
  /// clear of the system bars.
  Widget _magnifier(Offset at, Size body, EdgeInsets safe) {
    final half = _magnifierSize / 2;
    final minTop = safe.top;
    final maxTop = math.max(minTop, body.height - safe.bottom - _magnifierSize);
    final above = at.dy - _magnifierLift - half >= minTop;
    final below = at.dy + _magnifierLift + half <= body.height - safe.bottom;
    final lift = above || !below ? -_magnifierLift : _magnifierLift;
    final top = (at.dy + lift - half).clamp(minTop, maxTop).toDouble();
    final left = (at.dx - half)
        .clamp(0.0, math.max(0.0, body.width - _magnifierSize))
        .toDouble();
    return Positioned(
      left: left,
      top: top,
      width: _magnifierSize,
      height: _magnifierSize,
      child: ExcludeSemantics(
        key: const ValueKey('photo-magnifier'),
        child: IgnorePointer(
          child: Stack(
            fit: StackFit.expand,
            children: [
              RawMagnifier(
                size: const Size.square(_magnifierSize),
                magnificationScale: 3,
                // Where the lens looks, from its own centre: at the finger.
                focalPointOffset: Offset(
                  at.dx - left - half,
                  at.dy - (top + half),
                ),
                // No shadow in the decoration: the magnifier paints it over
                // the lens, so it would tint the photo (QA 1.3.0, F3).
                decoration: const MagnifierDecoration(
                  shape: CircleBorder(
                    side: BorderSide(color: Color(0xFFFFFFFF), width: 3),
                  ),
                ),
              ),
              // A thin dark line just inside the white rim, so the lens still
              // stands out on a light photo without tinting what it shows.
              Padding(
                padding: const EdgeInsets.all(3),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0x66000000),
                      width: 1,
                    ),
                  ),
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

  /// Back, the arrow and «Cancelar» all land here when colors are picked and
  /// not used: they are thrown away only if the person says so (QA 1.3.0, F6).
  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (_) => const _DiscardDialog(),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope<List<OkLch>>(
    // Nothing picked, nothing to lose: back leaves at once. «Usar» pops with
    // the colors, which this does not stand in the way of.
    canPop: _palette.isEmpty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _confirmDiscard();
    },
    child: _buildScreen(context),
  );

  Widget _buildScreen(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    final picked = _picked;
    // With large system text two buttons side by side leave no room for a
    // whole word, so they stack, the main one first.
    final large = MediaQuery.textScalerOf(context).scale(15) > 17.5;
    final cancelButton = PButton(
      primary: false,
      label: l10n.cancel,
      onPressed: () => Navigator.of(context).maybePop(),
    );
    final useButton = PButton(
      label: l10n.photoUsePalette,
      onPressed: _palette.isEmpty
          ? null
          : () => Navigator.of(context).pop(List<OkLch>.unmodifiable(_palette)),
    );
    return Scaffold(
      backgroundColor: t.page,
      body: LayoutBuilder(
        builder: (context, body) => Stack(
          key: _bodyKey,
          fit: StackFit.expand,
          children: [
            Column(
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
                _PaletteStrip(colors: _palette, onRemove: _removeAt),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final box = constraints.biggest;
                      final rect = _fit(box);
                      return Semantics(
                        image: true,
                        label: l10n.photoImageLabel,
                        child: Listener(
                          key: const ValueKey('photo-area'),
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (e) {
                            if (_pointer != null) return;
                            _pointer = e.pointer;
                            _pick(e.localPosition, box, e.position);
                          },
                          onPointerMove: (e) {
                            if (e.pointer == _pointer) {
                              _pick(e.localPosition, box, e.position);
                            }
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
                              // Hidden while the loupe is open: the loupe would
                              // magnify the marker and cover the photo it shows.
                              if (!_magnifying)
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
                                            : colorOf(picked)
                                                  .withValues(alpha: 0.9),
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
                  // The card never takes more than half the screen, and less with
                  // large text, where the strip of the palette takes room too: it
                  // scrolls and the photo keeps its room.
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: media.size.height * (large ? 0.4 : 0.5),
                    ),
                    // The colors scroll; the buttons stay at the foot of the card,
                    // where the thumb is, whatever the size of the text.
                    child: PCard(
                      bordered: true,
                      padding: EdgeInsets.zero,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Flexible(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // The height of the color on the finger is kept even
                                  // when there is none, so the photo does not move under
                                  // the finger that touches it first.
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: large ? 96 : 48,
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: picked != null
                                          ? _Candidate(
                                              color: picked,
                                              added: _indexOf(picked) >= 0,
                                              full: _full,
                                              stacked: large,
                                              onAdd: () => _add(picked),
                                            )
                                          : Text(
                                              _full
                                                  ? l10n.photoPaletteFull
                                                  : _swatches.isEmpty
                                                  ? l10n.photoHint
                                                  : l10n.photoHintSwatches,
                                              style: PasteliaText.caption(t),
                                            ),
                                    ),
                                  ),
                                  // Why «Añadir» is off. Its room is always taken, so
                                  // the card keeps its height and the photo does not
                                  // change size under the finger when the palette
                                  // fills up (QA 1.3.0, F4).
                                  _FullNotice(
                                    message: l10n.photoPaletteFull,
                                    visible:
                                        picked != null &&
                                        _full &&
                                        _indexOf(picked) < 0,
                                  ),
                                  if (_swatches.isNotEmpty) ...[
                                    const SizedBox(height: PasteliaSpace.sm),
                                    Semantics(
                                      header: true,
                                      child: Text(
                                        l10n.photoSwatchesTitle,
                                        style: PasteliaText.style(
                                          12,
                                          16,
                                          600,
                                          t.ink,
                                        ),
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
                                          for (final (i, color)
                                              in _swatches.indexed)
                                            _PhotoSwatch(
                                              key: ValueKey('photo-swatch-$i'),
                                              color: color,
                                              label: l10n.photoSwatchLabel(
                                                i + 1,
                                                _swatches.length,
                                                colorNameLabel(l10n, color),
                                                toHex(color),
                                              ),
                                              selected: _indexOf(color) >= 0,
                                              // A full palette takes no more: the swatches
                                              // that are not in it wait for a free slot.
                                              enabled:
                                                  _indexOf(color) >= 0 ||
                                                  !_full,
                                              onTap: () => _toggle(color),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                            child: large
                                ? Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      useButton,
                                      const SizedBox(height: PasteliaSpace.xs),
                                      cancelButton,
                                    ],
                                  )
                                : Row(
                                    children: [
                                      Expanded(child: cancelButton),
                                      const SizedBox(width: PasteliaSpace.xs),
                                      Expanded(child: useButton),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_magnifying && _fingerInBody != null)
              _magnifier(_fingerInBody!, body.biggest, media.padding),
          ],
        ),
      ),
    );
  }
}

/// Asks before the colors picked from the photo are thrown away.
class _DiscardDialog extends StatelessWidget {
  const _DiscardDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return AlertDialog(
      title: Text(l10n.photoDiscardTitle),
      content: Text(l10n.photoDiscardBody),
      actions: [
        // The safe answer first and the one the keyboard lands on.
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.photoDiscardKeep),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.photoDiscardConfirm),
        ),
      ],
    );
  }
}

/// «Your palette is full…» under the color on the finger. When it is not shown
/// it leaves a blank of the same height (and nothing for a screen reader), so
/// showing and hiding it never resizes the card, and with it the photo.
class _FullNotice extends StatelessWidget {
  const _FullNotice({required this.message, required this.visible});

  final String message;
  final bool visible;

  static const _top = 6.0;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final style = PasteliaText.caption(t);
    if (visible) {
      return Padding(
        padding: const EdgeInsets.only(top: _top),
        child: Semantics(
          liveRegion: true,
          child: Text(message, style: style),
        ),
      );
    }
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: message, style: style),
          textDirection: direction,
          textScaler: scaler,
        )..layout(maxWidth: constraints.maxWidth);
        final height = painter.height;
        painter.dispose();
        return SizedBox(height: _top + height);
      },
    );
  }
}

/// The palette so far: four slots in a row under the title, each chosen color
/// a button that removes it, the empty ones dashed. The count is read aloud
/// when it changes.
class _PaletteStrip extends StatelessWidget {
  const _PaletteStrip({required this.colors, required this.onRemove});

  final List<OkLch> colors;
  final ValueChanged<int> onRemove;

  static const _height = 48.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PasteliaSpace.edge,
        PasteliaSpace.xxs,
        PasteliaSpace.edge,
        PasteliaSpace.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.photoPaletteTitle,
                    style: PasteliaText.style(12, 16, 600, t.ink),
                  ),
                ),
              ),
              const SizedBox(width: PasteliaSpace.xs),
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.colorsCount(colors.length, PhotoPickScreen.maxColors),
                  style: PasteliaText.style(13, 20, 500, t.inkSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Semantics(
            container: true,
            explicitChildNodes: true,
            child: Row(
              children: [
                for (var i = 0; i < PhotoPickScreen.maxColors; i++) ...[
                  if (i > 0) const SizedBox(width: PasteliaSpace.xs),
                  Expanded(
                    child: i < colors.length
                        ? _PaletteChip(
                            key: ValueKey('photo-palette-$i'),
                            color: colors[i],
                            label: l10n.photoPaletteRemove(
                              i + 1,
                              colorNameLabel(l10n, colors[i]),
                              toHex(colors[i]),
                            ),
                            onTap: () => onRemove(i),
                          )
                        : ExcludeSemantics(
                            child: Container(
                              height: _height,
                              decoration: DashedBorder(
                                t.inkSecondary,
                                radius: PasteliaRadius.chip,
                              ),
                            ),
                          ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A color of the palette: its fill, with a cross that says a tap removes it,
/// and a ring outside when the keyboard is on it.
class _PaletteChip extends StatefulWidget {
  const _PaletteChip({
    super.key,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final OkLch color;
  final String label;
  final VoidCallback onTap;

  @override
  State<_PaletteChip> createState() => _PaletteChipState();
}

class _PaletteChipState extends State<_PaletteChip> {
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
    return Semantics(
      container: true,
      button: true,
      label: widget.label,
      child: SizedBox(
        height: _PaletteStrip._height,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            Material(
              color: fill,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(color: t.wallpaperEdge),
              ),
              child: InkWell(
                onTap: widget.onTap,
                onFocusChange: (focused) => setState(() => _focused = focused),
                customBorder: RoundedRectangleBorder(borderRadius: radius),
                child: Center(
                  child: PIcon(
                    PIcons.close,
                    size: 18,
                    color: mark,
                    strokeWidth: 2.2,
                  ),
                ),
              ),
            ),
            if (_focused)
              Positioned(
                left: -4,
                right: -4,
                top: -4,
                bottom: -4,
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

/// The color under the finger: its sample, HEX and name, and the button that
/// puts it in the palette. With large text the button goes under the color.
class _Candidate extends StatelessWidget {
  const _Candidate({
    required this.color,
    required this.added,
    required this.full,
    required this.stacked,
    required this.onAdd,
  });

  final OkLch color;
  final bool added;
  final bool full;
  final bool stacked;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final info = Semantics(
      liveRegion: true,
      container: true,
      label: l10n.photoPickedLabel(colorNameLabel(l10n, color), toHex(color)),
      excludeSemantics: true,
      child: Row(
        children: [
          PSwatch(colorOf(color), size: 36, radius: 4),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  toHex(color),
                  style: PasteliaText.style(17, 22, 700, t.ink),
                ),
                Text(
                  colorNameLabel(l10n, color),
                  style: PasteliaText.caption(t),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final button = PButton(
      primary: false,
      height: 48,
      icon: added ? PIcons.check : PIcons.plus,
      label: added ? l10n.photoAdded : l10n.photoAdd,
      semanticsLabel: added ? l10n.photoAdded : l10n.photoAddLabel,
      onPressed: added || full ? null : onAdd,
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          info,
          const SizedBox(height: PasteliaSpace.xs),
          button,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: info),
        const SizedBox(width: PasteliaSpace.xs),
        button,
      ],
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
    required this.enabled,
    required this.onTap,
  });

  final OkLch color;
  final String label;
  final bool selected;

  /// False for a swatch that cannot be added now: the palette is full.
  final bool enabled;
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
      enabled: widget.enabled,
      selected: widget.selected,
      label: widget.label,
      child: Opacity(
        opacity: widget.enabled ? 1 : 0.45,
        child: SizedBox.square(
          dimension: 48,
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
                  onTap: widget.enabled ? widget.onTap : null,
                  onFocusChange: (focused) =>
                      setState(() => _focused = focused),
                  customBorder: RoundedRectangleBorder(borderRadius: radius),
                  child: widget.selected
                      ? Center(
                          child: PIcon(PIcons.check, size: 22, color: mark),
                        )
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
      ),
    );
  }
}
