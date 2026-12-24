import 'dart:math' as math;

import '../canvas.dart';
import '../scene.dart';

/// Classic sine plasma.
class PlasmaScene extends SimpleScene {
  static const _loopSeconds = 8.0;
  @override
  String get name => 'Plasma';
  @override
  bool get supportsColor => false;
  @override
  Duration? get loopDuration => const Duration(seconds: 8);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    final phase = math.pi * 2 * (t % _loopSeconds) / _loopSeconds;
    for (var y = 0; y < c.height; y++) {
      for (var x = 0; x < c.width; x++) {
        final v = math.sin(x / 6 + phase) +
            math.sin(y / 4 + phase) +
            math.sin((x + y) / 8 + phase) +
            math.sin(math.sqrt(x * x + y * y) / 5 - phase);
        c.set(x, y, hsv((v + 4) / 8 * 360 + phase * 180 / math.pi));
      }
    }
  }
}

/// Doom-style fire rising from the bottom.
class FireScene extends SimpleScene {
  @override
  String get name => 'Fire';
  @override
  bool get supportsColor => false;
  @override
  double get fps => 12;
  late List<int> _heat;
  late int _w, _h;
  @override
  void init(int width, int height) {
    _w = width;
    _h = height;
    _heat = List.filled(_w * _h, 0);
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    for (var x = 0; x < _w; x++) {
      _heat[(_h - 1) * _w + x] = rng.nextInt(64) + 191;
    }
    for (var y = 0; y < _h - 1; y++) {
      for (var x = 0; x < _w; x++) {
        final sx = (x + rng.nextInt(3) - 1).clamp(0, _w - 1);
        _heat[y * _w + x] = math.max(0, _heat[(y + 1) * _w + sx] - rng.nextInt(28));
      }
    }
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        final h = _heat[y * _w + x];
        c.set(x, y, h < 85 ? rgb(h * 3, 0, 0) : h < 170 ? rgb(255, (h - 85) * 3, 0) : rgb(255, 255, (h - 170) * 3));
      }
    }
  }
}

/// Falling code in the film's palette: pale head, #00FF41 body, fading to dark green.
class MatrixScene extends SimpleScene {
  MatrixScene() : super(color: 0x00FF41);
  @override
  String get name => 'Matrix';
  @override
  double get fps => 10;
  late List<double> _y, _speed;
  @override
  void init(int width, int height) {
    _y = List.generate(width, (_) => rng.nextDouble() * height * 2 - height);
    _speed = List.generate(width, (_) => 6 + rng.nextDouble() * 14);
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    // fade red/blue faster than green so trails stay green
    final b = c.rgbBytes;
    for (var i = 0; i < b.length; i += 3) {
      b[i] = (b[i] * 0.45).floor();
      b[i + 1] = (b[i + 1] * 0.78).floor();
      b[i + 2] = (b[i + 2] * 0.45).floor();
    }
    for (var x = 0; x < c.width; x++) {
      _y[x] += _speed[x] * dt;
      if (_y[x] > c.height + 4) {
        _y[x] = -rng.nextInt(c.height * 2).toDouble();
        _speed[x] = 6 + rng.nextDouble() * 14;
      }
      final y = _y[x].floor();
      c.set(x, y, 0xC8FFC8); // pale head
      c.set(x, y - 1, color); // #00FF41
    }
  }
}

/// Diagonal rainbow wave.
class RainbowScene extends SimpleScene {
  @override
  String get name => 'Rainbow';
  @override
  bool get supportsColor => false;
  @override
  Duration? get loopDuration => const Duration(seconds: 3);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    for (var y = 0; y < c.height; y++) {
      for (var x = 0; x < c.width; x++) {
        c.set(x, y, hsv((x * 4 + y * 6 - t * 120)));
      }
    }
  }
}

