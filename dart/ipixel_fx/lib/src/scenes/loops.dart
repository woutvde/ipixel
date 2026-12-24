import 'dart:math' as math;

import '../canvas.dart';
import '../fonts.dart';
import '../scene.dart';

double _phase(double t, double seconds) => math.pi * 2 * (t % seconds) / seconds;

int _scale(PanelCanvas c) => c.height >= 24 && c.width >= 24 ? 2 : 1;

int _hash(int x, int y) {
  var value = (x * 37 + y * 91 + x * y * 17 + 101) & 0x3ff;
  value = (value * 73 + value ~/ 7 + 39) & 0x3ff;
  return value;
}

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
      final grain = _hash(x, y);
      final wave = math.sin(x * 0.21 + phase + math.sin(y * 0.77) * 1.2) +
          0.55 * math.sin(x * 0.67 - phase * 2 + y * 1.31) +
          0.25 * math.sin(x * 1.43 + y * 0.37 + phase * 3);
      var color = (y - top) % 3 == 0 ? 0x0C88C0 : 0x087CB8;
      if (grain % 7 == 0) color = 0x1098D0;
      if (grain % 11 == 0) color = 0x06609C;
      if (wave < -0.85) color = grain % 2 == 0 ? 0x06456C : 0x075380;
      if (wave > 0.55 && grain % 5 == 0) color = 0x80E8FF;
      if (wave > 1.05 && grain % 4 != 0) color = grain % 3 == 0 ? 0xFFFFFF : 0xC8F4FF;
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
    _sky(c, horizon);
    _ellipse(c, c.width * 0.8, math.max(1, horizon ~/ 2), math.max(1, c.height / 12), math.max(1, c.height / 12), color);
    _sea(c, horizon, phase * 2);
    final shoreAmplitude = math.max(2, c.height * 0.12);
    final shoreBase = c.height - math.max(3, c.height * 0.28);
    for (var x = 0; x < c.width; x++) {
      final shore = (shoreBase + math.sin(x * 0.11 + phase) * shoreAmplitude + math.sin(x * 0.037 - phase) * shoreAmplitude * 0.6)
          .round()
          .clamp(horizon + 1, c.height - 1);
      for (var y = shore; y < c.height; y++) {
        c.set(x, y, _hash(x, y) % 7 == 0 ? 0xD8B870 : 0xE8C878);
      }
      c.set(x, shore, 0xFFF0C0);
      if (shore > horizon) c.set(x, shore - 1, 0x80E8FF);
    }
    final baseX = math.max(3, c.width ~/ 5);
    final baseY = c.height - 3;
    final topY = math.max(1, horizon - 3);
    final trunkWidth = math.max(3, math.min(4, _scale(c) + 2));
    int trunkX(int y) => baseX + (math.sin((y - topY) / math.max(1, baseY - topY) * math.pi) * 2).round();
    for (var y = topY; y <= baseY; y++) {
      c.fillRect(trunkX(y), y, trunkWidth, 1, 0x603818);
      c.fillRect(trunkX(y) + 1, y, trunkWidth - 1, 1, y % 3 == 0 ? 0xB07038 : 0x804020);
    }
    c.line(baseX - 2, baseY + 1, baseX + 1, baseY - 1, 0x603818);
    c.line(baseX + trunkWidth + 2, baseY + 1, baseX + trunkWidth - 1, baseY - 1, 0x603818);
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
      c.line(crownX, topY, leaf.$1, leaf.$2, 0x186C38);
      c.line(crownX, topY + 1, leaf.$1, leaf.$2 + 1, 0x40B850);
    }
    _ellipse(c, crownX - trunkWidth ~/ 2, topY + 1, math.max(1, trunkWidth ~/ 2), math.max(1, trunkWidth ~/ 2), 0x704018);
    _ellipse(c, crownX + trunkWidth ~/ 2, topY + 1, math.max(1, trunkWidth ~/ 2), math.max(1, trunkWidth ~/ 2), 0x704018);
  }
}

