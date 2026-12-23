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

  test('Gengar eyes open and close twice per loop', () {
    final scene = GengarScene()..init(64, 16);
    final open = _render(scene, 64, 16, 0);
    final firstBlink = _render(scene, 64, 16, 3.4);
    final betweenBlinks = _render(scene, 64, 16, 3.6);
    final secondBlink = _render(scene, 64, 16, 3.75);
    final next = _render(scene, 64, 16, 4);
    expect(_colorCount(open, 0xFF3038), greaterThan(0));
    expect(_colorCount(firstBlink, 0xFF3038), 0);
    expect(_colorCount(betweenBlinks, 0xFF3038), greaterThan(0));
    expect(_colorCount(secondBlink, 0xFF3038), 0);
    expect(next.rgbBytes, open.rgbBytes);
  });

  test('Pikachu eye highlights disappear during each blink', () {
    final scene = PikachuScene()..init(64, 16);
    final open = _render(scene, 64, 16, 0);
    final blink = _render(scene, 64, 16, 3.6);
    final next = _render(scene, 64, 16, 4);
    expect(_colorCount(open, 0xFFFFFF), greaterThan(0));
    expect(_colorCount(blink, 0xFFFFFF), 0);
    expect(next.rgbBytes, open.rgbBytes);
  });

  test('new scenes are registered once in the Effects catalog', () {
    for (final name in ['Beach', 'Boats', 'Surfer', 'Gengar', 'Pikachu', 'Cityscape', 'Plane']) {
      final entries = sceneCatalog.where((entry) => entry.group == 'Effects' && entry.name == name);
      expect(entries, hasLength(1), reason: name);
      expect(entries.single.create().loopDuration, isNotNull, reason: name);
    }
  });
}
