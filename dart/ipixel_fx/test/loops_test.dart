import 'package:ipixel_fx/ipixel_fx.dart';
import 'package:test/test.dart';

PanelCanvas _render(Scene scene, int width, int height, double t) {
  final canvas = PanelCanvas(width, height);
  scene.draw(canvas, t, 0.1);
  return canvas;
}

int _differences(PanelCanvas a, PanelCanvas b) {
  var differences = 0;
  for (var i = 0; i < a.rgbBytes.length; i++) {
    if (a.rgbBytes[i] != b.rgbBytes[i]) differences++;
  }
  return differences;
}

int _colorCount(PanelCanvas canvas, int color) {
  var count = 0;
  for (var i = 0; i < canvas.rgbBytes.length; i += 3) {
    final pixel = canvas.rgbBytes[i] << 16 | canvas.rgbBytes[i + 1] << 8 | canvas.rgbBytes[i + 2];
    if (pixel == color) count++;
  }
  return count;
}

List<int> _colorPositions(PanelCanvas canvas, Set<int> colors) {
  final positions = <int>[];
  for (var position = 0; position < canvas.width * canvas.height; position++) {
    final i = position * 3;
    final color = canvas.rgbBytes[i] << 16 | canvas.rgbBytes[i + 1] << 8 | canvas.rgbBytes[i + 2];
    if (colors.contains(color)) positions.add(position);
  }
  return positions;
}

