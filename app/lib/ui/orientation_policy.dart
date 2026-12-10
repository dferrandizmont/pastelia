import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Phones stay upright; tablets and wide windows turn freely. The detail card
/// is made for a tall screen, and a phone held wide leaves it a few lines.
List<DeviceOrientation> orientationsFor(Size logical) =>
    logical.shortestSide < 600
    ? const [DeviceOrientation.portraitUp]
    : const [];

/// Tells the system which orientations to allow, from the size of the screen
/// under it. A foldable that opens past 600 dp is released again. Outside the
/// real app nothing is passed, so it never touches the platform in tests.
class OrientationPolicy extends StatefulWidget {
  const OrientationPolicy({
    super.key,
    required this.onChanged,
    required this.child,
  });

  /// Called with the allowed orientations: empty means all of them.
  final ValueChanged<List<DeviceOrientation>>? onChanged;
  final Widget child;

  /// What the real app passes.
  static void setSystem(List<DeviceOrientation> orientations) {
    // An empty list is ignored by the platform: ask for all four.
    SystemChrome.setPreferredOrientations(
      orientations.isEmpty ? DeviceOrientation.values : orientations,
    );
  }

  @override
  State<OrientationPolicy> createState() => _OrientationPolicyState();
}

class _OrientationPolicyState extends State<OrientationPolicy> {
  List<DeviceOrientation>? _last;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final orientations = orientationsFor(MediaQuery.sizeOf(context));
    if (_last != null &&
        _last!.length == orientations.length &&
        _last!.every(orientations.contains)) {
      return;
    }
    _last = orientations;
    widget.onChanged?.call(orientations);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
