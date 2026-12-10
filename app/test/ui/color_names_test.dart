import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/user_color.dart';
import 'package:pastelia/ui/color_names.dart';

void main() {
  ({ColorName name, ColorShade shade}) of(int r, int g, int b) =>
      describeColor(fromRgb(r, g, b));

  test('names the plain colors', () {
    expect(of(255, 255, 255).name, ColorName.white);
    expect(of(0, 0, 0).name, ColorName.black);
    expect(of(128, 128, 128), (name: ColorName.gray, shade: ColorShade.normal));
    expect(of(255, 0, 0).name, ColorName.red);
    expect(of(255, 165, 0).name, ColorName.orange);
    expect(of(255, 255, 0).name, ColorName.yellow);
    expect(of(0, 160, 60).name, ColorName.green);
    expect(of(0, 200, 200).name, ColorName.turquoise);
    expect(of(40, 100, 220).name, ColorName.blue);
    expect(of(140, 90, 220).name, ColorName.violet);
    expect(of(200, 40, 160).name, ColorName.magenta);
    expect(of(139, 90, 43).name, ColorName.brown);
  });

  test('tells light from dark', () {
    expect(of(255, 192, 203), (name: ColorName.pink, shade: ColorShade.light));
    expect(of(244, 167, 167).name, ColorName.pink);
    expect(of(10, 50, 140), (name: ColorName.blue, shade: ColorShade.dark));
    expect(of(210, 210, 210).shade, ColorShade.light);
    expect(of(70, 70, 70).shade, ColorShade.dark);
  });

  test('every color has a name, whatever its hue', () {
    for (var h = 0.0; h < 360; h += 7) {
      for (final l in [0.2, 0.5, 0.8, 0.95]) {
        expect(describeColor(OkLch(l, 0.1, h)), isNotNull);
      }
    }
    // The hue wraps: 365 degrees is 5.
    expect(
      describeColor(const OkLch(0.8, 0.1, 365)),
      describeColor(const OkLch(0.8, 0.1, 5)),
    );
  });
}