void _boat(PanelCanvas c, int x, int waterY, int scale, int hull, int sail) {
  c.line(x, waterY - 6 * scale, x, waterY, 0x703818);
  _triangle(c, (x, waterY - 6 * scale), (x, waterY - scale), (x + 5 * scale, waterY - scale), sail);
  _triangle(c, (x - scale, waterY - 5 * scale), (x - scale, waterY - scale), (x - 4 * scale, waterY - scale), dim(sail, 0.8));
  c.fillRect(x - 5 * scale, waterY - scale, 10 * scale, scale, 0xF4F4F4);
  c.fillRect(x - 5 * scale, waterY, 10 * scale, scale, 0x102030);
  c.fillRect(x - 4 * scale, waterY, 8 * scale, scale, hull);
  c.fillRect(x - 3 * scale, waterY + scale, 6 * scale, scale, 0x102030);
  c.fillRect(x - 2 * scale, waterY + scale, 4 * scale, scale, dim(hull, 0.8));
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
      final waterY = (horizon + (c.height - horizon) * (i == 0 ? 0.38 : 0.68) + math.sin(phase * 2 + i * math.pi) * scale).round();
      _boat(c, x, waterY, scale, i == 0 ? color : 0x2060C0, i == 0 ? 0xFFFFFF : 0xFFD740);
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
      final grain = _hash(x, y);
      c.set(x, y, grain % 3 == 0 ? 0xFFFFFF : 0xB0F0FF);
      c.set(x, y + 1, 0x40C8E8);
      if (grain % 4 == 0) c.set(x, y - 1, 0xFFFFFF);
      if (grain % 7 == 0) c.set(x, y - 2, 0xD8F4FF);
      if (grain % 5 == 0) c.set(x, y + 2 + grain % 3, 0x80E8FF);
    }
    final scale = _scale(c);
    final horizontalMargin = math.min(6 * scale, (c.width - 1) ~/ 2);
    final desiredCx = (c.width * (0.5 + 0.22 * math.sin(phase))).round();
    final cx = desiredCx.clamp(horizontalMargin, c.width - 1 - horizontalMargin);
    final minBoardY = 8 * scale + 1;
    final maxBoardY = math.max(minBoardY, c.height - 2 * scale - 2);
    final boardY = math.max(minBoardY, math.min(maxBoardY, surface(cx).round() - 2 * scale));
    final slope = (surface(cx + 1) - surface(cx - 1)).clamp(-scale.toDouble(), scale.toDouble());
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

void _gengarEye(PanelCanvas c, bool left, bool closed) {
  final width = c.width;
  final height = c.height;
  double x(double value) => left ? value : width - 1 - value;
  final a = (x(width * 0.16), 0.0);
  final b = (x(width * 0.47), height * 0.34);
  final d = (x(width * 0.39), height * 0.45);
  final e = (x(width * 0.25), height * 0.44);
  final f = (x(width * 0.16), height * 0.30);
  if (closed) {
    c.line(f.$1.round(), f.$2.round(), e.$1.round(), e.$2.round(), 0x080808);
    c.line(e.$1.round(), e.$2.round(), b.$1.round(), b.$2.round(), 0x080808);
    c.line(f.$1.round(), f.$2.round() - 1, e.$1.round(), e.$2.round() - 1, 0x801018);
    c.line(e.$1.round(), e.$2.round() - 1, b.$1.round(), b.$2.round() - 1, 0x801018);
    return;
  }
  const red = 0xFF0000;
  _triangle(c, a, b, d, red);
  _triangle(c, a, d, e, red);
  _triangle(c, a, e, f, red);
  final points = [a, b, d, e, f];
  for (var i = 0; i < points.length; i++) {
    final next = points[(i + 1) % points.length];
    c.line(points[i].$1.round(), points[i].$2.round(), next.$1.round(), next.$2.round(), 0x080808);
  }
  final pupilX = x(width * 0.32).round();
  final pupilY = (height * 0.22).round();
  c.fillRect(pupilX, pupilY, _scale(c), math.max(2, (height * 0.12).round()), 0x080808);
}