/// Flying through white stars (brightness by distance, slight twinkle).
class StarfieldScene extends SimpleScene {
  StarfieldScene({super.color = 0xFFFFFF});
  @override
  String get name => 'Starfield';
  @override
  bool get supportsColor => false;
  @override
  double get fps => 12;
  final _stars = <List<double>>[]; // x,y,z,tint
  @override
  void init(int width, int height) {
    for (var i = 0; i < 45; i++) {
      _stars.add([rng.nextDouble() * 2 - 1, rng.nextDouble() * 2 - 1, rng.nextDouble(), rng.nextDouble()]);
    }
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.clear();
    for (final s in _stars) {
      s[2] -= dt * 0.25;
      if (s[2] <= 0.02) {
        s[0] = rng.nextDouble() * 2 - 1;
        s[1] = rng.nextDouble() * 2 - 1;
        s[2] = 1;
      }
      final px = (c.width / 2 + s[0] / s[2] * c.width / 2).round();
      final py = (c.height / 2 + s[1] / s[2] * c.height / 2).round();
      final twinkle = 0.85 + 0.15 * math.sin(t * 6 + s[3] * 40);
      final k = ((1 - s[2]) * twinkle).clamp(0.08, 1.0);
      // real stars: white, a few faintly warm or cool
      final tint = s[3] < 0.15 ? 0xFFF0D0 : s[3] > 0.85 ? 0xD8E8FF : 0xFFFFFF;
      c.set(px, py, dim(tint, k));
    }
  }
}

/// Warp speed: stars streak outward from the centre, with periodic jumps to warp.
class WarpScene extends SimpleScene {
  WarpScene({super.color = 0xFFFFFF});
  @override
  String get name => 'Warp';
  @override
  double get fps => 15;
  final _stars = <List<double>>[]; // angle, dist (0..1), speed, tint
  double _warp = 0; // 0 cruise .. 1 full warp
  @override
  void init(int width, int height) {
    for (var i = 0; i < 60; i++) {
      _stars.add([rng.nextDouble() * math.pi * 2, rng.nextDouble(), 0.3 + rng.nextDouble(), rng.nextDouble()]);
    }
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    // 6 s cruise, 2 s ramp, 6 s warp, 2 s ramp down
    final phase = t % 16;
    _warp = phase < 6 ? 0 : phase < 8 ? (phase - 6) / 2 : phase < 14 ? 1 : (16 - phase) / 2;
    c.fade(0.35);
    final cx = c.width / 2, cy = c.height / 2;
    final rx = c.width / 2 + 2, ry = c.height / 2 + 2;
    final stretch = 1 + _warp * 10;
    for (final s in _stars) {
      final d0 = s[1];
      s[1] += dt * s[2] * (0.25 + _warp * 1.8) * (0.3 + s[1]);
      if (s[1] > 1.2) {
        s[0] = rng.nextDouble() * math.pi * 2;
        s[1] = 0.02 + rng.nextDouble() * 0.1;
        s[2] = 0.3 + rng.nextDouble();
      }
      final tail = (s[1] - (s[1] - d0) * stretch).clamp(0.0, 1.2);
      final x0 = (cx + math.cos(s[0]) * tail * rx).round(), y0 = (cy + math.sin(s[0]) * tail * ry).round();
      final x1 = (cx + math.cos(s[0]) * s[1] * rx).round(), y1 = (cy + math.sin(s[0]) * s[1] * ry).round();
      final k = (0.2 + s[1] * 0.8).clamp(0.0, 1.0);
      final tint = _warp > 0.5 ? mix(color, 0xA0C8FF, _warp - 0.5) : color;
      c.line(x0, y0, x1, y1, dim(tint, k));
    }
  }
}

/// Random coloured sparkles with trails.
class SparkleScene extends SimpleScene {
  @override
  String get name => 'Sparkle';
  @override
  bool get supportsColor => false;
  @override
  double get fps => 10;
  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.fade(0.8);
    for (var i = 0; i < c.width * c.height ~/ 40 + 1; i++) {
      c.set(rng.nextInt(c.width), rng.nextInt(c.height), hsv(rng.nextDouble() * 360, 0.7));
    }
  }
}

