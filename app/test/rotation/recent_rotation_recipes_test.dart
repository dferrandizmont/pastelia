import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/platform/wallpaper_applier.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('recent-rotation-recipes-test');
  final messenger = binding.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('reads confirmed recipes in order and skips invalid entries', () async {
    final latest = Recipe(seed: 10, style: 'seda').toCode();
    final previous = Recipe(seed: 20).toCode();
    const path = '/data/user/0/es.pastelia.app/files/rotation/queue/frame.png';
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'recentRotationRecipes');
      expect(call.arguments, isNull);
      return [
        {'recipe': latest, 'pngPath': path},
        {'recipe': 'invalid', 'pngPath': path},
        null,
        42,
        {'recipe': 42},
        {'pngPath': path},
        {'recipe': previous, 'pngPath': 42},
        {'recipe': latest},
      ];
    });

    final recipes = await recentRotationRecipes(channel: channel);
    expect(recipes.map((entry) => entry.recipe.toCode()), [
      latest,
      previous,
      latest,
    ]);
    expect(recipes.map((entry) => entry.pngPath), [path, null, null]);
  });

  test('returns an empty list when the channel is unavailable', () async {
    expect(await recentRotationRecipes(channel: channel), isEmpty);
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'IO');
    });
    expect(await recentRotationRecipes(channel: channel), isEmpty);
  });
}
