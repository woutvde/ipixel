import 'dart:math' as math;

import '../canvas.dart';
import '../scene.dart';

double _phase(double t, double seconds) => math.pi * 2 * (t % seconds) / seconds;

int _scale(PanelCanvas c) => c.height >= 24 ? 2 : 1;

void _ellipse(PanelCanvas c, num cx, num cy, num rx, num ry, int color) {
  final centerX = cx.toDouble();
  final centerY = cy.toDouble();
  final radiusX = math.max(0.5, rx).toDouble();
  final radiusY = math.max(0.5, ry).toDouble();
  for (var y = (centerY - radiusY).floor(); y <= (centerY + radiusY).ceil(); y++) {
    for (var x = (centerX - radiusX).floor(); x <= (centerX + radiusX).ceil(); x++) {
      final dx = (x - centerX) / radiusX;
      final dy = (y - centerY) / radiusY;
      if (dx * dx + dy * dy <= 1) c.set(x, y, color);
    }
  }
}

void _triangle(PanelCanvas c, (num, num) a, (num, num) b, (num, num) d, int color) {
  final denominator = (b.$2 - d.$2) * (a.$1 - d.$1) + (d.$1 - b.$1) * (a.$2 - d.$2);
  if (denominator.abs() < 0.0001) return;
  final minX = math.min(a.$1, math.min(b.$1, d.$1)).floor();
  final maxX = math.max(a.$1, math.max(b.$1, d.$1)).ceil();
  final minY = math.min(a.$2, math.min(b.$2, d.$2)).floor();
  final maxY = math.max(a.$2, math.max(b.$2, d.$2)).ceil();
  for (var y = minY; y <= maxY; y++) {
    for (var x = minX; x <= maxX; x++) {
      final w1 = ((b.$2 - d.$2) * (x - d.$1) + (d.$1 - b.$1) * (y - d.$2)) / denominator;
      final w2 = ((d.$2 - a.$2) * (x - d.$1) + (a.$1 - d.$1) * (y - d.$2)) / denominator;
      final w3 = 1 - w1 - w2;
      if (w1 >= -0.01 && w2 >= -0.01 && w3 >= -0.01) c.set(x, y, color);
    }
  }
}

void _sky(PanelCanvas c, int rows) {
  final count = rows.clamp(0, c.height);
  for (var y = 0; y < count; y++) {
    c.fillRect(0, y, c.width, 1, mix(0x081C48, 0x38A8E8, count <= 1 ? 1.0 : y / (count - 1)));
  }
}

void _sea(PanelCanvas c, int top, double phase) {
  for (var y = top.clamp(0, c.height); y < c.height; y++) {
    for (var x = 0; x < c.width; x++) {
      final wave = math.sin(x * 0.32 + phase + y * 0.9);
      final color = wave > 0.72
          ? 0x80E8FF
          : wave < -0.72
              ? 0x06609C
              : (y - top) % 3 == 0
                  ? 0x1098D0
                  : 0x087CB8;
      c.set(x, y, color);
    }
  }
}

bool _blink(double t, double seconds, List<(double, double)> intervals) {
  final loopT = t % seconds;
  return intervals.any((interval) => loopT >= interval.$1 && loopT < interval.$2);
}

