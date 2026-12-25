import 'dart:math' as math;

import '../canvas.dart';
import '../fonts.dart';
import '../scene.dart';

void _gameOver(PanelCanvas c, int score) {
  c.clear();
  final f = PixelFont.fitting(c.height ~/ 2);
  f.drawCentered(c, 'GAME OVER', 0xFF4040, y: 0);
  f.drawCentered(c, '$score', 0xFFFFFF, y: f.h + 1);
}

/// Base for games: an auto-player takes over after [idleSeconds] without input, or always
/// when `setParam('auto', true)`. Any real input hands control back.
abstract class GameScene extends Scene {
  bool autoplay = false;
  double _lastInput = -100, _now = 0;
  @override
  bool get supportsAutoPlay => true;
  double get idleSeconds => 3;
  bool get autoPilot => autoplay || _now - _lastInput > idleSeconds;

  @override
  void setParam(String key, Object value) {
    if (key == 'auto' && value is bool) autoplay = value;
  }

  /// Subclasses call this at the start of draw().
  void tick(double t) => _now = t;

  /// Subclasses call this from onInput for real (non-auto) input.
  void touched() {
    _lastInput = _now;
    autoplay = false;
  }

  /// Restart after a game over when nobody is playing.
  double _deadSince = -1;
  bool autoRestart(bool dead, double t) {
    if (!dead) {
      _deadSince = -1;
      return false;
    }
    _deadSince = _deadSince < 0 ? t : _deadSince;
    return autoPilot && t - _deadSince > 2.5;
  }
}

/// Snake. Arrows steer, action restarts.
class SnakeScene extends GameScene {
  @override
  String get name => 'Snake';
  @override
  double get fps => 6;
  late int _w, _h;
  var _body = <(int, int)>[];
  var _dir = (1, 0), _next = (1, 0);
  late (int, int) _food;
  bool _dead = false;
  int _score = 0;

  @override
  void init(int width, int height) {
    _w = width;
    _h = height;
    _reset();
  }

  void _reset() {
    _body = [(_w ~/ 2, _h ~/ 2), (_w ~/ 2 - 1, _h ~/ 2), (_w ~/ 2 - 2, _h ~/ 2)];
    _dir = _next = (1, 0);
    _dead = false;
    _score = 0;
    _spawn();
  }

  void _spawn() {
    do {
      _food = (rng.nextInt(_w), rng.nextInt(_h));
    } while (_body.contains(_food));
  }

  static const _dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)];

  @override
  bool onInput(SceneInput input) {
    touched();
    if (input == SceneInput.back) {
      _reset();
      return true;
    }
    final d = switch (input) {
      SceneInput.up => (0, -1),
      SceneInput.down => (0, 1),
      SceneInput.left => (-1, 0),
      SceneInput.right => (1, 0),
      _ => null,
    };
    if (input == SceneInput.action && _dead) _reset();
    if (d == null || (d.$1 == -_dir.$1 && d.$2 == -_dir.$2)) return d == null;
    _next = d;
    return true;
  }

  (int, int) _step((int, int) p, (int, int) d) => ((p.$1 + d.$1 + _w) % _w, (p.$2 + d.$2 + _h) % _h);

  int _freeAround((int, int) p) => _dirs.where((d) => !_body.contains(_step(p, d))).length;

  void _autoSteer() {
    final head = _body.first;
    var best = _dir;
    var bestScore = -1e9;
    for (final d in _dirs) {
      if (d.$1 == -_dir.$1 && d.$2 == -_dir.$2) continue;
      final n = _step(head, d);
      if (_body.contains(n) && n != _body.last) continue; // tail moves away, so it's safe
      final dx = math.min((n.$1 - _food.$1).abs(), _w - (n.$1 - _food.$1).abs());
      final dy = math.min((n.$2 - _food.$2).abs(), _h - (n.$2 - _food.$2).abs());
      final score = -(dx + dy) * 1.0 + _freeAround(n) * 2.5 + (d == _dir ? 0.3 : 0);
      if (score > bestScore) {
        bestScore = score;
        best = d;
      }
    }
    _next = best;
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    tick(t);
    if (_dead) {
      _gameOver(c, _score);
      if (autoRestart(true, t)) _reset();
      return;
    }
    if (autoPilot) _autoSteer();
    _dir = _next;
    final head = _step(_body.first, _dir);
    if (_body.contains(head) && head != _body.last) {
      _dead = true;
      return;
    }
    _body.insert(0, head);
    if (head == _food) {
      _score++;
      _spawn();
    } else {
      _body.removeLast();
    }
    c.clear();
    for (var i = 0; i < _body.length; i++) {
      c.set(_body[i].$1, _body[i].$2, i == 0 ? 0xFFFFFF : hsv(100 + i * 3, 0.9, 1 - i / (_body.length + 8)));
    }
    c.set(_food.$1, _food.$2, (t * 4).floor().isEven ? 0xFF2020 : 0xFF8000);
  }
}

/// Pong. up/down move the left paddle; the auto-player takes over when idle.
class PongScene extends GameScene {
  @override
  String get name => 'Pong';
  @override
  double get fps => 15;
  late int _w, _h;
  double _bx = 0, _by = 0, _vx = 20, _vy = 9, _p1 = 0, _p2 = 0;
  int _s1 = 0, _s2 = 0;
  int get _ph => math.max(3, _h ~/ 4);

  @override
  void init(int width, int height) {
    _w = width;
    _h = height;
    _reset();
  }

  void _reset() {
    _s1 = _s2 = 0;
    _p1 = _p2 = (_h - _ph) / 2;
    _serve();
  }

