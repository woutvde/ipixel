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
  int maxFps = 10,
  int maxFrames = 40,
  double speed = 1,
  double brightness = 1,
  void Function(double value)? onProgress,
}) async {
  if (width <= 0 || height <= 0) throw ArgumentError('Panel dimensions must be positive');
  if (maxFps <= 0) throw ArgumentError('maxFps must be positive');
  if (maxFrames <= 0) throw ArgumentError('maxFrames must be positive');
  if (!speed.isFinite || speed <= 0) throw ArgumentError('Speed must be positive');
  if (brightness.isNaN || brightness < 0 || brightness > 1) {
    throw ArgumentError('Brightness must be between 0 and 1');
  }
  final loop = scene.loopDuration;
  if (loop == null) throw ArgumentError('${scene.name} does not have an exact loop');
  final loopSeconds = loop.inMicroseconds / 1e6;
  if (loopSeconds <= 0) throw ArgumentError('Loop duration must be positive');
  final fps = math.min(scene.fps, math.min(maxFps.toDouble(), maxFrames * speed / loopSeconds));
  if (!fps.isFinite || fps <= 0) throw ArgumentError('Scene fps must be positive');
  final frameCount = math.min(maxFrames, math.max(1, (loopSeconds * fps / speed).round()));
  final frameDurationMs = math.max(10, math.min(655350, (loopSeconds * 1000 / (speed * frameCount)).round()));
  final dt = loopSeconds / frameCount;
  final canvas = PanelCanvas(width, height);
  final frames = <img.Image>[];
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
    frames.add(frame);
    onProgress?.call((frameIndex + 1) / frameCount);
    await Future<void>.delayed(Duration.zero);
  }
  return _encodeLoopGif(frames);
}

Uint8List _encodeLoopGif(List<img.Image> frames) {
  final quantizer = _sharedQuantizer(frames);
  final indexed = [for (final frame in frames) quantizer.getIndexImage(frame)];
  final animation = indexed.first..loopCount = 0;
  for (final frame in indexed.skip(1)) {
    animation.addFrame(frame);
  }
  final encoded = img.encodeGif(animation, dither: img.DitherKernel.none);
  return _withGlobalPalette(encoded);
}

img.Quantizer _sharedQuantizer(List<img.Image> frames) {
  final colors = <int>{};
  for (final frame in frames) {
    for (final pixel in frame) {
      colors.add(pixel.r.toInt() << 16 | pixel.g.toInt() << 8 | pixel.b.toInt());
    }
  }
  if (colors.length <= 256) {
    return _ExactPaletteQuantizer(colors.toList()..sort());
  }
  final width = frames.first.width;
  final height = frames.first.height;
  final sheet = img.Image(width: width, height: height * frames.length);
  for (var i = 0; i < frames.length; i++) {
    final frame = frames[i];
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final pixel = frame.getPixel(x, y);
        sheet.setPixelRgb(x, y + i * height, pixel.r.toInt(), pixel.g.toInt(), pixel.b.toInt());
      }
    }
  }
  return img.NeuralQuantizer(sheet, numberOfColors: 256, samplingFactor: 1);
}

class _ExactPaletteQuantizer extends img.Quantizer {
  @override
  final img.Palette palette;
  final Map<int, int> _indices;

  _ExactPaletteQuantizer(List<int> colors)
      : palette = _palette(colors),
        _indices = {for (var i = 0; i < colors.length; i++) colors[i]: i};

  static img.Palette _palette(List<int> colors) {
    final palette = img.PaletteUint8(colors.length, 3);
    for (var i = 0; i < colors.length; i++) {
      palette.setRgb(i, colors[i] >> 16 & 255, colors[i] >> 8 & 255, colors[i] & 255);
    }
    return palette;
  }

  @override
  img.Color getQuantizedColor(img.Color color) {
    final index = getColorIndex(color);
    return img.ColorRgb8(palette.getRed(index).toInt(), palette.getGreen(index).toInt(), palette.getBlue(index).toInt());
  }

  @override
  int getColorIndex(img.Color color) => getColorIndexRgb(color.r.toInt(), color.g.toInt(), color.b.toInt());

  @override
  int getColorIndexRgb(int r, int g, int b) => _indices[r << 16 | g << 8 | b] ?? 0;
}

Uint8List _withGlobalPalette(Uint8List bytes) {
  if (bytes.length < 14 || bytes[10] & 0x80 != 0) throw const FormatException('Expected local GIF palettes');
  final body = BytesBuilder();
  Uint8List? sharedPalette;
  var offset = 13;
  while (offset < bytes.length) {
    final marker = bytes[offset];
    if (marker == 0x3b) {
      body.addByte(marker);
      offset++;
      break;
    }
    if (marker == 0x21) {
      final start = offset;
      final label = bytes[offset + 1];
      offset += 2;
      while (true) {
        final size = bytes[offset++];
        offset += size;
        if (size == 0) break;
      }
      final extension = bytes.sublist(start, offset);
      if (label == 0xf9 && extension.length >= 4) {
        extension[3] = extension[3] & 0xe3 | 0x04;
      }
      body.add(extension);
      continue;
    }
    if (marker != 0x2c) throw const FormatException('Invalid GIF block');
    final packed = bytes[offset + 9];
    if (packed & 0x80 == 0) throw const FormatException('Missing local GIF palette');
    final paletteSize = 3 * (1 << ((packed & 7) + 1));
    final paletteStart = offset + 10;
    final palette = bytes.sublist(paletteStart, paletteStart + paletteSize);
    if (sharedPalette == null) {
      sharedPalette = palette;
    } else if (!_sameBytes(sharedPalette, palette)) {
      throw const FormatException('GIF frames do not share a palette');
    }
    body.add(bytes.sublist(offset, offset + 9));
    body.addByte(packed & 0x40);
    offset = paletteStart + paletteSize;
    final dataStart = offset++;
    while (true) {
      final size = bytes[offset++];
      offset += size;
      if (size == 0) break;
    }
    body.add(bytes.sublist(dataStart, offset));
  }
  final output = BytesBuilder()
    ..add(bytes.sublist(0, 10))
    ..addByte(0xf7)
    ..addByte(bytes[11])
    ..addByte(bytes[12])
    ..add(sharedPalette!)
    ..add(body.toBytes());
  return output.toBytes();
}

bool _sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