class BeachScene extends SimpleScene {
  static const _loopSeconds = 8.0;
  BeachScene() : super(color: 0xFFD740);
  @override
  String get name => 'Beach';
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 8);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    final phase = _phase(t, _loopSeconds);
    final horizon = math.max(2, c.height ~/ 3);
    final sandY = math.max(horizon + 1, c.height - 2);
    _sky(c, horizon);
    _ellipse(c, c.width * 0.8, math.max(1, horizon ~/ 2), math.max(1, c.height / 12), math.max(1, c.height / 12), color);
    _sea(c, horizon, phase * 2);
    c.fillRect(0, sandY, c.width, c.height - sandY, 0xE8C878);
    c.fillRect(0, sandY, c.width, 1, 0xFFF0B0);
    final baseX = math.max(2, c.width ~/ 5);
    final baseY = c.height - 3;
    final topY = math.max(1, horizon - 3);
    final thickness = _scale(c);
    int trunkX(int y) => baseX + (math.sin((y - topY) / math.max(1, baseY - topY) * math.pi) * 2).round();
    for (var y = topY; y <= baseY; y++) {
      c.fillRect(trunkX(y), y, thickness, 1, y % 3 == 0 ? 0xA06030 : 0x804020);
    }
    final crownX = trunkX(topY);
    final sway = (math.sin(phase) * 1.5).round();
    final leafLength = math.max(3, math.min(c.width ~/ 5, c.height ~/ 2));
    final leaves = [
      (crownX - leafLength + sway, topY - 2),
      (crownX + leafLength + sway, topY - 1),
      (crownX - leafLength ~/ 2 + sway, topY + 2),
      (crownX + leafLength ~/ 2 + sway, topY + 2),
      (crownX + sway, topY - leafLength ~/ 2),
    ];
    for (final leaf in leaves) {
      c.line(crownX, topY, leaf.$1, leaf.$2, 0x208A40);
      if (thickness > 1) c.line(crownX, topY + 1, leaf.$1, leaf.$2 + 1, 0x40B850);
    }
    _ellipse(c, crownX - thickness, topY + thickness, thickness, thickness, 0x704018);
    _ellipse(c, crownX + thickness, topY + thickness, thickness, thickness, 0x704018);
  }
}

void _boat(PanelCanvas c, int x, int waterY, int scale, int hull, int sail) {
  c.line(x, waterY - 6 * scale, x, waterY, 0x703818);
  _triangle(c, (x, waterY - 6 * scale), (x, waterY - scale), (x + 5 * scale, waterY - scale), sail);
  _triangle(c, (x - scale, waterY - 5 * scale), (x - scale, waterY - scale), (x - 4 * scale, waterY - scale), dim(sail, 0.8));
  c.fillRect(x - 5 * scale, waterY, 10 * scale, scale, hull);
  c.fillRect(x - 3 * scale, waterY + scale, 6 * scale, scale, dim(hull, 0.8));
  c.set(x + 6 * scale, waterY - 6 * scale, 0xFFD740);
}

class BoatsScene extends SimpleScene {
  static const _loopSeconds = 8.0;
  BoatsScene() : super(color: 0xF05040);
  @override
  String get name => 'Boats';
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 8);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    final loopT = t % _loopSeconds;
    final phase = _phase(t, _loopSeconds);
    final horizon = math.max(1, c.height ~/ 4);
    final scale = _scale(c);
    _sky(c, horizon);
    _sea(c, horizon, phase * 2);
    final travel = c.width + 24 * scale;
    for (var i = 0; i < 2; i++) {
      final offset = travel * (0.2 + i * 0.5);
      final x = ((offset + loopT / _loopSeconds * travel) % travel - 12 * scale).round();
      final waterY = (horizon + (c.height - horizon) * (i == 0 ? 0.42 : 0.72) + math.sin(phase * 2 + i * math.pi) * scale).round();
      _boat(c, x, waterY, scale, i == 0 ? color : 0x4080E0, i == 0 ? 0xFFFFFF : 0xFFD740);
    }
  }
}

