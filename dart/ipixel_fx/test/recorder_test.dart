import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:ipixel_fx/ipixel_fx.dart';
import 'package:test/test.dart';

class _FirstFrameScene extends SimpleScene {
  _FirstFrameScene() : super(color: 0xFFFFFF);
  @override
  String get name => 'First frame';
  @override
  double get fps => 2;
  @override
  Duration? get loopDuration => const Duration(seconds: 10);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    if (t == 0) c.clear(color);
  }
}

class _PeriodicScene extends SimpleScene {
  final times = <double>[];
  @override
  String get name => 'Periodic';
  @override
  double get fps => 4;
  @override
  Duration? get loopDuration => const Duration(seconds: 1);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    times.add(t);
    c.clear(hsv(t * 360));
  }
}

class _ColorLoopScene extends SimpleScene {
  @override
  String get name => 'Colors';
  @override
  double get fps => 2;
  @override
  Duration? get loopDuration => const Duration(seconds: 1);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.clear();
    c.set(0, 0, 0x20C040);
    c.set(1, 0, t % 1 < 0.5 ? 0xFF2020 : 0x2060FF);
  }
}

void main() {
  test('scene recorder samples one exact period without a duplicate endpoint', () async {
    final progress = <double>[];
    final scene = _PeriodicScene();
    final gif = await recordSceneGif(
      scene,
      2,
      2,
      maxFps: 4,
      onProgress: progress.add,
    );
    final decoded = img.decodeGif(gif)!;
    expect(decoded.width, 2);
    expect(decoded.height, 2);
    expect(decoded.numFrames, 4);
    expect(decoded.loopCount, 0);
    expect(decoded.frames.every((f) => f.frameDuration == 250), isTrue);
    expect(scene.times, [0, 0.25, 0.5, 0.75]);
    expect(progress, [0.25, 0.5, 0.75, 1.0]);
    _expectGlobalPalette(gif, 4);
    final first = PanelCanvas(2, 2);
    final next = PanelCanvas(2, 2);
    scene.draw(first, 0, 0);
    scene.draw(next, 1, 1);
    expect(next.rgbBytes, first.rgbBytes);
  });

  test('speed changes playback duration without changing the sampled period', () async {
    final scene = _PeriodicScene();
    final gif = await recordSceneGif(scene, 2, 2, maxFps: 4, speed: 2);
    final decoded = img.decodeGif(gif)!;
    expect(decoded.numFrames, 2);
    expect(decoded.frames.every((f) => f.frameDuration == 250), isTrue);
    expect(scene.times, [0, 0.5]);
    final first = PanelCanvas(2, 2);
    final next = PanelCanvas(2, 2);
    scene.draw(first, 0, 0);
    scene.draw(next, 1, 1);
    expect(next.rgbBytes, first.rgbBytes);
  });

  test('scene recorder caps frames and does not accumulate brightness', () async {
    final gif = await recordSceneGif(
      _FirstFrameScene(),
      4,
      4,
      maxFrames: 2,
      brightness: 0.5,
    );
    final decoded = img.decodeGif(gif)!;
    expect(decoded.numFrames, 2);
    final first = decoded.frames[0].getPixel(0, 0);
    final second = decoded.frames[1].getPixel(0, 0);
    expect(first.r, greaterThan(0));
    expect(first.r, lessThan(250));
    expect(second.r, first.r);
    expect(second.g, first.g);
    expect(second.b, first.b);
  });

  test('scene recorder preserves exact colors with one global palette', () async {
    final gif = await recordSceneGif(_ColorLoopScene(), 2, 1, maxFps: 2);
    final decoded = img.decodeGif(gif)!;
    expect(decoded.numFrames, 2);
    for (final frame in decoded.frames) {
      final green = frame.getPixel(0, 0);
      expect((green.r, green.g, green.b), (0x20, 0xC0, 0x40));
    }
    final red = decoded.frames[0].getPixel(1, 0);
    final blue = decoded.frames[1].getPixel(1, 0);
    expect((red.r, red.g, red.b), (0xFF, 0x20, 0x20));
    expect((blue.r, blue.g, blue.b), (0x20, 0x60, 0xFF));
    _expectGlobalPalette(gif, 2);
  });

  test('Christmas recordings retain visible tree green in every frame', () async {
    final gif = await recordSceneGif(ChristmasScene(), 64, 16);
    final decoded = img.decodeGif(gif)!;
    for (final frame in decoded.frames) {
      var green = 0;
      for (final pixel in frame) {
        final r = pixel.r.toInt(), g = pixel.g.toInt(), b = pixel.b.toInt();
        if (g > 40 && g > r * 1.5 && g > b * 1.5) green++;
      }
      expect(green, greaterThan(0));
    }
    _expectGlobalPalette(gif, decoded.numFrames);
  });

  test('new loop recordings preserve every source pixel and color', () async {
    final scenes = <Scene>[
      BeachScene(),
      BoatsScene(),
      SurferScene(),
      GengarScene(),
      PikachuScene(),
      CityscapeScene(),
      PlaneScene(),
      SpaceInvadersScene(),
    ];
    for (final scene in scenes) {
      final gif = await recordSceneGif(scene, 64, 16);
      final decoded = img.decodeGif(gif)!;
      final period = scene.loopDuration!.inMicroseconds / 1e6;
      final dt = period / decoded.numFrames;
      scene.init(64, 16);
      var mismatches = 0;
      for (var frameIndex = 0; frameIndex < decoded.numFrames; frameIndex++) {
        final canvas = PanelCanvas(64, 16);
        scene.draw(canvas, frameIndex * dt, dt);
        final frame = decoded.frames[frameIndex];
        for (var position = 0; position < 64 * 16; position++) {
          final offset = position * 3;
          final pixel = frame.getPixel(position % 64, position ~/ 64);
          if (pixel.r.toInt() != canvas.rgbBytes[offset] ||
              pixel.g.toInt() != canvas.rgbBytes[offset + 1] ||
              pixel.b.toInt() != canvas.rgbBytes[offset + 2]) {
            mismatches++;
          }
        }
      }
      expect(mismatches, 0, reason: scene.name);
      _expectGlobalPalette(gif, decoded.numFrames);
    }
  });

  test('only exact-loop Effects are recordable and their periods match', () async {
    final effects = sceneCatalog.where((e) => e.group == 'Effects').toList();
    final loopable = effects.where((e) => e.create().loopDuration != null).toList();
    expect(loopable.map((e) => e.name), [
      'Plasma',
      'Rainbow',
      'Lava lamp',
      'Christmas',
      'Beach',
      'Boats',
      'Surfer',
      'Gengar',
      'Pikachu',
      'Cityscape',
      'Plane',
      'Space Invaders',
    ]);
    for (final entry in loopable) {
      final scene = entry.create();
      final period = scene.loopDuration!;
      final seconds = period.inMicroseconds / 1e6;
      scene.init(16, 16);
      final first = PanelCanvas(16, 16);
      final next = PanelCanvas(16, 16);
      scene.draw(first, 0, 0);
      scene.draw(next, seconds, seconds);
      expect(next.rgbBytes, first.rgbBytes, reason: '${entry.name} period');
      final gif = await recordSceneGif(entry.create(), 16, 16, maxFps: 5, maxFrames: 8);
      final decoded = img.decodeGif(gif)!;
      expect(decoded.numFrames, 8, reason: entry.name);
      expect(decoded.width, 16, reason: entry.name);
      expect(decoded.height, 16, reason: entry.name);
      _expectGlobalPalette(gif, 8);
    }
    for (final entry in effects.where((e) => e.create().loopDuration == null)) {
      await expectLater(recordSceneGif(entry.create(), 16, 16), throwsArgumentError, reason: entry.name);
    }
  });
}

void _expectGlobalPalette(Uint8List bytes, int expectedFrames) {
  expect(bytes[10] & 0x80, 0x80);
  final globalSize = 3 * (1 << ((bytes[10] & 7) + 1));
  var offset = 13 + globalSize;
  var frames = 0;
  while (offset < bytes.length) {
    final marker = bytes[offset];
    if (marker == 0x3b) break;
    if (marker == 0x21) {
      final label = bytes[offset + 1];
      if (label == 0xf9) expect(bytes[offset + 3] >> 2 & 7, 1);
      offset += 2;
      while (true) {
        final size = bytes[offset++];
        offset += size;
        if (size == 0) break;
      }
      continue;
    }
    expect(marker, 0x2c);
    final packed = bytes[offset + 9];
    expect(packed & 0x80, 0);
    frames++;
    offset += 10;
    offset++;
    while (true) {
      final size = bytes[offset++];
      offset += size;
      if (size == 0) break;
    }
  }
  expect(frames, expectedFrames);
}
