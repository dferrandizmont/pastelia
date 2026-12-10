import 'style_cases.dart';

void main() {
  testStyle(
    id: 'vidrio',
    prefix: 'vi1',
    paletteSlots: (uniforms) sync* {
      yield* uniforms.getRange(4, 10); // two backdrop colors
      yield* uniforms.getRange(54, 87); // eleven spots
    },
  );
}