class SurferScene extends SimpleScene {
  static const _loopSeconds = 6.0;
  SurferScene() : super(color: 0xFF7040);
  @override
  String get name => 'Surfer';
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 6);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    final phase = _phase(t, _loopSeconds);
    final horizon = math.max(1, c.height ~/ 4);
    _sky(c, horizon);
    _sea(c, horizon, phase * 2);
    double surface(num x) =>
        c.height * 0.55 + math.sin(x * 0.2 + phase * 2) * c.height * 0.12 + math.sin(x * 0.07 - phase) * c.height * 0.05;
    for (var x = 0; x < c.width; x++) {
      final y = surface(x).round();
      c.set(x, y, 0xB0F0FF);
      c.set(x, y + 1, 0x40C8E8);
      if (math.sin(x * 0.2 + phase * 2) > 0.72) c.set(x, y - 1, 0xFFFFFF);
    }
    final scale = _scale(c);
    final cx = c.width ~/ 2;
    final boardY = surface(cx).round() - 2 * scale;
    final slope = (surface(cx + 1) - surface(cx - 1)).clamp(-2.0, 2.0);
    c.line(cx - 4 * scale, (boardY - slope).round(), cx + 4 * scale, (boardY + slope).round(), color);
    c.line(cx - 4 * scale, (boardY - slope).round() + 1, cx + 4 * scale, (boardY + slope).round() + 1, 0xFFFFFF);
    final bodyY = boardY - scale;
    _ellipse(c, cx, bodyY - 6 * scale, scale, scale, 0xE8B080);
    c.line(cx, bodyY - 5 * scale, cx - scale, bodyY - 2 * scale, 0x4080E0);
    c.line(cx, bodyY - 4 * scale, cx - 4 * scale, bodyY - 5 * scale, 0xE8B080);
    c.line(cx, bodyY - 4 * scale, cx + 4 * scale, bodyY - 6 * scale, 0xE8B080);
    c.line(cx - scale, bodyY - 2 * scale, cx - 3 * scale, bodyY, 0x202040);
    c.line(cx - scale, bodyY - 2 * scale, cx + 2 * scale, bodyY, 0x202040);
  }
}

class GengarScene extends SimpleScene {
  static const _loopSeconds = 4.0;
  static const _blinks = [(3.35, 3.50), (3.68, 3.83)];
  GengarScene() : super(color: 0xFF3038);
  @override
  String get name => 'Gengar';
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 4);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.clear(0x100818);
    final phase = _phase(t, _loopSeconds);
    final cx = (c.width - 1) / 2;
    final cy = (c.height - 1) / 2 + c.height * 0.03;
    final rx = c.width * 0.46;
    final ry = c.height * 0.43;
    const purple = 0x8040C0;
    const dark = 0x401060;
    _triangle(c, (cx - rx * 0.65, cy - ry * 0.45), (cx - rx * 0.85, 0), (cx - rx * 0.25, cy - ry * 0.75), purple);
    _triangle(c, (cx + rx * 0.65, cy - ry * 0.45), (cx + rx * 0.85, 0), (cx + rx * 0.25, cy - ry * 0.75), purple);
    _ellipse(c, cx, cy, rx, ry, purple);
    final closed = _blink(t, _loopSeconds, _blinks);
    final eyeY = cy - ry * 0.18;
    final eyeRx = rx * 0.17;
    final eyeRy = closed ? math.max(0.5, ry * 0.025) : ry * 0.20;
    final eyeColor = closed ? dim(color, 0.25) : color;
    for (final side in [-1, 1]) {
      final eyeX = cx + side * rx * 0.40;
      _ellipse(c, eyeX, eyeY, eyeRx, eyeRy, eyeColor);
      if (!closed) _ellipse(c, eyeX - eyeRx * 0.25, eyeY - eyeRy * 0.30, math.max(0.5, rx * 0.025), math.max(0.5, ry * 0.04), 0xFFFFFF);
    }
    final mouthY = cy + ry * 0.38;
    _ellipse(c, cx, mouthY, rx * 0.68, ry * 0.32, dark);
    _ellipse(c, cx, mouthY, rx * 0.61, ry * 0.24, 0xFFFFFF);
    for (var i = -2; i <= 2; i++) {
      final x = (cx + i * rx * 0.22).round();
      c.line(x, (mouthY - ry * 0.20).round(), x, (mouthY + ry * 0.20).round(), dark);
    }
    final glow = 0.75 + 0.25 * math.sin(phase * 2);
    if (glow > 0.9) {
      c.set((cx - rx * 0.75).round(), (cy - ry * 0.55).round(), 0xC080FF);
      c.set((cx + rx * 0.75).round(), (cy - ry * 0.55).round(), 0xC080FF);
    }
  }
}

