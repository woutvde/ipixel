import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'canvas.dart';
import 'scene.dart';

Future<Uint8List> recordSceneGif(
  Scene scene,
  int width,
  int height, {
  Duration duration = const Duration(seconds: 4),
  int maxFps = 10,
  int maxFrames = 40,
  double speed = 1,
  double brightness = 1,
  void Function(double value)? onProgress,
}) async {
  if (width <= 0 || height <= 0) throw ArgumentError('Panel dimensions must be positive');
  if (duration <= Duration.zero) throw ArgumentError('Duration must be positive');
  if (maxFps <= 0) throw ArgumentError('maxFps must be positive');
  if (maxFrames <= 0) throw ArgumentError('maxFrames must be positive');
  if (speed <= 0) throw ArgumentError('Speed must be positive');
  if (brightness < 0 || brightness > 1) throw ArgumentError('Brightness must be between 0 and 1');
  final seconds = duration.inMicroseconds / 1e6;
  final fps = math.min(scene.fps, math.min(maxFps.toDouble(), maxFrames / seconds));
  if (!fps.isFinite || fps <= 0) throw ArgumentError('Scene fps must be positive');
  final frameCount = math.min(maxFrames, math.max(1, (seconds * fps).round()));
  final frameDurationMs = math.max(10, math.min(655350, (1000 / fps).round()));
  final dt = speed / fps;
  final canvas = PanelCanvas(width, height);
  img.Image? animation;
  scene.init(width, height);
  for (var frameIndex = 0; frameIndex < frameCount; frameIndex++) {
    scene.draw(canvas, frameIndex * dt, dt);
    final bytes = canvas.snapshot();
    if (brightness < 0.999) {
      for (var i = 0; i < bytes.length; i++) {
        bytes[i] = (bytes[i] * brightness).round();
      }
    }
    final frame = img.Image(width: width, height: height);
    for (var pixel = 0, offset = 0; pixel < width * height; pixel++, offset += 3) {
      frame.setPixelRgb(pixel % width, pixel ~/ width, bytes[offset], bytes[offset + 1], bytes[offset + 2]);
    }
    frame.frameDuration = frameDurationMs;
    if (animation == null) {
      animation = frame;
      animation.loopCount = 0;
    } else {
      animation.addFrame(frame);
    }
    onProgress?.call((frameIndex + 1) / frameCount);
    await Future<void>.delayed(Duration.zero);
  }
  return img.encodeGif(animation!);
}