void _gengarMouth(PanelCanvas c) {
  final cx = (c.width - 1) / 2;
  final half = c.width * 0.44;
  (int, int) bounds(num x) {
    final u = ((x - cx) / half).clamp(-1.0, 1.0);
    final top = (c.height * (0.48 + 0.18 * (1 - u * u))).round();
    final bottom = math.min(c.height - 1, (c.height * (0.58 + 0.40 * (1 - u * u))).round());
    return (top, bottom);
  }

  for (var x = (cx - half).floor(); x <= (cx + half).ceil(); x++) {
    final (top, bottom) = bounds(x);
    for (var y = top; y <= bottom; y++) {
      c.set(x, y, 0xFFFFFF);
    }
    c.set(x, top, 0x080808);
    c.set(x, bottom, 0x080808);
  }
  for (final u in [-0.75, -0.38, 0.0, 0.38, 0.75]) {
    final x = (cx + u * half).round();
    final (top, bottom) = bounds(x);
    c.line(x, top, (x + u * half * 0.08).round(), bottom, 0x080808);
  }
}

class GengarScene extends SimpleScene {
  static const _loopSeconds = 4.0;
  static const _blinks = [(3.35, 3.50), (3.68, 3.83)];
  GengarScene() : super(color: 0xFF0000);
  @override
  String get name => 'Gengar';
  @override
  bool get supportsColor => false;
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 4);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.clear(0x2C0A4A);
    final closed = _blink(t, _loopSeconds, _blinks);
    _gengarEye(c, true, closed);
    _gengarEye(c, false, closed);
    _gengarMouth(c);
  }
}

class PikachuScene extends SimpleScene {
  static const _loopSeconds = 4.0;
  static const _blinks = [(0.8, 1.1), (2.2, 2.5), (3.55, 3.85)];
  PikachuScene() : super(color: 0xF04048);
  @override
  String get name => 'Pikachu';
  @override
  bool get supportsColor => false;
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 4);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    const yellow = 0xFFD830;
    const dark = 0x302818;
    c.clear(yellow);
    final cx = (c.width - 1) / 2;
    final eyeY = c.height * 0.36;
    final eyeRx = math.max(1, c.width * 0.065);
    final eyeRy = math.max(1, c.height * 0.20);
    final closed = _blink(t, _loopSeconds, _blinks);
    for (final side in [-1, 1]) {
      final eyeX = cx + side * c.width * 0.20;
      if (closed) {
        c.line((eyeX - eyeRx).round(), eyeY.round(), (eyeX + eyeRx).round(), (eyeY + 1).round(), dark);
        c.line((eyeX - eyeRx).round(), (eyeY + 1).round(), (eyeX + eyeRx).round(), (eyeY + 1).round(), dark);
      } else {
        _ellipse(c, eyeX, eyeY, eyeRx, eyeRy, dark);
        _ellipse(c, eyeX - eyeRx * 0.30, eyeY - eyeRy * 0.35, math.max(0.5, eyeRx * 0.35), math.max(0.5, eyeRy * 0.30), 0xFFFFFF);
      }
      _ellipse(c, cx + side * c.width * 0.36, c.height * 0.73, math.max(1, c.width * 0.085), math.max(1, c.height * 0.13), 0xF04048);
    }
    final noseY = (c.height * 0.58).round();
    final mouthY = (c.height * 0.70).round();
    c.fillRect(cx.round(), noseY, _scale(c), _scale(c), dark);
    c.line(cx.round(), noseY, cx.round(), mouthY, dark);
    c.line(cx.round(), mouthY, (cx - c.width * 0.08).round(), (c.height * 0.63).round(), dark);
    c.line(cx.round(), mouthY, (cx + c.width * 0.08).round(), (c.height * 0.63).round(), dark);
  }
}