  void _serve() {
    _bx = _w / 2;
    _by = _h / 2;
    _vx = (rng.nextBool() ? 1 : -1) * (14 + rng.nextDouble() * 6);
    _vy = (rng.nextDouble() - 0.5) * 16;
  }

  @override
  bool onInput(SceneInput input) {
    touched();
    if (input == SceneInput.back) {
      _reset();
      return true;
    }
    if (input == SceneInput.up) _p1 = math.max(0, _p1 - 2);
    if (input == SceneInput.down) _p1 = math.min(_h - _ph.toDouble(), _p1 + 2);
    return input == SceneInput.up || input == SceneInput.down;
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    tick(t);
    _bx += _vx * dt;
    _by += _vy * dt;
    if (_by < 0 || _by > _h - 1) {
      _vy = -_vy;
      _by = _by.clamp(0, _h - 1.0);
    }
    double follow(double p, double maxStep) => (p + ((_by - _ph / 2) - p).clamp(-maxStep, maxStep)).clamp(0, _h - _ph.toDouble());
    _p2 = follow(_p2, dt * 18);
    if (autoPilot) _p1 = follow(_p1, dt * 16); // slightly slower: rallies end eventually
    if (_bx <= 1 && _by >= _p1 - 1 && _by <= _p1 + _ph) {
      _vx = -_vx * 1.05;
      _bx = 1;
      _vy += (_by - (_p1 + _ph / 2)) * 3;
    }
    if (_bx >= _w - 2 && _by >= _p2 - 1 && _by <= _p2 + _ph) {
      _vx = -_vx * 1.05;
      _bx = _w - 2.0;
      _vy += (_by - (_p2 + _ph / 2)) * 3;
    }
    if (_bx < 0) {
      _s2++;
      _serve();
    }
    if (_bx > _w) {
      _s1++;
      _serve();
    }
    c.clear();
    for (var y = 0; y < _h; y += 2) {
      c.set(_w ~/ 2, y, 0x303030);
    }
    c.fillRect(0, _p1.round(), 1, _ph, 0x40C0FF);
    c.fillRect(_w - 1, _p2.round(), 1, _ph, 0xFF8040);
    c.set(_bx.round(), _by.round(), 0xFFFFFF);
    final f = PixelFont.tiny;
    f.draw(c, '$_s1', _w ~/ 2 - f.w - 2, 0, 0x40C0FF);
    f.draw(c, '$_s2', _w ~/ 2 + 2, 0, 0xFF8040);
  }
}

/// Breakout. left/right move the paddle; action launches / restarts.
class BreakoutScene extends GameScene {
  @override
  String get name => 'Breakout';
  @override
  double get fps => 15;
  late int _w, _h;
  late List<bool> _bricks;
  late int _rows, _cols, _bw;
  double _px = 0, _bx = 0, _by = 0, _vx = 0, _vy = 0, _idle = 0;
  bool _launched = false, _dead = false;
  int _score = 0, _lives = 3;
  int get _pw => math.max(3, _w ~/ 8);

  @override
  void init(int width, int height) {
    _w = width;
    _h = height;
    _bw = width >= 32 ? 3 : 2;
    _cols = width ~/ (_bw + 1);
    _rows = math.max(2, height ~/ 5);
    _reset();
  }

  void _reset() {
    _bricks = List.filled(_rows * _cols, true);
    _score = 0;
    _lives = 3;
    _dead = false;
    _px = (_w - _pw) / 2;
    _launched = false;
    _idle = 0;
  }

  void _launch() {
    _launched = true;
    _vx = (rng.nextDouble() - 0.5) * 20;
    _vy = -14;
  }

  @override
  bool onInput(SceneInput input) {
    touched();
    if (input == SceneInput.back) {
      _reset();
      return true;
    }
    if (input == SceneInput.left) _px = math.max(0, _px - 2);
    if (input == SceneInput.right) _px = math.min(_w - _pw.toDouble(), _px + 2);
    if (input == SceneInput.action) {
      if (_dead) {
        _reset();
      } else if (!_launched) {
        _launch();
      }
    }
    return true;
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    tick(t);
    if (_dead) {
      _gameOver(c, _score);
      if (autoRestart(true, t)) _reset();
      return;
    }
    if (autoPilot) {
      final target = _bx - _pw / 2 + (_vx > 0 ? 0.5 : -0.5);
      _px = (_px + (target - _px).clamp(-dt * 40, dt * 40)).clamp(0, _w - _pw.toDouble());
      _idle += dt;
      if (!_launched && _idle > 1) _launch();
    }
    if (!_launched) {
      _bx = _px + _pw / 2;
      _by = _h - 2.0;
    } else {
      _idle = 0;
      _bx += _vx * dt;
      _by += _vy * dt;
      if (_bx < 0 || _bx > _w - 1) {
        _vx = -_vx;
        _bx = _bx.clamp(0, _w - 1.0);
      }
      if (_by < 0) {
        _vy = -_vy;
        _by = 0;
      }
      if (_by >= _h - 2 && _bx >= _px - 1 && _bx <= _px + _pw) {
        _vy = -_vy.abs();
        _vx += (_bx - (_px + _pw / 2)) * 4;
        _by = _h - 2.0;
      }
      if (_by > _h) {
        _lives--;
        _launched = false;
        if (_lives == 0) _dead = true;
      }
      final r = _by.floor() ~/ 2, col = _bx.floor() ~/ (_bw + 1);
      if (r < _rows && col < _cols && _bricks[r * _cols + col]) {
        _bricks[r * _cols + col] = false;
        _vy = -_vy;
        _score += 10;
        if (!_bricks.contains(true)) _bricks = List.filled(_rows * _cols, true);
      }
    }
    c.clear();
    for (var r = 0; r < _rows; r++) {
      for (var col = 0; col < _cols; col++) {
        if (_bricks[r * _cols + col]) c.fillRect(col * (_bw + 1), r * 2, _bw, 1, hsv(r * 50.0));
      }
    }
    c.fillRect(_px.round(), _h - 1, _pw, 1, 0x40C0FF);
    c.set(_bx.round(), _by.round(), 0xFFFFFF);
    for (var i = 0; i < _lives; i++) {
      c.set(_w - 1 - i * 2, 0, 0xFF4040);
    }
  }
}

