import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/render/style_renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'concurrent loads can retry and distinct styles share the recovered noise',
    () async {
      final createNoise = StyleRenderer.debugCreateNoise;
      addTearDown(() => StyleRenderer.debugCreateNoise = createNoise);
      final started = Completer<void>();
      final pendingNoise = Completer<ui.Image>();
      var attempts = 0;
      StyleRenderer.debugCreateNoise = () {
        if (++attempts == 1) {
          started.complete();
          return pendingNoise.future;
        }
        return createNoise();
      };

      final error = StateError('noise creation failed');
      final first = expectLater(
        StyleRenderer.load('malla'),
        throwsA(same(error)),
      );
      await started.future;
      final concurrent = expectLater(
        MallaRenderer.load(),
        throwsA(same(error)),
      );
      expect(attempts, 1);
      pendingNoise.completeError(error);
      await Future.wait([first, concurrent]);

      final [malla, papel] = await Future.wait([
        StyleRenderer.load('malla'),
        StyleRenderer.load('papel', engineVersion: 1),
      ]);
      expect(papel, isNot(same(malla)));
      expect(attempts, 2);
      expect(await StyleRenderer.load('malla', engineVersion: 1), same(malla));
      await MallaRenderer.load();
      expect(attempts, 2);
    },
  );
}
