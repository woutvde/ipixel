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
  void draw(PanelCanvas c, double t, double dt) {
    if (t == 0) c.clear(color);
  }
}

void main() {
  test('scene recorder creates a looping GIF with frame delays and progress', () async {
    final progress = <double>[];
    final gif = await recordSceneGif(
      PlasmaScene(),
      16,
      16,
      duration: const Duration(milliseconds: 500),
      maxFps: 4,
      onProgress: progress.add,
    );
    final decoded = img.decodeGif(gif)!;
    expect(decoded.width, 16);
    expect(decoded.height, 16);
    expect(decoded.numFrames, 2);
    expect(decoded.loopCount, 0);
    expect(decoded.frames.every((f) => f.frameDuration == 250), isTrue);
    expect(progress, [0.5, 1.0]);
  });

  test('scene recorder caps frames and does not accumulate brightness', () async {
    final gif = await recordSceneGif(
      _FirstFrameScene(),
      4,
      4,
      duration: const Duration(seconds: 10),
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

  test('every Effects catalog entry records as a GIF', () async {
    for (final entry in sceneCatalog.where((e) => e.group == 'Effects')) {
      final gif = await recordSceneGif(
        entry.create(),
        16,
        16,
        duration: const Duration(milliseconds: 400),
        maxFps: 5,
        maxFrames: 2,
      );
      final decoded = img.decodeGif(gif)!;
      expect(decoded.numFrames, 2, reason: entry.name);
      expect(decoded.width, 16, reason: entry.name);
      expect(decoded.height, 16, reason: entry.name);
    }
  });
}