/// Flappy-style: action flaps, fly through the gaps.
class FlappyScene extends GameScene {
  @override
  String get name => 'Flappy';
  @override
  double get fps => 15;
  late int _w, _h;
  double _y = 0, _vy = 0;
  final _pipes = <List<double>>[]; // x, gapY
  int _score = 0;
  bool _dead = false, _started = false;
  int get _gap => math.max(4, _h ~/ 3);

  @override
  void init(int width, int height) {
    _w = width;
    _h = height;
    _reset();
  }

  void _reset() {
    _y = _h / 2;
    _vy = 0;
    _pipes.clear();
    for (var i = 0; i < 3; i++) {
      _pipes.add([_w + i * (_w / 2.5), 1 + rng.nextInt(math.max(1, _h - _gap - 2)).toDouble()]);
    }
    _score = 0;
    _dead = false;
    _started = false;
  }

  void _flap() {
    _started = true;
    _vy = -18;
  }

  @override
  bool onInput(SceneInput input) {
    touched();
    if (input == SceneInput.back) {
      _reset();
      return true;
    }
    if (input == SceneInput.action || input == SceneInput.up) {
      _dead ? _reset() : _flap();
      return true;
    }
    return false;
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    tick(t);
    if (_dead) {
      _gameOver(c, _score);
      if (autoRestart(true, t)) _reset();
      return;
    }
    if (autoPilot) {
      final next = _pipes.where((p) => p[0] >= 2).reduce((a, b) => a[0] < b[0] ? a : b);
      final target = next[1] + _gap / 2 + 0.5;
      if (!_started || (_y > target && _vy > -4)) _flap();
    }
    if (_started) {
      _vy += 50 * dt;
      _y += _vy * dt;
      for (final p in _pipes) {
        p[0] -= 12 * dt;
        if (p[0] < -2) {
          p[0] += _pipes.length * (_w / 2.5);
          p[1] = 1 + rng.nextInt(math.max(1, _h - _gap - 2)).toDouble();
          _score++;
        }
        if (p[0].round() >= 3 && p[0].round() <= 4 && (_y < p[1] || _y > p[1] + _gap)) _dead = true;
      }
      if (_y < 0 || _y >= _h) _dead = true;
    }
    c.clear();
    for (final p in _pipes) {
      final x = p[0].round();
      c.fillRect(x, 0, 2, p[1].round(), 0x30C030);
      c.fillRect(x, p[1].round() + _gap, 2, _h, 0x30C030);
    }
    c.set(3, _y.round(), 0xFFE000);
    c.set(4, _y.round(), 0xFF8000);
    PixelFont.tiny.draw(c, '$_score', _w - 9, 0, 0xFFFFFF);
  }
}

class _ImpactShot {
  double x, y;
  _ImpactShot(this.x, this.y);
}

class _ImpactTarget {
  double x, y, baseY, phase = 0;
  final int kind, w, h;
  final double drift;
  _ImpactTarget(this.x, this.baseY, this.kind, this.drift, int scale)
      : y = baseY,
        w = (kind == 0 ? 5 : 9) * scale,
        h = 5 * scale;
}

class _ImpactParticle {
  double x, y, vx, vy, life;
  _ImpactParticle(this.x, this.y, this.vx, this.vy, this.life);
}

const _impactShip = [
  '..#...',
  '.####.',
  '######',
  '.####.',
  '..#...',
];
const _impactEnemy = [
  '..#...#..',
  '.#######.',
  '##.###.##',
  '#########',
  '.##...##.',
];
const _impactRockA = [
  '.###.',
  '#####',
  '##.##',
  '#####',
  '.###.',
];
const _impactRockB = [
  '.##..',
  '####.',
  '.####',
  '#####',
  '..##.',
];
const _impactLife = [
  '...#.',
  '..###',
  '.#####',
  '..###',
  '...#.',
];

void _drawImpactBitmap(PanelCanvas c, List<String> bitmap, int x, int y, int scale, int color) {
  for (var row = 0; row < bitmap.length; row++) {
    for (var col = 0; col < bitmap[row].length; col++) {
      if (bitmap[row][col] == '#') c.fillRect(x + col * scale, y + row * scale, scale, scale, color);
    }
  }
}

class SpaceImpactScene extends GameScene {
  static const _ink = 0x9BBC0F;
  final math.Random _random;
  SpaceImpactScene({math.Random? random}) : _random = random ?? rng;

  late int _w, _h;
  double _shipY = 0, _cooldown = 0, _invincible = 0, _spawnIn = 0, _terrainOffset = 0;
  final _shots = <_ImpactShot>[];
  final _targets = <_ImpactTarget>[];
  final _particles = <_ImpactParticle>[];
  int _score = 0, _lives = 3, _level = 1;
  bool _dead = false;

  @override
  String get name => 'Space Impact';
  @override
  double get fps => 15;

  int get score => _score;
  int get lives => _lives;
  double get shipY => _shipY;
  int get shotCount => _shots.length;
  List<(double, double)> get targets => [for (final target in _targets) (target.x, target.y)];

