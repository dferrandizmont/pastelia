import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../engine/oklab.dart';
import '../../engine/recipe.dart';
import '../../engine/user_color.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/photo_color_source.dart' show isCloudPhotoError;
import '../theme/app_theme.dart';
import '../labels.dart';
import '../theme/color_utils.dart';
import '../theme/tokens.dart';
import '../widgets/color_wheel.dart';
import '../widgets/controls.dart';
import '../widgets/dashed_border.dart';
import '../widgets/icons.dart';
import '../widgets/launcher_preview.dart';
import '../widgets/wallpaper_view.dart';
import 'photo_pick_screen.dart';
import 'suggestions_screen.dart';

typedef ColorEdits = ({
  List<OkLch> colors,
  List<double> levels,
  List<OkLch>? suggestedColors,
});

/// «Tus colores»: from one to four colors the user types, picks on a wheel or
/// reads from a photo (one or a whole palette), each shown next to its pastel. Pops with the chosen
/// recipe and passes the confirmed editor inputs to the detail.
class ColorsScreen extends StatefulWidget {
  const ColorsScreen({
    super.key,
    required this.recipe,
    this.edits,
    this.onConfirm,
  });

  final Recipe recipe;
  final ColorEdits? edits;
  final ValueChanged<ColorEdits>? onConfirm;

  static const maxColors = 4;
  static const defaultPastel = 0.6;

  @override
  State<ColorsScreen> createState() => _ColorsScreenState();
}

class _ColorsScreenState extends State<ColorsScreen> {
  late final ColorEdits _initial = widget.edits ?? _defaultEdits();
  late final List<OkLch> _colors = [..._initial.colors];
  late final List<double> _pastel = [..._initial.levels];
  late final _field = TextEditingController(text: toHex(_colors.first));
  var _selected = 0;
  var _invalid = false;
  // Typing an RGB: `200` is not a color yet, whatever it would be as hex.
  var _unfinished = false;
  var _photoProblem = _PhotoProblem.none;

  bool get _blocked => _invalid || _unfinished;

  @override
  void dispose() {
    _photoRequest++;
    _field.dispose();
    super.dispose();
  }

  OkLch get _current => _colors[_selected];

  static String _rgbOf(OkLch color) {
    final (r: r, g: g, b: b) = toRgb(color);
    return '$r, $g, $b';
  }

  ColorEdits _defaultEdits() {
    final colors = widget.recipe.effectivePalette.take(3).toList();
    return (
      colors: colors,
      levels: List.filled(colors.length, ColorsScreen.defaultPastel),
      suggestedColors: null,
    );
  }

  // The engine derives these swatches from the source colors and their levels.
  ColorEdits? _swatchesFor;
  List<OkLch> _swatchesCache = const [];

  ColorEdits _snapshot() => (
    colors: List.unmodifiable(_colors),
    levels: List.unmodifiable(_pastel),
    suggestedColors: _initial.suggestedColors,
  );

  bool _sameInputs(ColorEdits edits) {
    if (edits.colors.length != _colors.length) return false;
    for (var i = 0; i < _colors.length; i++) {
      final a = edits.colors[i];
      final b = _colors[i];
      if (a.l != b.l ||
          a.c != b.c ||
          a.h != b.h ||
          edits.levels[i] != _pastel[i]) {
        return false;
      }
    }
    return true;
  }

  List<OkLch> get _swatches {
    final previous = _swatchesFor;
    if (previous == null || !_sameInputs(previous)) {
      final suggested = _initial.suggestedColors;
      _swatchesCache = suggested != null && _colors.any(suggested.contains)
          ? paletteFromSuggestionLevels(
              _colors,
              _pastel,
              suggestedColors: suggested,
              initialLevel: ColorsScreen.defaultPastel,
            )
          : paletteFromUserColorLevels(_colors, _pastel);
      _swatchesFor = _snapshot();
    }
    return _swatchesCache;
  }

  Recipe get _preview => _sameInputs(_initial)
      ? widget.recipe
      : widget.recipe.copyWith(paletteOverride: _swatches);

  void _confirm(Recipe recipe, {ColorEdits? edits}) {
    widget.onConfirm?.call(edits ?? _snapshot());
    Navigator.of(context).pop(recipe);
  }

  void _showColor(int index) => setState(() {
    _edit++;
    _selected = index;
    _field.text = toHex(_colors[index]);
    _invalid = false;
    _unfinished = false;
    _photoProblem = _PhotoProblem.none;
  });

  void _setColor(OkLch color) => setState(() {
    _colors[_selected] = color;
    _field.text = toHex(color);
    _invalid = false;
    _unfinished = false;
    _photoProblem = _PhotoProblem.none;
  });