/// Bouncing balls that light up where they hit.
class BallsScene extends SimpleScene {
  @override
  String get name => 'Bouncing balls';
  @override
  bool get supportsColor => false;
  @override
  double get fps => 12;
  final _b = <List<double>>[]; // x,y,vx,vy,hue
  @override
  void init(int width, int height) {
    for (var i = 0; i < 5; i++) {
      _b.add([rng.nextDouble() * width, rng.nextDouble() * height, rng.nextDouble() * 20 - 10,
        rng.nextDouble() * 12 - 6, i * 72.0]);
    }
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.fade(0.6);
    for (final b in _b) {
      b[0] += b[2] * dt;
      b[1] += b[3] * dt;
      if (b[0] < 0 || b[0] >= c.width) b[2] = -b[2];
      if (b[1] < 0 || b[1] >= c.height) b[3] = -b[3];
      b[0] = b[0].clamp(0, c.width - 1.0);
      b[1] = b[1].clamp(0, c.height - 1.0);
      c.set(b[0].round(), b[1].round(), hsv(b[4]));
    }
  }
}

/// Conway's Game of Life, reseeded when it dies out.
class LifeScene extends SimpleScene {
  LifeScene() : super(color: 0x40C0FF);
  @override
  String get name => 'Game of Life';
  @override
  double get fps => 6;
  late List<bool> _g;
  late int _w, _h;
  int _still = 0;
  @override
  void init(int width, int height) {
    _w = width;
    _h = height;
    _seed();
  }

  void _seed() => _g = List.generate(_w * _h, (_) => rng.nextDouble() < 0.3);

  @override
  void draw(PanelCanvas c, double t, double dt) {
    final n = List<bool>.filled(_w * _h, false);
    var alive = 0, changed = 0;
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        var k = 0;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            if ((dx != 0 || dy != 0) && _g[((y + dy + _h) % _h) * _w + (x + dx + _w) % _w]) k++;
          }
        }
        final a = _g[y * _w + x];
        n[y * _w + x] = a ? (k == 2 || k == 3) : k == 3;
        if (n[y * _w + x]) alive++;
        if (n[y * _w + x] != a) changed++;
      }
    }
    _still = changed == 0 ? _still + 1 : 0;
    _g = n;
    if (alive == 0 || _still > 5) _seed();
    for (var i = 0; i < _g.length; i++) {
      c.set(i % _w, i ~/ _w, _g[i] ? color : 0);
    }
  }
}

/// Lava lamp made of metaballs.
class LavaScene extends SimpleScene {
  static const _loopSeconds = 8.0;
  @override
  String get name => 'Lava lamp';
  @override
  bool get supportsColor => false;
  @override
  Duration? get loopDuration => const Duration(seconds: 8);
  @override
  void draw(PanelCanvas c, double t, double dt) {
    final phase = math.pi * 2 * (t % _loopSeconds) / _loopSeconds;
    final blobs = [
      for (var i = 0; i < 4; i++)
        (c.width / 2 + math.sin(phase + i * 1.7) * c.width / 2.5, c.height / 2 + math.cos(phase + i * 2.1) * c.height / 2.5)
    ];
    for (var y = 0; y < c.height; y++) {
      for (var x = 0; x < c.width; x++) {
        var v = 0.0;
        for (final (bx, by) in blobs) {
          v += 12 / (1 + (x - bx) * (x - bx) / 4 + (y - by) * (y - by));
        }
        c.set(x, y, v > 2.5 ? hsv(300 + v * 8, 0.9) : v > 1.2 ? rgb(60, 0, 40) : 0);
      }
    }
  }
}