  int get _scale => _w >= 96 && _h >= 24 ? 2 : 1;
  int get _shipW => 6 * _scale;
  int get _shipH => 5 * _scale;
  int get _targetH => 5 * _scale;
  int get _hudH => _h >= 24 ? 7 : 6;
  int get _terrainBase => _h >= 24 ? 3 : 2;
  int get _shipX => math.max(1, _w ~/ 12);
  double get _shipMinY => _hudH.toDouble();
  double get _shipMaxY => math.max(_shipMinY, (_h - _shipH - 1).toDouble());
  double get _centerY => ((_shipMinY + _shipMaxY) / 2).round().toDouble();
  double get _targetMaxY => math.max(_hudH, _h - _terrainBase - _targetH - 1).toDouble();

  @override
  void init(int width, int height) {
    _w = width;
    _h = height;
    _reset();
    if (!autoplay) touched();
  }

  void _reset() {
    _shipY = _centerY;
    _cooldown = 0;
    _invincible = 0;
    _spawnIn = 1.4;
    _terrainOffset = 0;
    _score = 0;
    _lives = 3;
    _level = 1;
    _dead = false;
    _shots.clear();
    _targets.clear();
    _particles.clear();
    _spawnTarget(_w * 0.68, _centerY + (_shipH - _targetH) / 2, 0, 0);
    final enemyX = _w >= 48 ? _w - 10 * _scale : _w + 2 * _scale;
    _spawnTarget(enemyX.toDouble(), null, 1, 1.5);
  }

  void _spawnTarget(double x, double? y, int kind, double drift) {
    final range = math.max(1, (_targetMaxY - _hudH + 1).round());
    final top = y ?? (_hudH + _random.nextInt(range)).toDouble();
    _targets.add(_ImpactTarget(x, top, kind, drift, _scale));
  }

  void _fire() {
    if (_cooldown > 0 || _dead) return;
    _shots.add(_ImpactShot((_shipX + _shipW).toDouble(), _shipY + _shipH / 2));
    _cooldown = 0.2;
  }

  @override
  bool onInput(SceneInput input) {
    touched();
    if (input == SceneInput.back) {
      _reset();
      return true;
    }
    if (_dead) {
      if (input == SceneInput.action) _reset();
      return true;
    }
    final step = math.max(1, _h ~/ 16).toDouble();
    if (input == SceneInput.up) {
      _shipY = math.max(_shipMinY, _shipY - step);
      return true;
    }
    if (input == SceneInput.down) {
      _shipY = math.min(_shipMaxY, _shipY + step);
      return true;
    }
    if (input == SceneInput.action) {
      _fire();
      return true;
    }
    return false;
  }

  void _burst(double x, double y) {
    const vectors = [(1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0), (1.0, 1.0), (-1.0, -1.0)];
    for (var i = 0; i < vectors.length; i++) {
      final vector = vectors[i];
      _particles.add(_ImpactParticle(x, y, vector.$1 * 14, vector.$2 * 14, 0.3 + i * 0.025));
    }
  }

  void _damage() {
    if (_invincible > 0 || _dead) return;
    _lives--;
    _invincible = 1.5;
    _burst((_shipX + _shipW / 2).toDouble(), _shipY + _shipH / 2);
    if (_lives <= 0) {
      _dead = true;
      return;
    }
    _shipY = _centerY;
    _targets.removeWhere((target) => target.x < _shipX + 20 * _scale && target.x + target.w > 0);
  }

  bool _overlapsShip(_ImpactTarget target) =>
      target.x < _shipX + _shipW &&
      target.x + target.w > _shipX &&
      target.y < _shipY + _shipH &&
      target.y + target.h > _shipY;

  int _terrainTop(int x) {
    final world = x + _terrainOffset;
    final amplitude = (_h >= 24 ? 2 : 1) * _scale;
    final wave = math.sin(world * 0.16) * amplitude + math.sin(world * 0.053 + 1.7) * amplitude;
    return (_h - _terrainBase + wave).round().clamp(_hudH + _shipH + 1, _h - 1);
  }

  bool _hitsTerrain() {
    for (var x = _shipX; x < _shipX + _shipW; x++) {
      if (_shipY + _shipH - 1 >= _terrainTop(x)) return true;
    }
    return false;
  }

  void _autoPlay(double dt) {
    final ahead = _targets.where((target) => target.x + target.w >= _shipX).toList()
      ..sort((a, b) => a.x.compareTo(b.x));
    var targetY = _centerY;
    if (ahead.isNotEmpty) {
      final target = ahead.first;
      targetY = target.y + (target.h - _shipH) / 2;
      _fire();
    }
    var safeMax = _shipMaxY;
    for (var x = _shipX; x < _shipX + _shipW; x++) {
      safeMax = math.min(safeMax, (_terrainTop(x) - _shipH - 1).toDouble());
    }
    targetY = targetY.clamp(_shipMinY, math.max(_shipMinY, safeMax));
    _shipY = (_shipY + (targetY - _shipY).clamp(-dt * 16, dt * 16)).clamp(_shipMinY, _shipMaxY);
  }