class CityscapeScene extends SimpleScene {
  static const _loopSeconds = 8.0;
  static const _buildings = [(5, 7), (7, 11), (6, 8), (9, 13), (5, 10), (8, 6), (7, 12), (6, 9), (8, 14), (5, 7)];
  @override
  String get name => 'Cityscape';
  @override
  bool get supportsColor => false;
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
      final glow = math.sin(phase * (1 + i % 3) + i * 1.7);
      c.set(
          x,
          y,
          glow > 0.2
              ? 0xFFFFFF
              : glow > -0.4
                  ? 0x8090B0
                  : 0x303850);
    }
    _ellipse(c, c.width * 0.8, c.height * 0.18, math.max(1, c.height * 0.07), math.max(1, c.height * 0.07), 0xFFF0C0);
    final scale = _scale(c);
    final totalWidth = _buildings.fold(0, (sum, building) => sum + building.$1);
    var start = 0;
    for (var i = 0; i < _buildings.length; i++) {
      final building = _buildings[i];
      final x = start * c.width ~/ totalWidth;
      final right = (start + building.$1) * c.width ~/ totalWidth;
      final width = right - x;
      final height = math.min(c.height, math.max(2, (c.height * building.$2 / 16).round()));
      final top = c.height - height;
      final body = i % 2 == 0 ? 0x101C38 : 0x182448;
      c.fillRect(x, top, width, height, body);
      if (i % 3 == 0) c.line(x + width ~/ 2, top, x + width ~/ 2, top - 2 * scale, 0x6070A0);
      for (var lx = scale; lx < width - scale; lx += 2 * scale) {
        for (var ly = scale; ly < height - scale; ly += 2 * scale) {
          final hash = _hash(i + lx * 3, ly + i * 5);
          final selected = hash % 4 == 0;
          final initiallyOn = _hash(i * 7 + lx, ly + 3) % 3 != 0;
          final startTime = 0.8 + _hash(i + 5, lx + ly * 3) % 8 * 0.75;
          final duration = 0.6 + _hash(lx + 9, ly + i) % 4 * 0.3;
          final pulse = selected && loopT >= startTime && loopT < startTime + duration;
          final on = initiallyOn != pulse;
          final color = !on
              ? 0x0A1028
              : hash % 5 == 0
                  ? 0x80D8FF
                  : 0xFFD860;
          c.fillRect(x + lx, top + ly, scale, scale, color);
        }
      }
      start += building.$1;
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
  final wing = dim(color, 0.75);
  _triangle(c, (x - 7 * scale, y), (x - 7 * scale, y - 4 * scale), (x - 4 * scale, y), dim(color, 0.85));
  _triangle(c, (x - 6 * scale, y + 2 * scale), (x - 10 * scale, y + 3 * scale), (x - 6 * scale, y + 3 * scale), wing);
  c.fillRect(x - 7 * scale, y, 14 * scale, 2 * scale, color);
  _ellipse(c, x + 6 * scale, y + scale, 2 * scale, 1.5 * scale, color);
  _triangle(c, (x + 2 * scale, y + 2 * scale), (x - scale, y + 2 * scale), (x - 5 * scale, y + 6 * scale), wing);
  _triangle(c, (x + 2 * scale, y + 2 * scale), (x - 5 * scale, y + 6 * scale), (x - 2 * scale, y + 6 * scale), wing);
  for (final windowX in [-2, 1, 4]) {
    c.fillRect(x + windowX * scale, y, scale, scale, 0x183050);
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
    final y = math.max(4 * scale, math.min(c.height - 7 * scale, (c.height * 0.48 + math.sin(phase * 2) * c.height * 0.12).round()));
    _plane(c, x, y, scale, color);
  }
}