/// Christmas trees with twinkling baubles, stars, snowy ground and falling snow.
class ChristmasScene extends SimpleScene {
  static const _loopSeconds = 4.0;
  ChristmasScene() : super(color: 0xFFD700);
  @override
  String get name => 'Christmas';
  @override
  double get fps => 10;
  @override
  Duration? get loopDuration => const Duration(seconds: 4);
  final _snow = <List<double>>[]; // x,y,cycles,phase,brightness
  static const _baubleColors = [0xFF2020, 0xFFD700, 0x2060FF, 0xFF40C0, 0x40FF40];
  static const _landscapeTrees = [
    (0.18, 0.65, 0.85, 0),
    (0.50, 0.95, 1.00, 1),
    (0.82, 0.75, 0.90, 2),
  ];
  static const _singleTree = [(0.50, 0.90, 1.00, 0)];

  @override
  void init(int width, int height) {
    _snow.clear();
    for (var i = 0; i < width * height ~/ 24 + 4; i++) {
      final speed = 1.5 + rng.nextDouble() * 3;
      final cycles = (speed * _loopSeconds / height).round().clamp(1, 1000);
      _snow.add([
        rng.nextDouble() * width,
        rng.nextDouble() * height,
        cycles.toDouble(),
        rng.nextDouble() * 6.28,
        0.5 + rng.nextDouble() * 0.5,
      ]);
    }
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    final loopT = t % _loopSeconds;
    final phase = math.pi * 2 * loopT / _loopSeconds;
    c.clear();
    final groundY = c.height - 2;
    for (var x = 0; x < c.width; x++) {
      c.set(x, groundY, hsv(205, 0.25, 0.75 + 0.15 * (x % 2)));
      c.set(x, groundY + 1, hsv(215, 0.35, 0.45));
      if (x % 4 != 0) c.set(x, groundY - 1, dim(0xC0D8E8, 0.45));
    }
    final trees = c.width >= 32 ? _landscapeTrees : _singleTree;
    final maxTreeHeight = math.max(3, groundY - 2);
    for (final tree in trees) {
      final cx = (c.width * tree.$1).round();
      final treeHeight = math.max(3, (maxTreeHeight * tree.$2).round());
      final bottom = groundY - 2;
      final top = bottom - treeHeight + 1;
      final halfWidth = math.max(2, math.min(c.width ~/ 8, (treeHeight * 0.42 * tree.$3).round()));
      int halfAt(int y) => ((y - top) / (treeHeight - 1) * halfWidth).round();
      for (var y = top; y <= bottom; y++) {
        final half = halfAt(y);
        for (var x = cx - half; x <= cx + half; x++) {
          final edge = half > 0 && (x == cx - half || x == cx + half);
          final snowyEdge = edge && (y + tree.$4) % 3 == 0;
          c.set(x, y, snowyEdge ? dim(0xD8F0FF, 0.75) : hsv(140, 0.85, 0.32 + 0.18 * ((x + y) % 2)));
        }
      }
      c.set(cx, groundY - 1, rgb(100, 60, 30));
      if (halfWidth >= 5) c.set(cx + 1, groundY - 1, rgb(100, 60, 30));
      final ornamentCount = math.max(2, treeHeight ~/ 3);
      for (var i = 0; i < ornamentCount; i++) {
        final oy = top + 1 + (i * 3 + tree.$4) % (treeHeight - 2);
        final half = halfAt(oy) - 1;
        if (half < 1) continue;
        final ox = cx - half + (i * 5 + tree.$4 * 2) % (half * 2 + 1);
        final blink = 0.55 + 0.45 * math.sin(phase * 2 + i * 1.3 + tree.$4);
        c.set(ox, oy, dim(_baubleColors[(i + tree.$4) % _baubleColors.length], blink));
      }
      final starY = top - 1;
      final starK = 0.8 + 0.2 * math.sin(phase * 2 + tree.$4);
      c.set(cx, starY, dim(color, starK));
      if (halfWidth >= 3 && starY > 0) {
        c.set(cx - 1, starY, dim(color, starK * 0.65));
        c.set(cx + 1, starY, dim(color, starK * 0.65));
        c.set(cx, starY - 1, dim(color, starK * 0.65));
      }
    }
    for (final s in _snow) {
      final y = (s[1] + loopT / _loopSeconds * s[2] * c.height) % c.height;
      final sx = (s[0] + math.sin(phase + s[3]) * 1.5).round() % c.width;
      final existing = c.get(sx, y.round());
      if (existing == 0) c.set(sx, y.round(), dim(0xFFFFFF, s[4]));
    }
  }
}