  void _update(double dt) {
    _cooldown = math.max(0.0, _cooldown - dt);
    _invincible = math.max(0.0, _invincible - dt);
    _terrainOffset += dt * (7 + _level);
    if (autoPilot) _autoPlay(dt);

    for (final target in _targets) {
      final speed = target.kind == 0 ? 9 + _level * 1.2 : 6 + _level;
      target.x -= speed * dt;
      target.phase += dt;
      target.y = target.baseY + math.sin(target.phase * 2.4) * target.drift;
    }
    _targets.removeWhere((target) => target.x + target.w < 0);

    for (final shot in _shots) {
      shot.x += math.max(30, _w * 0.7) * dt;
    }
    for (var i = _shots.length - 1; i >= 0; i--) {
      final shot = _shots[i];
      var remove = shot.x > _w + 2;
      for (var j = _targets.length - 1; j >= 0 && !remove; j--) {
        final target = _targets[j];
        if (shot.x < target.x - 1 || shot.x > target.x + target.w + 1 ||
            shot.y < target.y - 1 || shot.y > target.y + target.h + 1) {
          continue;
        }
        _score += target.kind == 0 ? 10 : 25;
        _level = 1 + _score ~/ 100;
        _burst(target.x + target.w / 2, target.y + target.h / 2);
        _targets.removeAt(j);
        remove = true;
      }
      if (remove) {
        _shots.removeAt(i);
      }
    }

    if (!_dead) {
      for (final target in _targets) {
        if (_overlapsShip(target)) {
          _damage();
          break;
        }
      }
    }
    if (!_dead && _hitsTerrain()) _damage();

    for (var i = _particles.length - 1; i >= 0; i--) {
      final particle = _particles[i];
      particle.x += particle.vx * dt;
      particle.y += particle.vy * dt;
      particle.life -= dt;
      if (particle.life <= 0) _particles.removeAt(i);
    }

    _spawnIn -= dt;
    if (_spawnIn <= 0 && _targets.length < 4 && !_dead) {
      final kind = _random.nextInt(4) == 0 ? 1 : 0;
      _spawnTarget((_w + 4 * _scale).toDouble(), null, kind, kind == 0 ? 1 : 2);
      _spawnIn = math.max(0.45, 1.2 - _level * 0.08);
    }
  }

  void _drawHud(PanelCanvas c) {
    if (_w < 40) {
      PixelFont.tiny.draw(c, '$_lives', 0, 0, _ink);
    } else {
      for (var i = 0; i < _lives; i++) {
        _drawImpactBitmap(c, _impactLife, i * 6, 1, 1, _ink);
      }
      PixelFont.tiny.draw(c, _level.toString().padLeft(2, '0'), _w ~/ 2 - 4, 0, dim(_ink, 0.8));
    }
    final score = _w >= 48 ? _score.toString().padLeft(5, '0') : (_score % 1000).toString().padLeft(3, '0');
    final x = math.max(_w < 40 ? 5 : 22, _w - PixelFont.tiny.textWidth(score));
    PixelFont.tiny.draw(c, score, x, 0, _ink);
  }

  void _drawTerrain(PanelCanvas c) {
    for (var x = 0; x < _w; x++) {
      final top = _terrainTop(x);
      for (var y = top; y < _h; y++) {
        if (y == top) {
          c.set(x, y, _ink);
        } else if (y == _h - 1) {
          c.set(x, y, dim(_ink, 0.65));
        } else if ((x + y) % 3 == 0) {
          c.set(x, y, dim(_ink, 0.35));
        }
      }
    }
  }

  void _drawGameOver(PanelCanvas c) {
    c.clear();
    final font = PixelFont.fitting(_h ~/ 2);
    font.drawCentered(c, 'GAME OVER', _ink, y: 0);
    font.drawCentered(c, '$_score', dim(_ink, 0.75), y: font.h + 1);
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    tick(t);
    if (_dead) {
      _drawGameOver(c);
      if (autoRestart(true, t)) _reset();
      return;
    }
    _update(dt);
    c.clear();
    _drawHud(c);
    _drawTerrain(c);
    for (final target in _targets) {
      final bitmap = target.kind == 0
          ? ((target.phase * 4).floor().isEven ? _impactRockA : _impactRockB)
          : _impactEnemy;
      _drawImpactBitmap(c, bitmap, target.x.round(), target.y.round(), _scale, _ink);
    }
    for (final shot in _shots) {
      c.fillRect(shot.x.round(), shot.y.round(), 2 * _scale, _scale, _ink);
    }
    for (final particle in _particles) {
      c.set(particle.x.round(), particle.y.round(), particle.life > 0.15 ? _ink : dim(_ink, 0.55));
    }
    if (_invincible <= 0 || (_invincible * 10).floor().isEven) {
      _drawImpactBitmap(c, _impactShip, _shipX, _shipY.round(), _scale, _ink);
      if ((t * 8).floor().isEven) c.fillRect(_shipX - _scale, _shipY.round() + 2 * _scale, _scale, _scale, dim(_ink, 0.65));
    }
  }
}

/// Tetris. On wide panels the well lies on its side (pieces fall to the right).
/// left/right (or up/down when sideways) move, action rotates, down drops.
class TetrisScene extends GameScene {
  final math.Random _random;
  TetrisScene({math.Random? random}) : _random = random ?? rng;
  @override
  String get name => 'Tetris';
  @override
  double get fps => 8;
  static const _shapes = [
    [[1, 1, 1, 1]],
    [[1, 1], [1, 1]],
    [[0, 1, 0], [1, 1, 1]],
    [[1, 0, 0], [1, 1, 1]],
    [[0, 0, 1], [1, 1, 1]],
    [[0, 1, 1], [1, 1, 0]],
    [[1, 1, 0], [0, 1, 1]],
  ];
  late int _cols, _rows; // logical well: _cols wide, pieces fall along _rows
  late bool _side;
  late List<int> _well; // 0 = empty, else colour
  List<List<int>> _p = const [];
  int _px = 0, _py = 0, _pc = 0, _score = 0;
  double _acc = 0;
  bool _dead = false;
  // auto-player plan for the current piece
  List<List<int>>? _planShape;
  int _planX = 0;

  @override
  void init(int width, int height) {
    _side = width > height;
    _cols = _side ? height : width;
    _rows = _side ? width : height;
    _reset();
    if (!autoplay) touched();
  }