const _invaderLoopSeconds = 4.0;
const _invaderSquidA = [
  '...##...',
  '..####..',
  '.######.',
  '##.##.##',
  '########',
  '..#..#..',
  '.#....#.',
  '#......#',
];
const _invaderSquidB = [
  '...##...',
  '..####..',
  '.######.',
  '##.##.##',
  '########',
  '.#....#.',
  '#..##..#',
  '.#....#.',
];
const _invaderCrabA = [
  '..#..#..',
  '...##...',
  '.######.',
  '##.##.##',
  '########',
  '#.####.#',
  '#.#..#.#',
  '...##...',
];
const _invaderCrabB = [
  '..#..#..',
  '#..##..#',
  '.######.',
  '##.##.##',
  '########',
  '#.####.#',
  '.#....#.',
  '..#..#..',
];
const _invaderOctopusA = [
  '...##...',
  '..####..',
  '.######.',
  '##.##.##',
  '########',
  '..####..',
  '.##..##.',
  '#..##..#',
];
const _invaderOctopusB = [
  '...##...',
  '..####..',
  '.######.',
  '##.##.##',
  '########',
  '.######.',
  '#..##..#',
  '.#....#.',
];
const _invaderSprites = [
  [_invaderSquidA, _invaderSquidB],
  [_invaderCrabA, _invaderCrabB],
  [_invaderOctopusA, _invaderOctopusB],
];
const _invaderCannon = [
  '...#...',
  '..###..',
  '.#####.',
];
const _invaderShield = [
  '.#####.',
  '##...##',
];
const _invaderExplosionA = [
  '#..#..#',
  '.#.#.#.',
  '..###..',
  '.#.#.#.',
  '#..#..#',
];
const _invaderExplosionB = [
  '...#...',
  '..###..',
  '.#####.',
  '..###..',
  '...#...',
];

void _drawInvaderBitmap(PanelCanvas c, List<String> bitmap, int x, int y, int w, int h, int color) {
  if (w <= 0 || h <= 0) return;
  for (var yy = 0; yy < h; yy++) {
    final sy = math.max(0, math.min(bitmap.length - 1, ((yy + 0.5) * bitmap.length / h).floor()));
    final row = bitmap[sy];
    for (var xx = 0; xx < w; xx++) {
      final sx = math.max(0, math.min(row.length - 1, ((xx + 0.5) * row.length / w).floor()));
      if (row[sx] == '#') c.set(x + xx, y + yy, color);
    }
  }
}

int _invaderCannonX(int width, int scale, double t) {
  final cannonW = 7 * scale;
  final maxX = math.max(0, width - cannonW);
  final x = ((width - cannonW) / 2 + math.sin(_phase(t, _invaderLoopSeconds)) * width * 0.38).round();
  return x.clamp(0, maxX);
}