/// Rockets launch from the bottom and burst into gravity-driven sparks.
class FireworksScene extends SimpleScene {
  @override
  String get name => 'Fireworks';
  @override
  bool get supportsColor => false;
  @override
  double get fps => 15;
  final _rockets = <List<double>>[]; // x,y,vy,targetY,hue
  final _sparks = <List<double>>[]; // x,y,vx,vy,life,hue
  double _nextLaunch = 0.5;

  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.fade(0.55);
    if (t >= _nextLaunch) {
      _nextLaunch = t + 0.6 + rng.nextDouble() * 1.4;
      _rockets.add([
        c.width * 0.15 + rng.nextDouble() * c.width * 0.7,
        c.height - 1.0,
        -(c.height * 0.9 + rng.nextDouble() * c.height * 0.6),
        c.height * (0.15 + rng.nextDouble() * 0.35),
        rng.nextDouble() * 360,
      ]);
    }
    // rockets rise, then explode
    for (var i = _rockets.length - 1; i >= 0; i--) {
      final r = _rockets[i];
      r[1] += r[2] * dt;
      r[2] += c.height * 1.2 * dt; // gravity slows the rise
      c.set(r[0].round(), r[1].round(), 0xFFF0C0);
      if (r[1] <= r[3] || r[2] >= 0) {
        for (var k = 0; k < 28; k++) {
          final a = rng.nextDouble() * math.pi * 2;
          final sp = 4 + rng.nextDouble() * c.width * 0.35;
          _sparks.add([r[0], r[1], math.cos(a) * sp, math.sin(a) * sp, 0.8 + rng.nextDouble() * 0.8, r[4]]);
        }
        _rockets.removeAt(i);
      }
    }
    // sparks fly outward, fall, and fade
    for (var i = _sparks.length - 1; i >= 0; i--) {
      final s = _sparks[i];
      s[0] += s[2] * dt;
      s[1] += s[3] * dt;
      s[3] += c.height * 1.6 * dt;
      s[2] *= 0.985;
      s[4] -= dt;
      if (s[4] <= 0) {
        _sparks.removeAt(i);
        continue;
      }
      final k = s[4].clamp(0.0, 1.0);
      c.add(s[0].round(), s[1].round(), dim(hsv(s[5], 0.9), k));
      if (rng.nextDouble() < 0.3) {
        c.add((s[0] - s[2] * dt * 2).round(), (s[1] - s[3] * dt * 2).round(), dim(hsv(s[5], 0.9), k * 0.5));
      }
    }
  }
}