  void _reset() {
    _well = List.filled(_cols * _rows, 0, growable: true);
    _score = 0;
    _acc = 0;
    _dead = false;
    _spawn();
  }

  void _spawn() {
    final i = _random.nextInt(_shapes.length);
    _p = [for (final r in _shapes[i]) [...r]];
    _pc = hsv(i * 51.0);
    _px = (_cols - _p[0].length) ~/ 2;
    _py = 0;
    _planShape = null;
    if (_hits(_p, _px, _py)) _dead = true;
  }

  static List<List<int>> _rot(List<List<int>> p) =>
      [for (var c = 0; c < p[0].length; c++) [for (var r = p.length - 1; r >= 0; r--) p[r][c]]];

  bool _hits(List<List<int>> p, int x, int y, [List<int>? well]) {
    well ??= _well;
    for (var r = 0; r < p.length; r++) {
      for (var c = 0; c < p[r].length; c++) {
        if (p[r][c] == 0) continue;
        final wx = x + c, wy = y + r;
        if (wx < 0 || wx >= _cols || wy >= _rows || (wy >= 0 && well[wy * _cols + wx] != 0)) return true;
      }
    }
    return false;
  }

  void _lock() {
    for (var r = 0; r < _p.length; r++) {
      for (var c = 0; c < _p[r].length; c++) {
        if (_p[r][c] != 0 && _py + r >= 0) _well[(_py + r) * _cols + _px + c] = _pc;
      }
    }
    var cleared = 0;
    for (var y = _rows - 1; y >= 0; y--) {
      if (!_well.sublist(y * _cols, (y + 1) * _cols).contains(0)) {
        _well.removeRange(y * _cols, (y + 1) * _cols);
        _well.insertAll(0, List.filled(_cols, 0));
        cleared++;
        y++;
      }
    }
    _score += [0, 10, 30, 60, 100][cleared];
    _spawn();
  }

  /// Classic heuristic: few holes, low stack, flat surface, cleared lines.
  double _evaluate(List<int> well) {
    final heights = List.filled(_cols, 0);
    var holes = 0, lines = 0;
    for (var x = 0; x < _cols; x++) {
      var seen = false;
      for (var y = 0; y < _rows; y++) {
        final filled = well[y * _cols + x] != 0;
        if (filled && !seen) {
          seen = true;
          heights[x] = _rows - y;
        } else if (!filled && seen) {
          holes++;
        }
      }
    }
    for (var y = 0; y < _rows; y++) {
      if (!well.sublist(y * _cols, (y + 1) * _cols).contains(0)) lines++;
    }
    var bump = 0;
    for (var x = 1; x < _cols; x++) {
      bump += (heights[x] - heights[x - 1]).abs();
    }
    return lines * 3.0 - holes * 2.2 - heights.fold(0, (a, b) => a + b) * 0.35 - bump * 0.25;
  }

  void _plan() {
    var best = -1e9;
    var shape = _p;
    for (var rot = 0; rot < 4; rot++) {
      for (var x = -2; x < _cols; x++) {
        if (_hits(shape, x, _py) && _hits(shape, x, 0)) continue;
        var y = _py;
        if (_hits(shape, x, y)) continue;
        while (!_hits(shape, x, y + 1)) {
          y++;
        }
        final w = List.of(_well);
        for (var r = 0; r < shape.length; r++) {
          for (var c = 0; c < shape[r].length; c++) {
            if (shape[r][c] != 0 && y + r >= 0) w[(y + r) * _cols + x + c] = 1;
          }
        }
        final v = _evaluate(w) + _random.nextDouble() * 0.01;
        if (v > best) {
          best = v;
          _planShape = shape;
          _planX = x;
        }
      }
      shape = _rot(shape);
    }
  }

  bool _sameShape(List<List<int>> a, List<List<int>> b) {
    if (a.length != b.length || a[0].length != b[0].length) return false;
    for (var r = 0; r < a.length; r++) {
      for (var c = 0; c < a[r].length; c++) {
        if (a[r][c] != b[r][c]) return false;
      }
    }
    return true;
  }

  void _autoStep() {
    _planShape ??= (() {
      _plan();
      return _planShape;
    })();
    final plan = _planShape;
    if (plan == null) return;
    if (!_sameShape(_p, plan)) {
      final r = _rot(_p);
      if (!_hits(r, _px, _py)) _p = r;
      return;
    }
    if (_px < _planX && !_hits(_p, _px + 1, _py)) {
      _px++;
    } else if (_px > _planX && !_hits(_p, _px - 1, _py)) {
      _px--;
    }
  }

  @override
  bool onInput(SceneInput input) {
    touched();
    if (input == SceneInput.back) {
      _reset();
      return true;
    }
    if (_dead) {
      if (input == SceneInput.action) _reset();
      return true;
    }
    final (left, right, drop) = _side
        ? (SceneInput.up, SceneInput.down, SceneInput.right)
        : (SceneInput.left, SceneInput.right, SceneInput.down);
    if (input == left && !_hits(_p, _px - 1, _py)) _px--;
    if (input == right && !_hits(_p, _px + 1, _py)) _px++;
    if (input == drop) {
      while (!_hits(_p, _px, _py + 1)) {
        _py++;
      }
      _lock();
    }
    if (input == SceneInput.action) {
      final rot = _rot(_p);
      if (!_hits(rot, _px, _py)) _p = rot;
    }
    return true;
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    tick(t);
    if (_dead) {
      _gameOver(c, _score);
      if (autoRestart(true, t)) _reset();
      return;
    }
    if (autoPilot) _autoStep();
    _acc += dt;
    final fallTime = math.max(2.0, 8.0 - _score / 50);
    if (_acc >= fallTime / _rows) {
      _acc = 0;
      if (_hits(_p, _px, _py + 1)) {
        _lock();
      } else {
        _py++;
      }
    }
    c.clear();
    void plot(int wx, int wy, int col) => _side ? c.set(wy, wx, col) : c.set(wx, wy, col);
    for (var i = 0; i < _well.length; i++) {
      if (_well[i] != 0) plot(i % _cols, i ~/ _cols, _well[i]);
    }
    for (var r = 0; r < _p.length; r++) {
      for (var cc = 0; cc < _p[r].length; cc++) {
        if (_p[r][cc] != 0) plot(_px + cc, _py + r, _pc);
      }
    }
  }
}

