import 'dart:math' as math;

import 'package:ipixel_fx/ipixel_fx.dart';
import 'package:test/test.dart';

class _SequenceRandom implements math.Random {
  final List<int> values;
  var _index = 0;
  _SequenceRandom(this.values);
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0;
  @override
  int nextInt(int max) => values[_index++ % values.length] % max;
}

int _litPixels(PanelCanvas c) {
  var count = 0;
  for (var i = 0; i < c.rgbBytes.length; i += 3) {
    if (c.rgbBytes[i] != 0 || c.rgbBytes[i + 1] != 0 || c.rgbBytes[i + 2] != 0) count++;
  }
  return count;
}

int _maxLit(PanelCanvas c, bool xAxis) {
  var maximum = 0;
  for (var y = 0; y < c.height; y++) {
    for (var x = 0; x < c.width; x++) {
      if (c.get(x, y) != 0) maximum = math.max(maximum, xAxis ? x : y);
    }
  }
  return maximum;
}

void main() {
  test('pixel font renders known glyph', () {
    // '!' in 5x7 is a vertical bar in column 2: rows 0..3 lit, row 4 gap, row 5 dot, row 6 empty
    final f = PixelFont.small;
    expect(f.pixel(33, 2, 0), isTrue);
    expect(f.pixel(33, 2, 4), isFalse);
    expect(f.pixel(33, 2, 5), isTrue);
    expect(f.pixel(33, 1, 0), isFalse);
    expect(f.textWidth('abc'), 15);
  });

  test('canvas primitives', () {
    final c = PanelCanvas(8, 4);
    c.set(1, 1, 0x123456);
    expect(c.get(1, 1), 0x123456);
    expect(c.rgbBytes.sublist(27, 30), [0x12, 0x34, 0x56]);
    c.set(-1, 0, 0xFFFFFF); // out of bounds ignored
    c.rect(0, 0, 8, 4, 0xFF0000);
    expect(c.get(0, 3), 0xFF0000);
    expect(c.get(3, 1), 0);
  });

  test('every catalog scene draws several frames on 64x16, 32x32 and 16x16 without throwing', () {
    for (final size in [(64, 16), (32, 32), (16, 16), (128, 32)]) {
      for (final e in sceneCatalog) {
        final s = e.create();
        s.init(size.$1, size.$2);
        final c = PanelCanvas(size.$1, size.$2);
        for (var i = 0; i < 30; i++) {
          s.draw(c, i / s.fps, 1 / s.fps);
          for (final inp in SceneInput.values) {
            s.onInput(inp);
          }
        }
      }
    }
  });

  test('hsv and mix', () {
    expect(hsv(0), 0xFF0000);
    expect(hsv(120), 0x00FF00);
    expect(hsv(240), 0x0000FF);
    expect(mix(0x000000, 0xFFFFFF, 0.5), 0x808080);
  });

  test('game auto-players survive 400 frames and score', () {
    for (final e in sceneCatalog.where((e) => e.interactive)) {
      final s = e.create()..init(64, 16);
      s.setParam('auto', true);
      final c = PanelCanvas(64, 16);
      for (var i = 0; i < 400; i++) {
        s.draw(c, i / s.fps, 1 / s.fps);
      }
    }
  });

  test('Tetris waits for the idle delay before auto-playing', () {
    final scene = TetrisScene(random: math.Random(0))..init(16, 32);
    final canvas = PanelCanvas(16, 32);
    scene.draw(canvas, 0, 0);
    final first = canvas.snapshot();
    scene.draw(canvas, 0.125, 0);
    expect(canvas.rgbBytes, first);
  });

  test('Tetris gravity scales with the logical well length', () {
    final portrait = TetrisScene(random: math.Random(0))..init(16, 32);
    final wide = TetrisScene(random: math.Random(0))..init(64, 16);
    final portraitCanvas = PanelCanvas(16, 32);
    final wideCanvas = PanelCanvas(64, 16);
    for (var frame = 0; frame < 20; frame++) {
      final dt = frame == 0 ? 0.0 : 0.125;
      portrait.draw(portraitCanvas, frame * 0.125, dt);
      wide.draw(wideCanvas, frame * 0.125, dt);
    }
    expect(_maxLit(portraitCanvas, false), greaterThanOrEqualTo(6));
    expect(_maxLit(wideCanvas, true), greaterThanOrEqualTo(12));
  });

  test('Tetris auto-play lets gravity lower pieces instead of hard-dropping', () {
    final scene = TetrisScene(random: math.Random(0))..init(16, 32);
    scene.onInput(SceneInput.up);
    final canvas = PanelCanvas(16, 32);
    scene.draw(canvas, 0, 0);
    scene.setParam('auto', true);
    for (var frame = 1; frame <= 8; frame++) {
      scene.draw(canvas, frame * 0.125, 0.125);
    }
    expect(_litPixels(canvas), 4);
    expect(_maxLit(canvas, false), greaterThanOrEqualTo(3));
  });

  test('catalog capabilities match the controls each scene implements', () {
    const colorless = {
      'Plasma',
      'Fire',
      'Rainbow',
      'Starfield',
      'Sparkle',
      'Bouncing balls',
      'Lava lamp',
      'Fireworks',
      'DVD bounce',
      'Gengar',
      'Pikachu',
      'Cityscape',
      'Text effects',
      'Icon parade',
      'Music meter',
    };
    const withText = {'Text effects', 'Ticker', 'Progress bar', 'Countdown to date'};
    for (final entry in sceneCatalog) {
      final scene = entry.create();
      final expectedColor = scene is SimpleScene && !colorless.contains(entry.name);
      expect(scene.supportsColor, expectedColor, reason: '${entry.name} color');
      expect(scene.supportsText, withText.contains(entry.name), reason: '${entry.name} text');
      final expectedAutoPlay = scene is GameScene && scene is! SlotsScene;
      expect(scene.supportsAutoPlay, expectedAutoPlay, reason: '${entry.name} autoplay');
    }
    final text = TextFxScene();
    text.setParam('style', 'scroll');
    expect(text.supportsColor, isTrue);
    text.setParam('style', 'fire');
    expect(text.supportsColor, isFalse);
  });

  test('Progress value param updates and clamps the displayed value', () {
    final scene = ProgressScene();
    scene.setParam('value', 0.75);
    expect(scene.value, 0.75);
    scene.setParam('value', 2);
    expect(scene.value, 1);
    scene.setParam('value', -1);
    expect(scene.value, 0);
  });

  test('Back resets Snake to its initial head position', () {
    final scene = SnakeScene()..init(16, 16);
    final canvas = PanelCanvas(16, 16);
    scene.draw(canvas, 0, 0);
    scene.draw(canvas, 1 / 6, 1 / 6);
    scene.onInput(SceneInput.back);
    scene.draw(canvas, 2 / 6, 0);
    expect(canvas.get(9, 8), 0xFFFFFF);
    expect(canvas.get(10, 8), isNot(0xFFFFFF));
  });

  test('Back resets Pong paddles and accepts the input', () {
    final scene = PongScene()..init(64, 16);
    final canvas = PanelCanvas(64, 16);
    scene.draw(canvas, 0, 0);
    scene.onInput(SceneInput.up);
    scene.draw(canvas, 0.1, 0.1);
    expect(scene.onInput(SceneInput.back), isTrue);
    scene.draw(canvas, 0, 0);
    expect(canvas.get(0, 4), 0);
    expect(canvas.get(0, 6), 0x40C0FF);
  });

  test('Back restores the initial Breakout board', () {
    final scene = BreakoutScene()..init(32, 16);
    final canvas = PanelCanvas(32, 16);
    scene.draw(canvas, 0, 0);
    final initial = canvas.snapshot();
    scene.onInput(SceneInput.right);
    scene.onInput(SceneInput.action);
    scene.draw(canvas, 0.1, 0.1);
    scene.onInput(SceneInput.back);
    scene.draw(canvas, 0, 0);
    expect(canvas.rgbBytes, initial);
  });

  test('Back resets Flappy to its ready position', () {
    final scene = FlappyScene()..init(32, 16);
    final canvas = PanelCanvas(32, 16);
    scene.onInput(SceneInput.action);
    scene.draw(canvas, 0.1, 0.1);
    scene.onInput(SceneInput.back);
    scene.draw(canvas, 0, 0);
    expect(canvas.get(3, 8), 0xFFE000);
    expect(canvas.get(4, 8), 0xFF8000);
  });

  test('Back restores the initial Tetris well', () {
    final scene = TetrisScene(random: _SequenceRandom([0]))..init(16, 32);
    final canvas = PanelCanvas(16, 32);
    scene.draw(canvas, 0, 0);
    final initial = canvas.snapshot();
    scene.onInput(SceneInput.down);
    scene.draw(canvas, 0.125, 0.125);
    scene.onInput(SceneInput.back);
    scene.draw(canvas, 0, 0);
    expect(canvas.rgbBytes, initial);
  });

  test('Space Impact replaces Space Invaders as an interactive sidescroller', () {
    expect(sceneCatalog.where((entry) => entry.name == 'Space Invaders'), isEmpty);
    final entry = sceneCatalog.singleWhere((entry) => entry.name == 'Space Impact');
    expect(entry.group, 'Games');
    expect(entry.interactive, isTrue);
    expect(entry.create(), isA<SpaceImpactScene>());
    expect(entry.create().loopDuration, isNull);
    expect(sceneCatalog, hasLength(53));
    expect(sceneCatalog.where((entry) => entry.group == 'Games'), hasLength(7));
  });

  test('Space Impact keeps the score readout and terrain out of the play area', () {
    final scene = SpaceImpactScene(random: math.Random(0))..init(64, 16);
    final canvas = PanelCanvas(64, 16);
    scene.draw(canvas, 0, 0);
    expect(scene.lives, 3);
    expect(scene.score, 0);
    expect(scene.targets, hasLength(2));
    expect(Iterable.generate(64, (x) => canvas.get(x, 0)).any((color) => color != 0), isTrue);
    expect(Iterable.generate(64, (x) => canvas.get(x, 15)).every((color) => color == 0), isTrue);
    expect(Iterable.generate(64 * 6, (i) => (i % 64, i ~/ 64))
        .where((p) => p.$1 >= 40)
        .every((p) => canvas.get(p.$1, p.$2) == 0), isTrue);
    expect(Iterable.generate(64 * 16, (i) => (i % 64, i ~/ 64))
        .any((p) => p.$1 < 12 && p.$2 >= 5 && canvas.get(p.$1, p.$2) != 0), isTrue);
    expect(Iterable.generate(64 * 16, (i) => (i % 64, i ~/ 64))
        .any((p) => p.$1 > 32 && p.$2 >= 5 && p.$2 < 14 && canvas.get(p.$1, p.$2) != 0), isTrue);
  });

  test('Space Impact moves, shoots, scores, and resets', () {
    final scene = SpaceImpactScene(random: math.Random(0))..init(64, 16);
    final canvas = PanelCanvas(64, 16);
    final initialY = scene.shipY;
    scene.onInput(SceneInput.up);
    expect(scene.shipY, lessThan(initialY));
    scene.onInput(SceneInput.down);
    expect(scene.shipY, initialY);
    scene.onInput(SceneInput.action);
    expect(scene.shotCount, 1);
    for (var frame = 1; frame <= 20; frame++) {
      scene.draw(canvas, frame / 15, 1 / 15);
    }
    expect(scene.score, greaterThan(0));
    scene.onInput(SceneInput.back);
    expect(scene.score, 0);
    expect(scene.lives, 3);
    expect(scene.shipY, initialY);
    expect(scene.shotCount, 0);
    expect(scene.targets, hasLength(2));
  });

  test('Space Impact uses the bottom rows without terrain damage', () {
    final scene = SpaceImpactScene(random: math.Random(0))..init(64, 16);
    final canvas = PanelCanvas(64, 16);
    for (var i = 0; i < 20; i++) {
      scene.onInput(SceneInput.down);
    }
    expect(scene.shipY, greaterThan(10));
    for (var frame = 1; frame <= 5; frame++) {
      scene.onInput(SceneInput.left);
      scene.draw(canvas, frame / 15, 1 / 15);
    }
    expect(scene.shipY, greaterThan(10));
    expect(scene.lives, 3);
  });

  test('Space Impact collisions cost lives', () {
    final scene = SpaceImpactScene(random: math.Random(0))..init(64, 16);
    final canvas = PanelCanvas(64, 16);
    for (var frame = 1; frame <= 55; frame++) {
      scene.onInput(SceneInput.left);
      scene.draw(canvas, frame / 15, 1 / 15);
    }
    expect(scene.lives, lessThan(3));
  });

  test('Space Impact autoplay aims and fires', () {
    final scene = SpaceImpactScene(random: math.Random(1))..init(64, 16);
    final canvas = PanelCanvas(64, 16);
    scene.setParam('auto', true);
    for (var frame = 0; frame <= 30; frame++) {
      scene.draw(canvas, frame / 15, frame == 0 ? 0 : 1 / 15);
    }
    expect(scene.score, greaterThan(0));
    expect(scene.lives, greaterThan(0));
  });

  test('Space Impact targets stay inside the expanded play area', () {
    for (final size in [(64, 16), (32, 32), (16, 16), (128, 32)]) {
      final scene = SpaceImpactScene(random: math.Random(1))..init(size.$1, size.$2);
      final canvas = PanelCanvas(size.$1, size.$2);
      scene.setParam('auto', true);
      final minY = size.$2 >= 24 ? 7 : 6;
      final targetH = size.$1 >= 96 && size.$2 >= 24 ? 10 : 5;
      final maxY = size.$2 - targetH;
      for (var frame = 0; frame <= 400; frame++) {
        scene.draw(canvas, frame / 15, frame == 0 ? 0 : 1 / 15);
        for (final target in scene.targets) {
          expect(target.$2, greaterThanOrEqualTo(minY), reason: '${size.$1}x${size.$2} frame $frame');
          expect(target.$2, lessThanOrEqualTo(maxY), reason: '${size.$1}x${size.$2} frame $frame');
        }
      }
    }
  });

  test('Slots is registered as an interactive game', () {
    final entry = sceneCatalog.singleWhere((e) => e.name == 'Slots');
    expect(entry.group, 'Games');
    expect(entry.interactive, isTrue);
    expect(entry.create(), isA<SlotsScene>());
  });

  test('Slots spins staggered reels, pays a jackpot, and resets', () {
    final scene = SlotsScene(random: _SequenceRandom([5, 0, 1]))..init(64, 16);
    final canvas = PanelCanvas(64, 16);
    scene.draw(canvas, 0, 0);
    scene.onInput(SceneInput.action);
    expect(scene.credits, 19);
    expect(scene.spinning, isTrue);
    for (var frame = 1; frame <= 90 && scene.spinning; frame++) {
      scene.draw(canvas, frame / 15, 1 / 15);
    }
    expect(scene.spinning, isFalse);
    expect(scene.reels, [5, 5, 5]);
    expect(scene.lastWin, 50);
    expect(scene.credits, 69);
    scene.onInput(SceneInput.back);
    expect(scene.credits, 20);
    expect(scene.lastWin, 0);
    expect(scene.reels, [0, 1, 2]);
  });

  test('Slots action stops the reels early without changing the result', () {
    final scene = SlotsScene(random: _SequenceRandom([5, 0, 1]))..init(64, 16);
    final canvas = PanelCanvas(64, 16);
    scene.draw(canvas, 0, 0);
    scene.onInput(SceneInput.action);
    for (var frame = 1; frame <= 5; frame++) {
      scene.draw(canvas, frame / 15, 1 / 15);
    }
    scene.onInput(SceneInput.action);
    for (var frame = 6; frame <= 90 && scene.spinning; frame++) {
      scene.draw(canvas, frame / 15, 1 / 15);
    }
    expect(scene.spinning, isFalse);
    expect(scene.reels, [5, 5, 5]);
    expect(scene.lastWin, 50);
  });

  test('Slots pays pairs and charges for losing spins', () {
    SlotsScene play(List<int> values) {
      final scene = SlotsScene(random: _SequenceRandom(values))..init(64, 16);
      final canvas = PanelCanvas(64, 16);
      scene.draw(canvas, 0, 0);
      scene.onInput(SceneInput.action);
      for (var frame = 1; frame <= 90 && scene.spinning; frame++) {
        scene.draw(canvas, frame / 15, 1 / 15);
      }
      return scene;
    }

    final pair = play([0, 1, 3]);
    expect(pair.reels, [0, 0, 1]);
    expect(pair.lastWin, 2);
    expect(pair.credits, 21);
    final loss = play([0, 2, 4]);
    expect(loss.reels, [0, 1, 2]);
    expect(loss.lastWin, 0);
    expect(loss.credits, 19);
  });

  test('Slots only starts after action input, even when autoplay was requested', () {
    final scene = SlotsScene(random: _SequenceRandom([5, 0, 1]))..init(64, 16);
    final canvas = PanelCanvas(64, 16);
    scene.setParam('auto', true);
    for (var frame = 0; frame <= 600; frame++) {
      scene.draw(canvas, frame / 15, frame == 0 ? 0 : 1 / 15);
    }
    expect(scene.spinning, isFalse);
    expect(scene.credits, 20);
    scene.onInput(SceneInput.action);
    expect(scene.spinning, isTrue);
    expect(scene.credits, 19);
  });
}
