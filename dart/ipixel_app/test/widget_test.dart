import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipixel_app/main.dart';
import 'package:ipixel_app/pages/common.dart';
import 'package:ipixel_app/pages/draw_page.dart';
import 'package:ipixel_app/pages/fun_page.dart';
import 'package:ipixel_app/pages/programs_page.dart';
import 'package:ipixel_app/viewfinder/locate.dart';
import 'package:ipixel_app/pages/text_page.dart';
import 'package:ipixel_app/programs_store.dart';
import 'package:ipixel_app/session.dart';
import 'package:ipixel_app/transport.dart';
import 'package:ipixel_fx/ipixel_fx.dart';
import 'package:ipixel_protocol/ipixel_protocol.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fake panel: acks every frame like the real 64x16 display.
class FakeLink implements BleLink {
  final int panelCode;
  final bool failHandshake;
  final statuses = <int, int>{};
  final _ctrl = StreamController<Uint8List>.broadcast();
  final writes = <Uint8List>[];
  final packets = <Uint8List>[];
  bool disconnected = false;
  int _need = 0;
  int _uploadTotal = 0, _uploadReceived = 0;
  final _buf = <int>[];

  FakeLink({this.panelCode = 0x83, this.failHandshake = false});

  @override
  Stream<Uint8List> get notifications => _ctrl.stream;
  @override
  int get maxWriteLength => 509;
  @override
  Future<void> write(Uint8List data, {bool withResponse = true}) async {
    writes.add(data);
    _buf.addAll(data);
    if (_need == 0 && _buf.length >= 2) _need = _buf[0] | _buf[1] << 8;
    if (_need > 0 && _buf.length >= _need) {
      final packet = _buf.sublist(0, _need);
      packets.add(Uint8List.fromList(packet));
      final cmd = packet[2] | packet[3] << 8;
      var status = 1;
      if (cmd == 0x0003 || cmd == 0x0100) {
        final total = packet[5] | packet[6] << 8 | packet[7] << 16 | packet[8] << 24;
        if (packet[4] == 0) {
          _uploadTotal = total;
          _uploadReceived = 0;
        }
        _uploadReceived += packet.length - 15;
        status = _uploadReceived >= _uploadTotal ? 3 : 1;
      }
      status = statuses[cmd] ?? status;
      _buf.clear();
      _need = 0;
      scheduleMicrotask(() {
        if (_ctrl.isClosed) return;
        if (cmd == 0x8001 && failHandshake) {
          _ctrl.add(Uint8List.fromList([4, 0, 1, 0x80]));
        } else {
          _ctrl.add(cmd == 0x8001
              ? Uint8List.fromList([0x0b, 0, 1, 0x80, panelCode, 0, 0, 0, 0, 1, 0])
              : Uint8List.fromList([5, 0, cmd & 0xff, cmd >> 8, status]));
        }
      });
    }
  }
  @override
  Future<void> disconnect() async {
    disconnected = true;
    await _ctrl.close();
  }
}

class FakeFinder implements DisplayFinder {
  final FakeLink link;
  late final display = FoundDisplay('test-id', 'Test panel', -40, null, Object());

  FakeFinder(this.link);

  @override
  Stream<bool?> get adapterOn => Stream.value(true);

  @override
  Stream<List<FoundDisplay>> scan() => Stream.value([display]);

  @override
  Future<void> stopScan() async {}

  @override
  Future<BleLink> connect(FoundDisplay d) async => link;

  @override
  Future<void> turnOn() async {}

  @override
  Future<void> dispose() async {}
}

Future<Session> connectedSession(FakeLink link) async {
  final device = IPixelDevice(link);
  await device.handshake();
  return Session(device, 'test');
}

Future<Session> pumpFunPage(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final link = FakeLink();
  late Session session;
  await tester.runAsync(() async => session = await connectedSession(link));
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: FunPage(session: session))));
  await tester.pump();
  return session;
}

Future<void> selectFunScene(WidgetTester tester, Session session, String group, String name, String sceneName) async {
  await tester.tap(find.text(group));
  await tester.pump();
  await tester.scrollUntilVisible(find.text(name), 200);
  await tester.pump();
  await tester.ensureVisible(find.text(name));
  await tester.pump();
  await tester.tap(find.text(name));
  await tester.pump();
  for (var i = 0; i < 40 && (session.player.scene?.name != sceneName || find.textContaining('$name ·').evaluate().isEmpty); i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 25)));
    await tester.pump(const Duration(milliseconds: 25));
  }
  expect(session.player.scene?.name, sceneName);
  expect(find.textContaining('$name ·'), findsOneWidget);
  await tester.pump();
}

