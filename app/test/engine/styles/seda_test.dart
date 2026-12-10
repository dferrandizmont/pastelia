import 'style_cases.dart';

void main() {
  testStyle(
    id: 'seda',
    prefix: 'se1',
    paletteSlots: (uniforms) => uniforms.getRange(5, 32), // nine ramp slots
  );
}