  void _onField(String text) {
    final typed = readTypedColor(text);
    setState(() {
      _invalid = typed.kind == TypedColor.invalid;
      _unfinished = typed.kind == TypedColor.unfinished;
      if (typed.color case final color?) {
        _colors[_selected] = color;
        _photoProblem = _PhotoProblem.none;
      }
    });
  }

  /// Done on the keyboard: the text is final, so `200` is the hex it can be.
  void _onSubmitted(String text) {
    final parsed = parseUserColor(text);
    setState(() {
      _invalid = parsed == null;
      _unfinished = false;
      if (parsed != null) {
        _colors[_selected] = parsed;
        _field.text = toHex(parsed);
      }
    });
  }

  void _add() {
    if (_colors.length >= ColorsScreen.maxColors) return;
    setState(() {
      _edit++;
      final last = _colors.last;
      _colors.add(OkLch(last.l, last.c, (last.h + 70) % 360).fitSrgb());
      _pastel.add(_pastel.last);
      _selected = _colors.length - 1;
      _field.text = toHex(_colors[_selected]);
      _invalid = false;
      _unfinished = false;
      _photoProblem = _PhotoProblem.none;
    });
  }

  void _remove() {
    if (_colors.length <= 1) return;
    setState(() {
      _edit++;
      _colors.removeAt(_selected);
      _pastel.removeAt(_selected);
      _selected = math.min(_selected, _colors.length - 1);
      _field.text = toHex(_colors[_selected]);
      _invalid = false;
      _unfinished = false;
      _photoProblem = _PhotoProblem.none;
    });
  }

  /// What «Usar esta paleta» brings back. One color goes where a color from
  /// the photo has always gone: into the slot being edited. Two or more are a
  /// palette: they replace the colors on the screen, each at the usual pastel
  /// level, and the first one is the one in the field. The user can still leave
  /// without confirming to get the old colors back.
  void _setPhotoColors(List<OkLch> picked) {
    if (picked.length == 1) return _setColor(picked.first);
    setState(() {
      _edit++;
      _colors
        ..clear()
        ..addAll(picked.take(ColorsScreen.maxColors));
      _pastel
        ..clear()
        ..addAll(List.filled(_colors.length, ColorsScreen.defaultPastel));
      _selected = 0;
      _field.text = toHex(_colors.first);
      _invalid = false;
      _unfinished = false;
      _photoProblem = _PhotoProblem.none;
    });
  }

  Future<void> _wheel() async {
    _photoRequest++;
    final color = await showPastelSheet<OkLch>(
      context,
      builder: (_) => _WheelSheet(initial: _current.fitSrgb()),
    );
    if (color != null && mounted) _setColor(color);
  }

  /// Bumps whenever the colors being edited change under a pending request:
  /// another slot chosen, one added or removed.
  var _edit = 0;
  var _photoRequest = 0;

  Future<void> _photo() async {
    final source = AppScope.of(context).photoColors;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    final request = ++_photoRequest;
    final edit = _edit;
    // The answer is only wanted while this very request is the latest, the
    // same color is being edited and this screen is the one in front: not
    // while it is leaving, nor with a sheet or another screen on top.
    bool stale() =>
        !mounted ||
        request != _photoRequest ||
        edit != _edit ||
        !(route?.isCurrent ?? true);
    setState(() => _photoProblem = _PhotoProblem.none);
    try {
      final image = await source.pickPhoto();
      if (image == null) return;
      if (stale()) {
        // Nobody is waiting for it any more.
        image.dispose();
        return;
      }
      // From here the picker screen owns the image and disposes it.
      final colors = await navigator.push<List<OkLch>>(
        fadeRoute((_) => PhotoPickScreen(image: image, source: source)),
      );
      if (colors != null && colors.isNotEmpty && !stale()) {
        _setPhotoColors(colors);
      }
    } on Object catch (error) {
      if (!stale()) {
        setState(
          () => _photoProblem = isCloudPhotoError(error)
              ? _PhotoProblem.cloud
              : _PhotoProblem.other,
        );
      }
    }
  }