class SlotsScene extends GameScene {
  final math.Random _random;
  SlotsScene({math.Random? random}) : _random = random ?? rng;

  static const _colors = [0xFF4040, 0xFFE080, 0xFFD000, 0x40D0FF, 0xD080FF, 0xFF8000];
  static const _payouts = [5, 5, 8, 10, 15, 50];
  static const _symbols = [
    ['00100', '01010', '00100', '00000', '11011', '11011', '01010'],
    ['00100', '01110', '11111', '11111', '11111', '01110', '00100'],
    ['00100', '01110', '01110', '11111', '11111', '11111', '01010'],
    ['00100', '00100', '01110', '11111', '01110', '00100', '00100'],
    ['00100', '01110', '11111', '01110', '01010', '11011', '10001'],
    ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  ];
  static const _microSymbols = [
    ['101', '010', '000', '111', '101'],
    ['010', '101', '101', '101', '010'],
    ['010', '111', '111', '111', '010'],
    ['010', '111', '010', '111', '010'],
    ['010', '111', '010', '101', '101'],
    ['111', '001', '010', '010', '010'],
  ];
  static const _microFont = {
    'C': ['111', '100', '100', '100', '111'],
    '+': ['000', '010', '111', '010', '000'],
    '0': ['111', '101', '101', '101', '111'],
    '1': ['010', '110', '010', '010', '111'],
    '2': ['111', '001', '111', '100', '111'],
    '3': ['111', '001', '111', '001', '111'],
    '4': ['101', '101', '111', '001', '001'],
    '5': ['111', '100', '111', '001', '111'],
    '6': ['111', '100', '111', '101', '111'],
    '7': ['111', '001', '010', '010', '010'],
    '8': ['111', '101', '111', '101', '111'],
    '9': ['111', '101', '111', '001', '111'],
  };

  late int _w, _h;
  final _positions = List.filled(3, 0.0);
  final _starts = List.filled(3, 0.0);
  final _stopPositions = List.filled(3, 0.0);
  final _startTimes = List.filled(3, 0.0);
  final _stopTimes = List.filled(3, 0.0);
  final _reels = List.filled(3, 0);
  int _credits = 20, _lastWin = 0;
  double _spinTime = 0, _resultTime = 0;
  bool _spinning = false, _earlyStop = false, _dead = false;

  int get credits => _credits;
  int get lastWin => _lastWin;
  bool get spinning => _spinning;
  List<int> get reels => List.unmodifiable(_reels);

  @override
  String get name => 'Slots';
  @override
  double get fps => 15;
  @override
  bool get supportsAutoPlay => false;
  @override
  bool get autoPilot => false;

  @override
  void init(int width, int height) {
    _w = width;
    _h = height;
    _reset();
    if (!autoplay) touched();
  }

  void _reset() {
    _credits = 20;
    _lastWin = 0;
    _spinTime = 0;
    _resultTime = 0;
    _spinning = false;
    _earlyStop = false;
    _dead = false;
    for (var i = 0; i < 3; i++) {
      _positions[i] = i.toDouble();
      _reels[i] = i;
    }
  }

  void _startSpin() {
    if (_spinning || _dead) return;
    if (_credits <= 0) {
      _dead = true;
      return;
    }
    _credits--;
    _lastWin = 0;
    _spinTime = 0;
    _resultTime = 0;
    _spinning = true;
    _earlyStop = false;
    for (var i = 0; i < 3; i++) {
      _starts[i] = _positions[i];
      _startTimes[i] = 0;
      final stop = _positions[i].round() + 12 + i * 4 + _random.nextInt(_symbols.length);
      _stopPositions[i] = stop.toDouble();
      _reels[i] = stop % _symbols.length;
      _stopTimes[i] = 1.1 + i * 0.45 + _random.nextDouble() * 0.25;
    }
  }

  void _stopReels() {
    if (!_spinning || _earlyStop) return;
    _earlyStop = true;
    for (var i = 0; i < 3; i++) {
      if (_spinTime >= _stopTimes[i]) continue;
      _starts[i] = _positions[i];
      _startTimes[i] = _spinTime;
      var stop = _positions[i].floor() + 2 + i;
      stop += (_reels[i] - stop) % _symbols.length;
      _stopPositions[i] = stop.toDouble();
      _stopTimes[i] = _spinTime + 0.18 * (i + 1);
    }
  }

  static int _payout(List<int> reels) {
    final first = reels[0];
    if (reels[1] == first && reels[2] == first) return _payouts[first];
    if (reels[1] == first || reels[2] == first || reels[1] == reels[2]) return 2;
    return 0;
  }

  void _finishSpin() {
    _spinning = false;
    _resultTime = 0;
    _lastWin = _payout(_reels);
    _credits = math.min(999, _credits + _lastWin);
    if (_credits <= 0) _dead = true;
  }