Future<void> disposeFunPage(WidgetTester tester, Session session) async {
  final stop = session.player.stop();
  await tester.pump(const Duration(seconds: 10));
  await tester.runAsync(() => stop);
  await tester.runAsync(() => session.dispose());
  await tester.pumpWidget(const SizedBox());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('failed handshake disconnects the new link', (tester) async {
    final link = FakeLink(failHandshake: true);
    final finder = FakeFinder(link);
    await tester.pumpWidget(MaterialApp(home: ConnectPage(finder: finder)));
    await tester.pump();
    await tester.tap(find.byType(ListTile));
    await tester.pump();
    for (var i = 0; i < 20 && !link.disconnected; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(link.disconnected, isTrue);
    expect(find.textContaining('Connection failed'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reset screen is available on every connected screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1000);
    final link = FakeLink();
    late Session session;
    await tester.runAsync(() async => session = await connectedSession(link));
    await tester.pumpWidget(MaterialApp(home: DeviceHome(session: session)));
    await tester.pump();

    bool sentReset() => link.writes.any((w) => w.length == 4 && w[2] == 0x01 && w[3] == 0x01);
    final screens = <String>[
      'Fun',
      'Text',
      'Image / GIF',
      'Draw',
      'Music',
      if (Platform.isLinux) 'Viewfinder',
      'Programs',
      'Tools',
    ];
    expect(find.byTooltip('Reset screen'), findsOneWidget);
    for (final screen in screens) {
      await tester.scrollUntilVisible(find.text(screen), 100);
      await tester.tap(find.widgetWithText(Card, screen));
      await tester.pump();
      expect(find.byTooltip('Reset screen'), findsOneWidget, reason: screen);
      expect(find.byIcon(Icons.arrow_back), findsOneWidget, reason: 'Did not open $screen');
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pump();
    }

    await tester.tap(find.byTooltip('Reset screen'));
    await tester.pump();
    for (var i = 0; i < 20 && find.byType(SnackBar).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(sentReset(), isTrue);
    final exitIndex = link.writes.lastIndexWhere((w) => w.length >= 4 && w[2] == 0x01 && w[3] == 0x01);
    final clearIndex = link.writes.lastIndexWhere((w) => w.length >= 5 && w[2] == 0x04 && w[3] == 0x01);
    expect(clearIndex, greaterThan(exitIndex));
    expect(link.writes[clearIndex][4], DiyMode.enterClear.value);
    expect(session.device.inDiy, isTrue);
    expect(find.text('Reset command sent'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => session.dispose());
  });

  testWidgets('text page sends text and reports done', (tester) async {
    final link = FakeLink();
    late Session session;
    await tester.runAsync(() async {
      final dev = IPixelDevice(link);
      await dev.handshake();
      session = Session(dev, 'test');
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TextPage(session: session))));
    await tester.enterText(find.byType(TextField), 'Hi there');
    await tester.tap(find.text('Send'));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    final status = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).whereType<String>()
        .firstWhere((s) => s.startsWith('Text:') || s.startsWith('Text…') || s.startsWith('Text failed'), orElse: () => '<none>');
    debugPrint('STATUS: $status');
    expect(status, contains('done'));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => session.dispose());
  });

  testWidgets('fun page records and stores an effect as a GIF program', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final link = FakeLink();
    late Session session;
    await tester.runAsync(() async {
      final dev = IPixelDevice(link);
      await dev.handshake();
      session = Session(dev, 'test');
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FunPage(session: session))));
    await tester.tap(find.text('Effects'));
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Plasma'), 200);
    await tester.tap(find.text('Plasma'));
    await tester.pump();
    for (var i = 0; i < 20 && !session.player.running; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.scrollUntilVisible(find.text('Store effect on panel'), 200);
    await tester.pump();
    expect(find.text('Store effect on panel'), findsOneWidget);
    await tester.tap(find.text('Store effect on panel'));
    await tester.pump();
    for (var i = 0; i < 200 && session.store.programs.isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    final status = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).whereType<String>()
        .firstWhere((s) => s.startsWith('Store Plasma'), orElse: () => '<none>');
    debugPrint('STATUS: $status');
    expect(session.store.programs, hasLength(1));
    expect(session.store.programs.single.kind, 'gif');
    expect(session.store.programs.single.name, 'Plasma · seamless loop');
    expect(status, contains('done'));
    expect(link.writes.any((w) => w.length >= 4 && w[2] == 0x03 && w[3] == 0), isTrue);
    await tester.scrollUntilVisible(find.text('Fire'), 200);
    await tester.tap(find.text('Fire'));
    await tester.pump();
    for (var i = 0; i < 20 && !session.player.running; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Live only · this effect has no exact loop'), findsOneWidget);
    await tester.runAsync(() => session.dispose());
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('Pikachu keeps refreshing the panel after switching effects', (tester) async {
    final session = await pumpFunPage(tester);
    final link = session.device.link as FakeLink;
    int liveFrames() => link.packets.where((p) => p.length >= 4 && p[2] == 0 && p[3] == 0).length;
    try {
      await selectFunScene(tester, session, 'Effects', 'Plasma', 'Plasma');
      await selectFunScene(tester, session, 'Effects', 'Pikachu', 'Pikachu');
      final before = liveFrames();
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(liveFrames() - before, greaterThan(1));
    } finally {
      await disposeFunPage(tester, session);
    }
  });

  testWidgets('countdown date and label can be edited', (tester) async {
    final session = await pumpFunPage(tester);
    try {
      await selectFunScene(tester, session, 'Clocks', 'Countdown to date', 'Countdown to date');
      expect(find.byKey(const Key('countdown-target')), findsOneWidget);
      expect((session.player.scene as CountdownScene).label, 'NEW YEAR');
      expect(tester.widget<TextField>(find.byKey(const Key('scene-text'))).controller?.text, 'NEW YEAR');
      await tester.enterText(find.byKey(const Key('scene-text')), 'BIRTHDAY');
      await tester.tap(find.byKey(const Key('countdown-target')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.tap(find.text('15'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      final scene = session.player.scene as CountdownScene;
      expect(scene.target.day, 15);
      expect(scene.label, 'BIRTHDAY');
    } finally {
      await disposeFunPage(tester, session);
    }
  });

  testWidgets('icon parade hides text and color controls it does not use', (tester) async {
    final session = await pumpFunPage(tester);
    try {
      await selectFunScene(tester, session, 'Text', 'Icon parade', 'Icon parade');
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(ColorRow), findsNothing);
    } finally {
      await disposeFunPage(tester, session);
    }
  });

  testWidgets('plasma hides its unused color control', (tester) async {
    final session = await pumpFunPage(tester);
    try {
      await selectFunScene(tester, session, 'Effects', 'Plasma', 'Plasma');
      expect(find.byType(ColorRow), findsNothing);
    } finally {
      await disposeFunPage(tester, session);
    }
  });

  testWidgets('text effect color control follows the selected style', (tester) async {
    final session = await pumpFunPage(tester);
    try {
      await selectFunScene(tester, session, 'Text', 'Text effects', 'Text effects');
      expect(find.byType(ColorRow), findsNothing);
      await tester.tap(find.text('scroll'));
      await tester.pump();
      expect(find.byType(ColorRow), findsOneWidget);
      await tester.tap(find.text('fire'));
      await tester.pump();
      expect(find.byType(ColorRow), findsNothing);
    } finally {
      await disposeFunPage(tester, session);
    }
  });

  testWidgets('progress bar value slider updates the scene', (tester) async {
    final session = await pumpFunPage(tester);
    try {
      await selectFunScene(tester, session, 'Widgets', 'Progress bar', 'Progress bar');
      final slider = tester.widget<Slider>(find.byKey(const Key('progress-value')));
      slider.onChanged!(0.75);
      await tester.pump();
      expect((session.player.scene as ProgressScene).value, 0.75);
    } finally {
      await disposeFunPage(tester, session);
    }
  });

  testWidgets('game controls match autoplay and color support and real input disables autoplay', (tester) async {
    final session = await pumpFunPage(tester);
    try {
      await selectFunScene(tester, session, 'Games', 'Snake', 'Snake');
      expect(find.byType(ColorRow), findsNothing);
      final chip = find.widgetWithText(FilterChip, 'Auto-play');
      expect(chip, findsOneWidget);
      await tester.tap(chip);
      await tester.pump();
      expect((session.player.scene as GameScene).autoplay, isTrue);
      await tester.tap(find.byIcon(Icons.circle_outlined));
      await tester.pump();
      expect((session.player.scene as GameScene).autoplay, isFalse);
      expect(tester.widget<FilterChip>(chip).selected, isFalse);
    } finally {
      await disposeFunPage(tester, session);
    }
  });

  testWidgets('Space Impact offers sidescroller movement and shooting controls', (tester) async {
    final session = await pumpFunPage(tester);
    try {
      await selectFunScene(tester, session, 'Games', 'Space Impact', 'Space Impact');
      expect(find.byType(ColorRow), findsNothing);
      expect(find.widgetWithText(FilterChip, 'Auto-play'), findsOneWidget);
      expect(find.text('Up/down or W/S = move · Space = shoot · Esc = reset · idle 3 s = auto-play'), findsOneWidget);
      final scene = session.player.scene as SpaceImpactScene;
      final initialY = scene.shipY;
      await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
      await tester.pump();
      expect(scene.shipY, lessThan(initialY));
      await tester.tap(find.byIcon(Icons.circle_outlined));
      await tester.pump();
      expect(scene.shotCount, 1);
    } finally {
      await disposeFunPage(tester, session);
    }
  });

  testWidgets('pomodoro timer does not offer game autoplay', (tester) async {
    final session = await pumpFunPage(tester);
    try {
      await selectFunScene(tester, session, 'Clocks', 'Pomodoro timer', 'Timer');
      expect(find.widgetWithText(FilterChip, 'Auto-play'), findsNothing);
    } finally {
      await disposeFunPage(tester, session);
    }
  });

  testWidgets('slots offers only manual action and starts when pressed', (tester) async {
    final session = await pumpFunPage(tester);
    try {
      await selectFunScene(tester, session, 'Games', 'Slots', 'Slots');
      expect(find.widgetWithText(FilterChip, 'Auto-play'), findsNothing);
      expect(find.text('Space = spin / stop · Esc = reset'), findsOneWidget);
      final scene = session.player.scene as SlotsScene;
      expect(scene.spinning, isFalse);
      await tester.tap(find.byIcon(Icons.circle_outlined));
      await tester.pump();
      expect(scene.spinning, isTrue);
    } finally {
      await disposeFunPage(tester, session);
    }
  });

  testWidgets('rejected deletion keeps the local program metadata', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final link = FakeLink()..statuses[Cmd.deleteSlots] = 0;
    late Session session;
    await tester.runAsync(() async {
      session = await connectedSession(link);
      await session.store.add(Program(slot: 1, name: 'Keep me', kind: 'text'));
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ProgramsPage(session: session))));
    await tester.tap(find.byTooltip('Delete from panel'));
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(session.store.programs.map((p) => p.name), ['Keep me']);
    expect(find.textContaining('rejected by display'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => session.dispose());
  });

  testWidgets('draw flush keeps the color selected when the pixel was painted', (tester) async {
    final link = FakeLink();
    late Session session;
    await tester.runAsync(() async => session = await connectedSession(link));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DrawPage(session: session, active: true))));
    await tester.tap(find.text('Draw live on panel'));
    await tester.pump();
    for (var i = 0; i < 30 && find.text('Stop live').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 10));
    }
    final grid = find.byType(CustomPaint).first;
    await tester.tapAt(tester.getTopLeft(grid) + const Offset(2, 2));
    await tester.pump();
    final swatches = find.descendant(of: find.byType(ColorRow), matching: find.byType(InkWell));
    await tester.tap(swatches.at(7));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 10));
    }
    final draws = link.writes.where((w) => w.length >= 10 && w[2] == 0x05 && w[3] == 0x01).toList();
    expect(draws, isNotEmpty);
    expect(draws.first.sublist(5, 8), [255, 0, 0]);
    await tester.tap(find.text('Stop live'));
    await tester.pump();
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => session.dispose());
  });

  testWidgets('draw page fits a wide panel on a narrow screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(328, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final link = FakeLink(panelCode: 0x86);
    late Session session;
    await tester.runAsync(() async => session = await connectedSession(link));
    try {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: DrawPage(session: session, active: true))));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CustomPaint).first).width, lessThanOrEqualTo(296.001));
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => session.dispose());
    }
  });

  test('viewfinder frame is located and its interior cropped', () {
    const w = 400, h = 300;
    final rgb = Uint8List(w * h * 3);
    // gray desktop, magenta frame (4 px) around a 128x32 hole at (100,80) filled red/blue halves
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 3;
        final inFrame = x >= 96 && x < 232 && y >= 76 && y < 116;
        final inHole = x >= 100 && x < 228 && y >= 80 && y < 112;
        final c = inHole ? (x < 164 ? [255, 0, 0] : [0, 0, 255]) : inFrame ? [255, 0, 255] : [90, 90, 90];
        rgb.setAll(i, c);
      }
    }
    // blended pinkish edge row inside the frame (fractional positioning) must be trimmed
    for (var x = 100; x < 228; x++) {
      rgb.setAll((80 * w + x) * 3, [200, 60, 190]);
    }
    final hole = locateViewfinder(rgb, w, h)!;
    expect((hole.x, hole.y, hole.w, hole.h), (100, 81, 128, 31)); // pinkish row shaved
    final out = cropExact(rgb, w, hole, 64, 16, zoom: 2);
    expect(out.sublist(0, 3), [255, 0, 0]); // left = red
    expect(out.sublist(63 * 3, 64 * 3), [0, 0, 255]); // right = blue
    expect(locateViewfinder(Uint8List(w * h * 3), w, h), isNull);
  });
}