  Future<void> _suggestions() async {
    _photoRequest++;
    final result = await Navigator.of(context).push<Recipe>(
      fadeRoute(
        (_) => SuggestionsScreen(recipe: widget.recipe, color: _current),
      ),
    );
    if (result == null || !mounted) return;
    final colors = result.paletteOverride!;
    _confirm(
      result,
      edits: (
        colors: colors,
        levels: List.unmodifiable([
          for (final _ in colors) ColorsScreen.defaultPastel,
        ]),
        suggestedColors: colors,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    final side = PBottomCard.sideInset(context);
    final count = _colors.length;
    final index = _selected + 1;
    final swatches = _swatches;
    final pair = swatches[_selected];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: wallpaperOverlayStyle,
      child: Scaffold(
        backgroundColor: t.placeholder,
        resizeToAvoidBottomInset: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Every change shows at once: no cross-fade while the user drags.
            WallpaperView(recipe: _preview, fade: false),
            Positioned(
              top: top + 60,
              left: 0,
              right: 0,
              child: const ExcludeSemantics(
                child: IgnorePointer(
                  child: LauncherPreview(clockSize: 72, showApps: false),
                ),
              ),
            ),
            // One column: the header takes the height it needs, with large text
            // too, and the tag and the card shrink to what is left under it. The
            // body already ends above the keyboard, so nothing slides under the
            // status bar or the Dynamic Island.
            Positioned.fill(
              top: top,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PasteliaSpace.edge,
                    ),
                    child: PScreenHeader(
                      title: l10n.yourColors,
                      onWallpaper: true,
                    ),
                  ),
                  const SizedBox(height: PasteliaSpace.xs),
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: EdgeInsets.fromLTRB(side, 0, side, 6),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: PTag(l10n.colorsPreviewTag(count)),
                            ),
                          ),
                          // Flexible: with the keyboard up the card shrinks to what
                          // is left.
                          Flexible(
                            child: PBottomCard(
                              maxHeightFactor: 0.78,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Semantics(
                                          header: true,
                                          child: Text(
                                            l10n.colorsHeading,
                                            style: PasteliaText.heading(t),
                                          ),
                                        ),
                                      ),
                                      Text(
                                        l10n.colorsCount(
                                          count,
                                          ColorsScreen.maxColors,
                                        ),
                                        style: PasteliaText.style(
                                          13,
                                          20,
                                          500,
                                          t.inkSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: PasteliaSpace.xs),
                                  _Slots(
                                    colors: _colors,
                                    swatches: swatches,
                                    selected: _selected,
                                    onSelect: _showColor,
                                    onAdd: count < ColorsScreen.maxColors
                                        ? _add
                                        : null,
                                  ),
                                  const SizedBox(height: PasteliaSpace.sm),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          l10n.colorFieldLabel(index),
                                          style: PasteliaText.style(
                                            12,
                                            16,
                                            600,
                                            t.ink,
                                          ),
                                        ),
                                      ),
                                      if (count > 1)
                                        Semantics(
                                          button: true,
                                          label: l10n.removeColor(index),
                                          excludeSemantics: true,
                                          onTap: _remove,
                                          child: InkWell(
                                            onTap: _remove,
                                            borderRadius: BorderRadius.circular(
                                              PasteliaRadius.chip,
                                            ),
                                            child: ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                minHeight: kMinTarget,
                                                minWidth: kMinTarget,
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                                child: Center(
                                                  child: Text(
                                                    l10n.removeColorShort,
                                                    style:
                                                        PasteliaText.style(
                                                          13,
                                                          18,
                                                          600,
                                                          t.ink,
                                                        ).copyWith(
                                                          decoration:
                                                              TextDecoration
                                                                  .underline,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _field,
                                          onChanged: _onField,
                                          onSubmitted: _onSubmitted,
                                          autocorrect: false,
                                          enableSuggestions: false,
                                          textInputAction: TextInputAction.done,
                                          keyboardType:
                                              TextInputType.visiblePassword,
                                          style: PasteliaText.style(
                                            16,
                                            22,
                                            600,
                                            t.ink,
                                          ),
                                          decoration: InputDecoration(
                                            isDense: false,
                                            errorText: _invalid
                                                ? l10n.colorFieldError
                                                : null,
                                            errorMaxLines: 3,
                                            helperText: l10n.colorFieldHelp(_rgbOf(_current)),
                                            helperStyle: PasteliaText.small(t),
                                            errorStyle: PasteliaText.style(
                                              12,
                                              16,
                                              500,
                                              Theme.of(context)
                                                  .colorScheme
                                                  .error,
                                            ),
                                            constraints: const BoxConstraints(
                                              minHeight: kMinTarget,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: PasteliaSpace.xs),
                                      Semantics(
                                        button: true,
                                        label: l10n.pickOnWheel,
                                        excludeSemantics: true,
                                        onTap: _wheel,
                                        child: SizedBox.square(
                                          dimension: kMinTarget,
                                          child: Material(
                                            color: Colors.transparent,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    PasteliaRadius.button,
                                                  ),
                                              side: BorderSide(
                                                color: t.ink,
                                                width: 1.5,
                                              ),
                                            ),
                                            child: InkWell(
                                              customBorder:
                                                  RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          PasteliaRadius.button,
                                                        ),
                                                  ),
                                              onTap: _wheel,
                                              child: const Center(
                                                child: _WheelGlyph(),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: PasteliaSpace.xs),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: PButton(
                                          primary: false,
                                          height: kMinTarget,
                                          icon: PIcons.photos,
                                          label: l10n.fromPhoto,
                                          onPressed: _photo,
                                        ),
                                      ),
                                      const SizedBox(width: PasteliaSpace.xs),
                                      Expanded(
                                        child: PButton(
                                          primary: false,
                                          height: kMinTarget,
                                          icon: PIcons.layers,
                                          label: l10n.suggestionsOpen,
                                          onPressed: _blocked
                                              ? null
                                              : _suggestions,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: switch (_photoProblem) {
                                      _PhotoProblem.none => Text(
                                        l10n.fromPhotoHelp,
                                        style: PasteliaText.small(t),
                                      ),
                                      _PhotoProblem.cloud => PStatusLine(
                                        message: l10n.photoInCloud,
                                        isError: true,
                                      ),
                                      _PhotoProblem.other => PStatusLine(
                                        message: l10n.photoFailed,
                                        isError: true,
                                      ),
                                    },
                                  ),
                                  const SizedBox(height: PasteliaSpace.sm),
                                  _Pair(color: _current, pastel: pair),
                                  const SizedBox(height: 6),
                                  _PastelSlider(
                                    index: index,
                                    color: _current,
                                    value: _pastel[_selected],
                                    onChanged: (v) =>
                                        setState(() => _pastel[_selected] = v),
                                  ),
                                  const SizedBox(height: 6),
                                  PButton(
                                    label: l10n.useColors(count),
                                    onPressed: _blocked
                                        ? null
                                        : () => _confirm(_preview),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Why the photo did not open: in iCloud and not downloadable, or any other.
enum _PhotoProblem { none, cloud, other }

/// The four slots: each color over its pastel, and a dashed «+» slot.
class _Slots extends StatelessWidget {
  const _Slots({
    required this.colors,
    required this.swatches,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
  });

  final List<OkLch> colors;
  final List<OkLch> swatches;
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Row(
        children: [
          for (var i = 0; i < ColorsScreen.maxColors; i++) ...[
            if (i > 0) const SizedBox(width: PasteliaSpace.xs),
            Expanded(
              child: i < colors.length
                  ? _Slot(
                      color: colors[i],
                      pastel: swatches[i],
                      label: l10n.colorSlotLabel(
                        i + 1,
                        toHex(colors[i]),
                        toHex(swatches[i]),
                      ),
                      selected: i == selected,
                      onTap: () => onSelect(i),
                    )
                  : i == colors.length && onAdd != null
                  ? Semantics(
                      container: true,
                      button: true,
                      label: l10n.addColor,
                      excludeSemantics: true,
                      onTap: onAdd,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onAdd,
                        child: Container(
                          height: 56,
                          decoration: DashedBorder(
                            t.ink,
                            radius: PasteliaRadius.chip,
                          ),
                          alignment: Alignment.center,
                          child: PIcon(PIcons.plus, size: 22, color: t.ink),
                        ),
                      ),
                    )
                  : const SizedBox(height: 56),
            ),
          ],
        ],
      ),
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({
    required this.color,
    required this.pastel,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final OkLch color;
  final OkLch pastel;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: SizedBox(
            height: 50,
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(PasteliaRadius.chip),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: ColoredBox(color: colorOf(color))),
                      Expanded(child: ColoredBox(color: colorOf(pastel))),
                    ],
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          PasteliaRadius.chip,
                        ),
                        border: Border.all(color: t.wallpaperEdge),
                      ),
                    ),
                  ),
                ),
                if (selected)
                  Positioned(
                    left: -5,
                    right: -5,
                    top: -5,
                    bottom: -5,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: t.ink, width: 2),
                          borderRadius: BorderRadius.circular(
                            PasteliaRadius.chip + 1,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// «Tu color → Su pastel».
class _Pair extends StatelessWidget {
  const _Pair({required this.color, required this.pastel});

  final OkLch color;
  final OkLch pastel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    Widget box(String title, OkLch value) {
      final fill = colorOf(value);
      final ink = readableOn(
        fill,
        light: PasteliaTokens.light.surface,
        dark: PasteliaTokens.light.ink,
      );
      return Expanded(
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(PasteliaRadius.chip),
            border: Border.all(color: t.wallpaperEdge),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: PasteliaText.style(12, 16, 600, ink)),
              Text(toHex(value), style: PasteliaText.style(12, 16, 600, ink)),
            ],
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      label:
          '${l10n.pairYours} ${toHex(color)}, ${l10n.pairPastel} ${toHex(pastel)}',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            box(l10n.pairYours, color),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(
                child: PIcon(PIcons.arrowRight, size: 20, color: t.ink),
              ),
            ),
            box(l10n.pairPastel, pastel),
          ],
        ),
      ),
    );
  }
}