/// Droplets hit a dark pond and send out interfering circular ripples.
class RippleScene extends SimpleScene {
  RippleScene() : super(color: 0x30A0FF);
  @override
  String get name => 'Ripple';
  @override
  double get fps => 12;
  final _drops = <List<double>>[]; // x,y,startTime
  double _nextDrop = 0;

  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.clear();
    if (t >= _nextDrop) {
      _nextDrop = t + 0.4 + rng.nextDouble() * 0.5;
      _drops.add([rng.nextDouble() * c.width, rng.nextDouble() * c.height, t]);
    }
    _drops.removeWhere((d) => t - d[2] > 2.0);
    final speed = (c.width + c.height) / 6;
    for (var y = 0; y < c.height; y++) {
      for (var x = 0; x < c.width; x++) {
        var v = 0.0;
        for (final d in _drops) {
          final age = t - d[2];
          final dx = x - d[0], dy = y - d[1];
          final dist = math.sqrt(dx * dx + dy * dy);
          final band = (dist - age * speed).abs();
          if (band < 2) {
            // bright crest with a dimmer trailing ring behind it
            v += (1 - band / 2) * (1 - age / 2.0);
            final trail = (dist - age * speed + 3).abs();
            if (trail < 1.5) v += 0.4 * (1 - trail / 1.5) * (1 - age / 2.0);
          }
        }
        if (v > 0.04) {
          c.set(x, y, dim(color, v.clamp(0.0, 1.0)));
        }
      }
    }
  }
}

/// DVD-screensaver bounce: a glowing block ricochets and changes hue per wall hit.
class DvdScene extends SimpleScene {
  @override
  String get name => 'DVD bounce';
  @override
  bool get supportsColor => false;
  @override
  double get fps => 15;
  double _x = 0, _y = 0, _vx = 0, _vy = 0, _hue = 0;
  static const _w = 6, _h = 3;

  @override
  void init(int width, int height) {
    _x = width / 2 - _w / 2;
    _y = height / 2 - _h / 2;
    _vx = width * 0.55;
    _vy = height * 0.8;
    _hue = rng.nextDouble() * 360;
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.fade(0.7);
    _x += _vx * dt;
    _y += _vy * dt;
    var hit = false;
    if (_x <= 0 || _x + _w >= c.width) {
      _vx = -_vx;
      _x = _x.clamp(0.0, (c.width - _w).toDouble());
      hit = true;
    }
    if (_y <= 0 || _y + _h >= c.height) {
      _vy = -_vy;
      _y = _y.clamp(0.0, (c.height - _h).toDouble());
      hit = true;
    }
    if (hit) _hue = (_hue + 47 + rng.nextDouble() * 60) % 360;
    final col = hsv(_hue, 0.85);
    c.fillRect(_x.round(), _y.round(), _w, _h, col);
    c.rect(_x.round(), _y.round(), _w, _h, dim(0xFFFFFF, 0.8));
  }
}

/// Meteors streak diagonally across the sky, leaving fading trails.
class MeteorScene extends SimpleScene {
  MeteorScene() : super(color: 0xFFF4E0);
  @override
  String get name => 'Meteors';
  @override
  double get fps => 15;
  final _meteors = <List<double>>[]; // x,y,vx,vy,life
  double _nextSpawn = 0.3;

  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.fade(0.75);
    if (t >= _nextSpawn) {
      _nextSpawn = t + 0.15 + rng.nextDouble() * 0.5;
      final fromLeft = rng.nextDouble() < 0.5;
      final speed = c.width * (0.5 + rng.nextDouble() * 0.5);
      _meteors.add([
        fromLeft ? -2.0 : c.width + 2.0,
        rng.nextDouble() * c.height * 0.4,
        fromLeft ? speed : -speed,
        speed * (0.25 + rng.nextDouble() * 0.35),
        1.6 + rng.nextDouble(),
      ]);
    }
    for (var i = _meteors.length - 1; i >= 0; i--) {
      final m = _meteors[i];
      final px = m[0], py = m[1];
      m[0] += m[2] * dt;
      m[1] += m[3] * dt;
      m[4] -= dt;
      if (m[4] <= 0 || m[0] < -4 || m[0] > c.width + 4 || m[1] > c.height + 2) {
        _meteors.removeAt(i);
        continue;
      }
      final k = (m[4] / 2.6).clamp(0.0, 1.0);
      c.line(px.round(), py.round(), m[0].round(), m[1].round(), dim(color, k));
      c.set(m[0].round(), m[1].round(), dim(0xFFFFFF, k));
    }
  }
}