class PikachuScene extends SimpleScene {
  static const _loopSeconds = 4.0;
  static const _blinks = [(3.55, 3.80)];
  PikachuScene() : super(color: 0xF04048);
  @override
  String get name => 'Pikachu';
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 4);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.clear(0x101830);
    final cx = (c.width - 1) / 2;
    final cy = (c.height - 1) / 2 + c.height * 0.08;
    final rx = c.width * 0.32;
    final ry = c.height * 0.32;
    const yellow = 0xFFD830;
    const dark = 0x302818;
    _triangle(c, (cx - rx * 0.55, cy - ry * 0.30), (cx - rx * 0.85, 0), (cx - rx * 0.15, cy - ry * 0.75), yellow);
    _triangle(c, (cx + rx * 0.55, cy - ry * 0.30), (cx + rx * 0.85, 0), (cx + rx * 0.15, cy - ry * 0.75), yellow);
    _triangle(c, (cx - rx * 0.74, cy - ry * 0.60), (cx - rx * 0.85, 0), (cx - rx * 0.60, cy - ry * 0.20), dark);
    _triangle(c, (cx + rx * 0.74, cy - ry * 0.60), (cx + rx * 0.85, 0), (cx + rx * 0.60, cy - ry * 0.20), dark);
    _ellipse(c, cx, cy, rx, ry, yellow);
    final closed = _blink(t, _loopSeconds, _blinks);
    final eyeY = cy - ry * 0.10;
    final eyeRx = math.max(0.7, rx * 0.09);
    final eyeRy = closed ? 0.5 : math.max(1, ry * 0.18);
    for (final side in [-1, 1]) {
      final eyeX = cx + side * rx * 0.38;
      _ellipse(c, eyeX, eyeY, eyeRx, eyeRy, dark);
      if (!closed) c.set((eyeX - eyeRx * 0.25).round(), (eyeY - eyeRy * 0.35).round(), 0xFFFFFF);
      _ellipse(c, cx + side * rx * 0.65, cy + ry * 0.35, math.max(1, rx * 0.12), math.max(1, ry * 0.12), color);
    }
    c.set(cx.round(), (cy + ry * 0.18).round(), dark);
    c.line(cx.round(), (cy + ry * 0.18).round(), (cx - rx * 0.15).round(), (cy + ry * 0.35).round(), dark);
    c.line(cx.round(), (cy + ry * 0.18).round(), (cx + rx * 0.15).round(), (cy + ry * 0.35).round(), dark);
  }
}

class CityscapeScene extends SimpleScene {
  static const _loopSeconds = 8.0;
  static const _buildings = [(5, 7), (7, 11), (6, 8), (9, 13), (5, 10), (8, 6), (7, 12), (6, 9), (8, 14), (5, 7)];
  @override
  String get name => 'Cityscape';
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 8);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    final loopT = t % _loopSeconds;
    final phase = _phase(t, _loopSeconds);
    for (var y = 0; y < c.height; y++) {
      c.fillRect(0, y, c.width, 1, mix(0x050518, 0x182850, y / math.max(1, c.height - 1)));
    }
    for (var i = 0; i < 14; i++) {
      final x = (i * 19 + 7) % c.width;
      final y = (i * 11 + 3) % (c.height > 2 ? c.height ~/ 2 : 1);
      c.set(x, y, math.sin(phase + i) > 0 ? 0xFFFFFF : 0x8090B0);
    }
    _ellipse(c, c.width * 0.8, c.height * 0.18, math.max(1, c.height * 0.07), math.max(1, c.height * 0.07), 0xFFF0C0);
    final scale = _scale(c);
    final patternWidth = _buildings.fold(0, (sum, building) => sum + building.$1) * scale;
    final offset = (loopT / _loopSeconds * patternWidth).round();
    var start = 0;
    for (var i = 0; i < _buildings.length; i++) {
      final building = _buildings[i];
      final width = building.$1 * scale;
      final height = math.min(c.height, building.$2 * scale);
      for (var copy = -1; copy <= c.width ~/ patternWidth + 1; copy++) {
        final x = start + copy * patternWidth - offset;
        if (x > c.width || x + width < 0) continue;
        final top = c.height - height;
        final body = i % 2 == 0 ? 0x101C38 : 0x182448;
        c.fillRect(x, top, width, height, body);
        if (i % 3 == 0) c.line(x + width ~/ 2, top, x + width ~/ 2, top - 2 * scale, 0x6070A0);
        for (var lx = scale; lx < width - scale; lx += 2 * scale) {
          for (var ly = scale; ly < height - scale; ly += 2 * scale) {
            final window = (lx ~/ scale + ly ~/ scale + i) % 4;
            if (window != 0) c.fillRect(x + lx, top + ly, scale, scale, window == 1 ? 0x80D8FF : 0xFFD860);
          }
        }
      }
      start += width;
    }
  }
}