/// «Menos pastel / Más pastel»: a gradient from the color to its most pastel
/// version, with a tall bar as the thumb.
class _PastelSlider extends StatelessWidget {
  const _PastelSlider({
    required this.index,
    required this.color,
    required this.value,
    required this.onChanged,
  });

  final int index;
  final OkLch color;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  l10n.pastelLess,
                  style: PasteliaText.style(12, 16, 600, t.ink),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  l10n.pastelMore,
                  textAlign: TextAlign.end,
                  style: PasteliaText.style(12, 16, 600, t.ink),
                ),
              ),
            ],
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 12,
            trackShape: _GradientTrack(
              colorOf(pastelize(color, 0)),
              colorOf(pastelize(color, 1)),
            ),
            thumbShape: _BarThumb(t.surface),
          ),
          child: Semantics(
            label: l10n.pastelLevelLabel(index),
            child: Slider(
              value: value,
              onChanged: onChanged,
              semanticFormatterCallback: (v) => percentLabel(context, v),
            ),
          ),
        ),
      ],
    );
  }
}

final class _GradientTrack extends SliderTrackShape {
  const _GradientTrack(this.from, this.to);

  final Color from;
  final Color to;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final height = sliderTheme.trackHeight ?? 12;
    final top = offset.dy + (parentBox.size.height - height) / 2;
    return Rect.fromLTWH(offset.dx + 4, top, parentBox.size.width - 8, height);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
    );
    // The color on the left, its most pastel version on the right.
    final paint = Paint()
      ..shader = LinearGradient(colors: [from, to]).createShader(rect);
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2)),
      paint,
    );
  }
}