void main() {
  test('new scenes are nonblank animated and exactly periodic', () {
    final entries = <(Scene, double)>[
      (BeachScene(), 2),
      (BoatsScene(), 2),
      (SurferScene(), 1.5),
      (GengarScene(), 3.4),
      (PikachuScene(), 3.6),
      (CityscapeScene(), 2),
      (PlaneScene(), 2),
      (SpaceInvadersScene(), 0.85),
    ];
    for (final entry in entries) {
      final scene = entry.$1;
      final period = scene.loopDuration!.inMicroseconds / 1e6;
      scene.init(64, 16);
      final first = _render(scene, 64, 16, 0);
      final middle = _render(scene, 64, 16, entry.$2);
      final next = _render(scene, 64, 16, period);
      expect(first.rgbBytes.any((channel) => channel != 0), isTrue, reason: scene.name);
      expect(_differences(first, middle), greaterThan(0), reason: scene.name);
      expect(next.rgbBytes, first.rgbBytes, reason: scene.name);
    }
  });

  test('Gengar close-up keeps its grin while its red eyes double blink', () {
    final scene = GengarScene()..init(64, 16);
    final open = _render(scene, 64, 16, 0);
    final firstBlink = _render(scene, 64, 16, 3.4);
    final betweenBlinks = _render(scene, 64, 16, 3.6);
    final secondBlink = _render(scene, 64, 16, 3.75);
    final next = _render(scene, 64, 16, 4);
    const red = 0xFF0000;
    expect(_colorCount(open, 0x2C0A4A), greaterThan(0));
    expect(_colorCount(open, red), greaterThan(0));
    expect(_colorCount(firstBlink, red), 0);
    expect(_colorCount(firstBlink, 0x801018), greaterThan(0));
    expect(_colorCount(betweenBlinks, red), greaterThan(0));
    expect(_colorCount(secondBlink, red), 0);
    expect(_colorCount(secondBlink, 0x801018), greaterThan(0));
    final mouthStart = 12 * 64 * 3;
    expect(firstBlink.rgbBytes.sublist(mouthStart), open.rgbBytes.sublist(mouthStart));
    expect(secondBlink.rgbBytes.sublist(mouthStart), open.rgbBytes.sublist(mouthStart));
    expect(next.rgbBytes, open.rgbBytes);
  });

  test('Pikachu blinks early and repeatedly while keeping its cheeks', () {
    final scene = PikachuScene()..init(64, 16);
    final open = _render(scene, 64, 16, 0);
    final earlyBlink = _render(scene, 64, 16, 0.9);
    final middleBlink = _render(scene, 64, 16, 2.3);
    final lateBlink = _render(scene, 64, 16, 3.6);
    final next = _render(scene, 64, 16, 4);
    expect(_colorCount(open, 0xFFD830), greaterThan(0));
    expect(_colorCount(open, 0xF04048), greaterThan(0));
    expect(_colorCount(open, 0xFFFFFF), greaterThan(0));
    for (final blink in [earlyBlink, middleBlink, lateBlink]) {
      expect(_colorCount(blink, 0xFFFFFF), 0);
      expect(_colorCount(blink, 0xF04048), _colorCount(open, 0xF04048));
    }
    expect(next.rgbBytes, open.rgbBytes);
  });

  test('Cityscape buildings stay fixed while stars and window lights change', () {
    final scene = CityscapeScene()..init(64, 16);
    final first = _render(scene, 64, 16, 0);
    final later = _render(scene, 64, 16, 2);
    const bodyColors = {0x101C38, 0x182448};
    const windowColors = {0x0A1028, 0xFFD860, 0x80D8FF};
    final bodyPositions = _colorPositions(first, bodyColors);
    expect(bodyPositions, isNotEmpty);
    expect(_colorPositions(later, bodyColors), equals(bodyPositions));
    expect(first.rgbBytes.sublist(0, 64 * 3), isNot(equals(later.rgbBytes.sublist(0, 64 * 3))));
    final windowStates = <String>{};
    for (final t in [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0]) {
      final frame = _render(scene, 64, 16, t);
      expect(_colorPositions(frame, bodyColors), equals(bodyPositions));
      windowStates.add(windowColors.map((color) => '$color:${_colorPositions(frame, {color}).join('.')}').join('|'));
    }
    expect(windowStates.length, greaterThan(1));
    expect(_render(scene, 64, 16, 8).rgbBytes, first.rgbBytes);
  });

  test('Surfer stays inside the panel throughout its loop at multiple sizes', () {
    const surferColors = {0xFF7040, 0xE8B080, 0x4080E0, 0x202040};
    for (final size in [(16, 16), (32, 32), (64, 16), (64, 32)]) {
      final scene = SurferScene()..init(size.$1, size.$2);
      for (var frame = 0; frame < 60; frame++) {
        final canvas = _render(scene, size.$1, size.$2, frame / 10);
        final positions = _colorPositions(canvas, surferColors);
        final reason = '${size.$1}x${size.$2} frame $frame';
        expect(positions, isNotEmpty, reason: reason);
        for (final position in positions) {
          final x = position % size.$1;
          final y = position ~/ size.$1;
          expect(x, greaterThanOrEqualTo(2), reason: reason);
          expect(x, lessThan(size.$1 - 2), reason: reason);
          expect(y, greaterThanOrEqualTo(1), reason: reason);
          expect(y, lessThan(size.$2 - 1), reason: reason);
        }
      }
    }
  });

  test('Space Invaders is a monochrome self-playing attack loop', () {
    final scene = SpaceInvadersScene()..init(64, 16);
    final first = _render(scene, 64, 16, 0);
    final shot = _render(scene, 64, 16, 0.5);
    final explosion = _render(scene, 64, 16, 0.85);
    final next = _render(scene, 64, 16, 4);
    const green = 0x9BBC0F;
    expect(_colorCount(first, green), greaterThan(0));
    expect(_colorCount(first, 0), greaterThan(0));
    expect(_differences(first, shot), greaterThan(0));
    expect(_differences(shot, explosion), greaterThan(0));
    expect(_colorPositions(first, {green}).any((position) => position ~/ 64 >= 13), isTrue);
    expect(next.rgbBytes, first.rgbBytes);
  });

  test('new scenes are registered once in the Effects catalog', () {
    for (final name in ['Beach', 'Boats', 'Surfer', 'Gengar', 'Pikachu', 'Cityscape', 'Plane', 'Space Invaders']) {
      final entries = sceneCatalog.where((entry) => entry.group == 'Effects' && entry.name == name);
      expect(entries, hasLength(1), reason: name);
      expect(entries.single.create().loopDuration, isNotNull, reason: name);
    }
  });
}