void _cloud(PanelCanvas c, int x, int y, int scale) {
  const white = 0xE8F4FF;
  const shade = 0xB0C8D8;
  _ellipse(c, x + 4 * scale, y + 2 * scale, 3 * scale, 2 * scale, white);
  _ellipse(c, x + 8 * scale, y + 2 * scale, 3 * scale, 2 * scale, white);
  c.fillRect(x + 2 * scale, y + 2 * scale, 8 * scale, 3 * scale, white);
  c.fillRect(x + 2 * scale, y + 4 * scale, 8 * scale, scale, shade);
}

void _plane(PanelCanvas c, int x, int y, int scale, int color) {
  c.line(x - 6 * scale, y, x + 6 * scale, y, color);
  c.line(x - 6 * scale, y + scale, x + 6 * scale, y + scale, dim(color, 0.8));
  c.line(x - scale, y, x - 4 * scale, y + 3 * scale, dim(color, 0.75));
  c.line(x + scale, y, x + 4 * scale, y - 3 * scale, dim(color, 0.75));
  c.line(x - 5 * scale, y, x - 7 * scale, y - 2 * scale, color);
  c.line(x - 5 * scale, y + scale, x - 7 * scale, y + 3 * scale, color);
  c.set(x + 7 * scale, y, color);
  for (var i = -2; i <= 2; i++) {
    c.fillRect(x + i * 2 * scale, y, scale, scale, 0x183050);
  }
}

class PlaneScene extends SimpleScene {
  static const _loopSeconds = 8.0;
  PlaneScene() : super(color: 0xFF5040);
  @override
  String get name => 'Plane';
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 8);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    final loopT = t % _loopSeconds;
    final phase = _phase(t, _loopSeconds);
    for (var y = 0; y < c.height; y++) {
      c.fillRect(0, y, c.width, 1, mix(0x3878B8, 0x90D8F0, y / math.max(1, c.height - 1)));
    }
    final scale = _scale(c);
    final cloudMargin = 14 * scale;
    final cloudTravel = c.width + 2 * cloudMargin;
    for (var i = 0; i < 4; i++) {
      final offset = cloudTravel * (0.1 + i * 0.23);
      final x = ((offset - loopT / _loopSeconds * cloudTravel) % cloudTravel - cloudMargin).round();
      final y = (c.height * (0.15 + (i % 3) * 0.25) + math.sin(phase + i) * scale).round();
      _cloud(c, x, y, scale);
    }
    final planeMargin = 17 * scale;
    final planeTravel = c.width + 2 * planeMargin;
    final x = ((planeTravel * 0.3 + loopT / _loopSeconds * planeTravel) % planeTravel - planeMargin).round();
    final y = (c.height * 0.48 + math.sin(phase * 2) * c.height * 0.12).round();
    _plane(c, x, y, scale, color);
  }
}