final class _BarThumb extends SliderComponentShape {
  const _BarThumb(this.ring);

  final Color ring;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(8, 28);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final bar = Rect.fromCenter(center: center, width: 8, height: 28);
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(bar.inflate(2), const Radius.circular(4)),
      Paint()..color = ring,
    );
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(bar, const Radius.circular(2)),
      Paint()..color = sliderTheme.thumbColor!,
    );
  }
}

/// A small color wheel as the icon of the «rueda» button.
class _WheelGlyph extends StatelessWidget {
  const _WheelGlyph();

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: SizedBox.square(
      dimension: 26,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(
            colors: [
              Color(0xFFF4A7A7),
              Color(0xFFF4D8A0),
              Color(0xFFE8F0A0),
              Color(0xFFA8EBB8),
              Color(0xFFA5E6EE),
              Color(0xFFA9BBF4),
              Color(0xFFD9A9F0),
              Color(0xFFF4A7C9),
              Color(0xFFF4A7A7),
            ],
          ),
        ),
      ),
    ),
  );
}

class _WheelSheet extends StatefulWidget {
  const _WheelSheet({required this.initial});

  final OkLch initial;

  @override
  State<_WheelSheet> createState() => _WheelSheetState();
}

class _WheelSheetState extends State<_WheelSheet> {
  late OkLch _color = widget.initial;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(l10n.wheelTitle, style: PasteliaText.title(t)),
              ),
            ),
            PSwatch(colorOf(_color), size: 24, radius: 4),
            const SizedBox(width: 8),
            Text(toHex(_color), style: PasteliaText.rowStrong(t)),
          ],
        ),
        const SizedBox(height: PasteliaSpace.sm),
        Center(
          child: ColorWheel(
            color: _color,
            semanticsLabel: l10n.wheelLabel,
            onChanged: (c) => setState(() => _color = c),
          ),
        ),
        const SizedBox(height: PasteliaSpace.xs),
        Text(
          l10n.wheelLightness,
          style: PasteliaText.style(12, 16, 600, t.ink),
        ),
        Slider(
          value: _color.l.clamp(0.3, 0.97),
          min: 0.3,
          max: 0.97,
          semanticFormatterCallback: (v) => percentLabel(context, v),
          onChanged: (v) =>
              setState(() => _color = OkLch(v, _color.c, _color.h)),
        ),
        PButton(
          label: l10n.wheelUse,
          onPressed: () => Navigator.of(context).pop(_color.fitSrgb()),
        ),
      ],
    );
  }
}
