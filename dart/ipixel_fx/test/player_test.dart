import 'dart:async';
import 'dart:typed_data';

import 'package:ipixel_fx/ipixel_fx.dart';
import 'package:ipixel_protocol/ipixel_protocol.dart';
import 'package:test/test.dart';

class _FakeLink implements BleLink {
  final _ctrl = StreamController<Uint8List>.broadcast();
  final _buf = <int>[];
  final liveStarted = Completer<void>();
  Completer<void>? liveGate;
  var liveFrames = 0;

  @override
  Stream<Uint8List> get notifications => _ctrl.stream;

  @override
  int get maxWriteLength => 509;

  @override
  Future<void> write(Uint8List data, {bool withResponse = true}) async {
    _buf.addAll(data);
    while (_buf.length >= 2) {
      final length = _buf[0] | _buf[1] << 8;
      if (_buf.length < length) return;
      final packet = _buf.sublist(0, length);
      _buf.removeRange(0, length);
      final cmd = packet[2] | packet[3] << 8;
      final gate = cmd == Cmd.liveFrame ? liveGate : null;
      if (cmd == Cmd.liveFrame) {
        liveFrames++;
        if (!liveStarted.isCompleted) liveStarted.complete();
      }
      if (gate == null) {
        scheduleMicrotask(() => _ack(cmd));
      } else {
        unawaited(_ackAfterGate(cmd, gate));
      }
    }
  }

  Future<void> _ackAfterGate(int cmd, Completer<void> gate) async {
    await gate.future;
    _ack(cmd);
  }

  void _ack(int cmd) {
    if (!_ctrl.isClosed) {
      _ctrl.add(Uint8List.fromList([5, 0, cmd & 0xff, cmd >> 8, 1]));
    }
  }

  @override
  Future<void> disconnect() async => _ctrl.close();
}

class _ChangingScene extends Scene {
  var _frame = 0;

  @override
  String get name => 'Changing';

  @override
  double get fps => 1000;

  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.clear(_frame++ % 2 == 0 ? 0xFFFFFF : 0x000001);
  }
}

class _StaticScene extends Scene {
  @override
  String get name => 'Static';

  @override
  double get fps => 100;

  @override
  void draw(PanelCanvas c, double t, double dt) {
    c.clear(0xFFD830);
  }
}

(_FakeLink, IPixelDevice, LivePlayer) _player(void Function(double)? onFps) {
  final link = _FakeLink();
  final device = IPixelDevice(link)
    ..panel = const PanelInfo(0x83, 3, 1, 1, 4096, false);
  return (link, device, LivePlayer(device, onFps: onFps));
}

void main() {
  test('FPS callbacks continue after the first sampling interval', () async {
    final samples = <double>[];
    final (_, device, player) = _player(samples.add);
    await player.play(_ChangingScene());
    await Future.delayed(const Duration(seconds: 5));
    await player.stop();
    await device.close();
    expect(samples.length, greaterThanOrEqualTo(2));
  }, timeout: const Timeout(Duration(seconds: 10)));

  test('identical frames are refreshed on the panel', () async {
    final (link, device, player) = _player(null);
    await player.play(_StaticScene());
    await Future.delayed(const Duration(milliseconds: 55));
    await player.stop();
    await device.close();
    expect(link.liveFrames, greaterThan(1));
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('stop waits for an in-flight frame before leaving DIY mode', () async {
    final (link, device, player) = _player(null);
    link.liveGate = Completer<void>();
    await player.play(_ChangingScene());
    await link.liveStarted.future.timeout(const Duration(seconds: 2));
    var stopped = false;
    final stopping = player.stop().whenComplete(() => stopped = true);
    try {
      await Future.delayed(const Duration(milliseconds: 50));
      expect(stopped, isFalse);
    } finally {
      if (!link.liveGate!.isCompleted) link.liveGate!.complete();
    }
    await stopping.timeout(const Duration(seconds: 2));
    expect(stopped, isTrue);
    await device.close();
  }, timeout: const Timeout(Duration(seconds: 5)));
}