class SpaceInvadersScene extends SimpleScene {
  SpaceInvadersScene() : super(color: 0x9BBC0F);
  @override
  String get name => 'Space Invaders';
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 4);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    final loopT = t % _invaderLoopSeconds;
    final scale = _scale(c);
    c.clear();
    final cannonW = 7 * scale;
    final cannonH = 3 * scale;
    final shieldH = 2 * scale;
    final cannonY = c.height - cannonH;
    final elementGap = c.height >= 24 ? scale : 0;
    final shieldY = cannonY - shieldH - elementGap;
    final scoreH = c.height >= 48 ? 7 : 0;
    if (scoreH > 0) {
      final score = c.width >= 50 ? 'SCORE 0370' : '0370';
      PixelFont.tiny.drawCentered(c, score, dim(color, 0.8), y: 0);
    }
    final top = scoreH;
    final bottom = math.max(top + 1, shieldY - 2);
    final rows = c.height >= 64 ? 4 : 2;
    final rowGap = c.height >= 24 ? scale : 0;
    final available = math.max(rows * 2 * scale + (rows - 1) * rowGap, bottom - top + 1);
    final rawSpriteH = (available - (rows - 1) * rowGap) ~/ rows;
    final spriteH = math.max(2 * scale, math.min(8 * scale, rawSpriteH));
    final formationH = rows * spriteH + (rows - 1) * rowGap;
    final slack = math.max(0, available - formationH);
    final baseY = top + slack ~/ 2;
    final columns = math.max(2, math.min(8, c.width ~/ (10 * scale)));
    final cellW = math.max(1, (c.width - 4 * scale) ~/ columns);
    final spriteW = math.max(1, math.min(8 * scale, cellW - 1));
    final formationW = columns * cellW;
    final formationX = (c.width - formationW) ~/ 2;

    int offsetX(double time) {
      final amplitude = math.min(2 * scale, math.max(0, formationX));
      return (math.sin(_phase(time, _invaderLoopSeconds)) * amplitude).round();
    }

    int offsetY(double time) {
      final bottomSlack = math.max(0, bottom - (baseY + formationH - 1));
      if (bottomSlack == 0 || math.sin(_phase(time, _invaderLoopSeconds) * 2) <= 0) return 0;
      return math.min(scale, bottomSlack);
    }

    final playerPhase = loopT % 1;
    final fireT = loopT - playerPhase;
    final shotIndex = fireT.floor();
    final targetColumn = (shotIndex * 2 + 1) % columns;
    final targetRow = (shotIndex + 1) % rows;
    final exploding = playerPhase >= 0.78 && playerPhase < 0.96;
    final marchX = offsetX(loopT);
    final marchY = offsetY(loopT);
    final spriteFrame = (loopT * 4).floor() % 2;
    for (var row = 0; row < rows; row++) {
      final y = baseY + marchY + row * (spriteH + rowGap);
      final bitmap = _invaderSprites[row % _invaderSprites.length][spriteFrame];
      for (var column = 0; column < columns; column++) {
        if (exploding && row == targetRow && column == targetColumn) continue;
        final x = formationX + marchX + column * cellW + (cellW - spriteW) ~/ 2;
        _drawInvaderBitmap(c, bitmap, x, y, spriteW, spriteH, color);
      }
    }

    final shieldCount = math.max(2, math.min(4, c.width ~/ (16 * scale)));
    final shieldCell = c.width ~/ shieldCount;
    final shieldW = math.max(1, math.min(7 * scale, shieldCell));
    for (var i = 0; i < shieldCount; i++) {
      final x = i * shieldCell + (shieldCell - shieldW) ~/ 2;
      _drawInvaderBitmap(c, _invaderShield, x, shieldY, shieldW, shieldH, dim(color, 0.75));
    }

    for (var i = 0; i < 2; i++) {
      final clock = (loopT + i) % 2;
      final shotPhase = clock / 2;
      if (shotPhase <= 0.04 || shotPhase >= 0.96) continue;
      final fireT = loopT - clock;
      final fireIndex = (fireT / 2).floor();
      final column = (fireIndex + i * 2) % columns;
      final x = formationX + offsetX(fireT) + column * cellW + cellW ~/ 2;
      final startY = baseY + offsetY(fireT) + formationH;
      final y = (startY + shotPhase * (cannonY - startY)).round();
      final zig = (shotPhase * 8).floor() % 2 == 0 ? 0 : scale;
      c.fillRect(x + zig, y, scale, 2 * scale, dim(color, 0.75));
      c.set(x + scale - zig, y + 2 * scale, dim(color, 0.75));
    }

    final explosionW = math.max(1, math.min(7 * scale, cellW - 1));
    final explosionH = math.max(1, math.min(5 * scale, spriteH));
    final targetX = formationX + offsetX(fireT) + targetColumn * cellW + (cellW - explosionW) ~/ 2;
    final targetY = baseY + offsetY(fireT) + targetRow * (spriteH + rowGap) + (spriteH - explosionH) ~/ 2;
    if (exploding) {
      final explosionFrame = (playerPhase * 20).floor() % 2;
      final bitmap = explosionFrame == 0 ? _invaderExplosionA : _invaderExplosionB;
      _drawInvaderBitmap(c, bitmap, targetX, targetY, explosionW, explosionH, explosionFrame == 0 ? color : dim(color, 0.55));
    }

    final cannonX = _invaderCannonX(c.width, scale, loopT);
    _drawInvaderBitmap(c, _invaderCannon, cannonX, cannonY, cannonW, cannonH, color);
    final shotX = _invaderCannonX(c.width, scale, fireT) + cannonW ~/ 2;
    final shotStartY = cannonY - 2 * scale;
    final targetCenterY = targetY + explosionH ~/ 2;
    final shotY = (shotStartY - playerPhase * (shotStartY - targetCenterY)).round();
    if (playerPhase > 0.04 && playerPhase < 0.78) {
      c.fillRect(shotX, shotY, scale, 2 * scale, color);
    }
    if (playerPhase < 0.08) {
      final muzzleX = cannonX + cannonW ~/ 2;
      c.fillRect(muzzleX, cannonY - 2 * scale, scale, scale, color);
      c.set(muzzleX - scale, cannonY - scale, color);
      c.set(muzzleX + scale, cannonY - scale, color);
    }
  }
}
