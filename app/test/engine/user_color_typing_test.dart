import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/user_color.dart';

TypedColor kind(String text) => readTypedColor(text).kind;

void main() {
  group('a half-typed RGB is not read as hex', () {
    test(
      'one to three digits are unfinished, even when they are valid hex',
      () {
        for (final text in [
          '',
          '  ',
          '2',
          '20',
          '200',
          '255',
          '0',
          '000',
          '123',
          ' 200 ',
        ]) {
          final typed = readTypedColor(text);
          expect(typed.kind, TypedColor.unfinished, reason: text);
          expect(typed.color, isNull, reason: text);
        }
      },
    );

    test('the same digits with a # are hex at once', () {
      final typed = readTypedColor('#200');
      expect(typed.kind, TypedColor.color);
      expect(toHex(typed.color!), '#220000');
    });

    test('the start of an RGB waits for the rest', () {
      for (final text in [
        '200,',
        '200, ',
        '200,1',
        '200, 180',
        '200, 180,',
        '200 18',
        '200 180 ',
        'rgb(200',
        'rgb( 200, 18',
        'RGB(200,180,255',
        'rgb(',
        'rgb(  ',
        'rgb(200,',
        'rgb(200, 180,',
        'rgb(200,180,255',
        'r',
        'RG',
        'rgb',
        '200 , 180 ,',
      ]) {
        expect(kind(text), TypedColor.unfinished, reason: text);
        expect(readTypedColor(text).color, isNull, reason: text);
      }
    });

    test('a complete color is read as before', () {
      const cases = {
        '200,180,255': '#C8B4FF',
        '200 180 255': '#C8B4FF',
        'rgb(200, 180, 255)': '#C8B4FF',
        '220000': '#220000',
        '#fbc': '#FFBBCC',
        'fbc': '#FFBBCC',
        '300': '#330000',
      };
      for (final entry in cases.entries) {
        final typed = readTypedColor(entry.key);
        expect(typed.kind, TypedColor.color, reason: entry.key);
        expect(toHex(typed.color!), entry.value, reason: entry.key);
      }
    });

    test('what cannot become a color is invalid at once', () {
      for (final text in [
        'zzz',
        '1234',
        '12345',
        '256,1',
        '200,180,255,3',
        '200;180',
        '#12',
        '20,,',
        'rgb(200,180,255,1)',
        '200, 180, 255,',
        '1 2,3',
        '200 180, 255',
        'rgb(200 180',
        'rgb(200,180,255,',
        'rgb(200;',
        'rgb()',
        'rgb(300',
        'rgbx',
        '200 180 255 ,',
      ]) {
        expect(kind(text), TypedColor.invalid, reason: text);
        expect(readTypedColor(text).color, isNull, reason: text);
      }
    });

    test('the decision depends only on the text', () {
      for (final text in ['200', '200,', 'abc', '#220000', 'x']) {
        final a = readTypedColor(text);
        final b = readTypedColor(text);
        expect(a.kind, b.kind);
        expect(a.color?.l, b.color?.l);
        expect(a.color?.h, b.color?.h);
      }
    });
  });
}