  @override
  bool onInput(SceneInput input) {
    touched();
    if (input == SceneInput.back) {
      _reset();
      return true;
    }
    if (input != SceneInput.action) return false;
    if (_dead) {
      _reset();
    } else if (_spinning) {
      _stopReels();
    } else {
      _startSpin();
    }
    return true;
  }

  static void _drawSymbol(PanelCanvas c, List<String> rows, int x, int y, int scale, int color,
      int left, int top, int right, int bottom) {
    for (var row = 0; row < rows.length; row++) {
      for (var col = 0; col < rows[row].length; col++) {
        if (rows[row][col] != '1') continue;
        for (var sy = 0; sy < scale; sy++) {
          for (var sx = 0; sx < scale; sx++) {
            final px = x + col * scale + sx, py = y + row * scale + sy;
            if (px >= left && px < right && py >= top && py < bottom) c.set(px, py, color);
          }
        }
      }
    }
  }

  static int _microTextWidth(String text) => text.isEmpty ? 0 : text.length * 4 - 1;

  static void _drawMicroText(PanelCanvas c, String text, int x, int y, int color) {
    var cx = x;
    for (final ch in text.split('')) {
      final rows = _microFont[ch]!;
      _drawSymbol(c, rows, cx, y, 1, color, 0, 0, c.width, c.height);
      cx += 4;
    }
  }

  void _drawReel(PanelCanvas c, int i, int x, int y, int w, int h, bool micro, int scale) {
    final rows = micro ? _microSymbols : _symbols;
    final sw = (micro ? 3 : 5) * scale, sh = (micro ? 5 : 7) * scale;
    final left = x + 1, top = micro ? y : y + 1;
    final right = x + w - 1, bottom = micro ? y + h : y + h - 1;
    final centerY = top + (bottom - top) ~/ 2;
    final position = _positions[i];
    final base = position.floor(), fraction = position - base;
    final step = sh + 2 * scale;
    final flash = _lastWin > 0 && !_spinning && (_resultTime * 6).floor().isEven;
    final border = flash ? 0x80FF80 : 0x806020;
    if (!micro) c.fillRect(left, centerY, right - left, 1, flash ? 0x80FF80 : 0x806020);
    for (var n = -2; n <= 2; n++) {
      final symbol = (base + n) % rows.length;
      final sy = centerY + ((n - fraction) * step).round() - sh ~/ 2;
      _drawSymbol(c, rows[symbol], left + (right - left - sw) ~/ 2, sy, scale, _colors[symbol], left, top, right, bottom);
    }
    if (micro) {
      c.fillRect(x, y, 1, h, border);
      c.fillRect(x + w - 1, y, 1, h, border);
    } else {
      c.rect(x, y, w, h, border);
    }
  }

  @override
  void draw(PanelCanvas c, double t, double dt) {
    tick(t);
    if (_dead) {
      _gameOver(c, _credits);
      if (autoRestart(true, t)) _reset();
      return;
    }
    if (_spinning) {
      _spinTime += dt;
      for (var i = 0; i < 3; i++) {
        final progress = ((_spinTime - _startTimes[i]) / (_stopTimes[i] - _startTimes[i])).clamp(0.0, 1.0);
        _positions[i] = _starts[i] + (_stopPositions[i] - _starts[i]) * progress;
      }
      if (_stopTimes.every((stop) => _spinTime >= stop)) _finishSpin();
    } else {
      _resultTime += dt;
      if (autoPilot && _resultTime >= (_lastWin > 0 ? 1.8 : 1.2)) _startSpin();
    }

    c.clear();
    final micro = _w < 32 || (_w < 60 && _h <= 20);
    final wide = _w >= 60 && _h <= 20;
    final scale = !micro && _w >= 64 && _h >= 24 ? 2 : 1;
    final sw = (micro ? 3 : 5) * scale, sh = (micro ? 5 : 7) * scale;
    final gap = micro ? 0 : (_w >= 48 ? 2 : 1);
    final reelW = micro ? 5 : sw + 4, reelH = micro ? sh : sh + 4;
    final total = reelW * 3 + gap * 2;
    final startX = (_w - total) ~/ 2;
    final y = micro ? 5 : wide ? (_h - reelH) ~/ 2 : math.max(7, (_h - reelH) ~/ 2);
    final flash = _lastWin > 0 && !_spinning && (_resultTime * 6).floor().isEven;
    for (var i = 0; i < 3; i++) {
      _drawReel(c, i, startX + i * (reelW + gap), y, reelW, reelH, micro, scale);
    }

    if (micro) {
      final creditText = 'C$_credits', winText = '+$_lastWin';
      _drawMicroText(c, creditText, (_w - _microTextWidth(creditText)) ~/ 2, 0, 0xFFFFFF);
      _drawMicroText(c, winText, (_w - _microTextWidth(winText)) ~/ 2, _h - 5, flash ? 0xFFFFFF : 0xFFD080);
    } else if (wide) {
      PixelFont.tiny.draw(c, 'C', 1, 2, 0xFFD080);
      PixelFont.tiny.draw(c, '$_credits', 1, 9, 0xFFFFFF);
      final rightX = startX + total + 2;
      PixelFont.tiny.draw(c, 'W', rightX, 2, 0xFFD080);
      PixelFont.tiny.draw(c, '$_lastWin', _w - PixelFont.tiny.textWidth('$_lastWin') - 1, 9, flash ? 0xFFFFFF : 0xFFD080);
    } else {
      PixelFont.small.drawCentered(c, 'SLOTS', 0xFFD080, y: 0);
      PixelFont.tiny.drawCentered(c, 'C$_credits W$_lastWin', flash ? 0xFFFFFF : 0xFFD080, y: _h - 7);
    }
  }
}
