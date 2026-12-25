import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ipixel_fx/ipixel_fx.dart';

import '../programs_store.dart';
import '../session.dart';
import 'common.dart';
import 'pixels.dart';

/// Launcher for the live effects engine: clocks, effects, signs, widgets and games.
/// Effects can also be recorded as GIF programs stored on the panel.
class FunPage extends StatefulWidget {
  final Session session;
  final bool active;
  const FunPage({super.key, required this.session, this.active = true});
  @override
  State<FunPage> createState() => _FunPageState();
}

class _FunPageState extends State<FunPage> with RunAction {
  String _group = sceneGroups.first;
  SceneEntry? _current;
  Scene? _scene;
  ui.Image? _preview;
  Color _color = Colors.amber;
  String _text = 'HELLO';
  String _countdownLabel = 'NEW YEAR';
  String _style = 'rainbow';
  bool _auto = false;
  late DateTime _countdownTarget;
  double _progress = 0.42;
  Duration? _loopDuration;
  final _textCtrl = TextEditingController(text: 'HELLO');
  final _countdownLabelCtrl = TextEditingController(text: 'NEW YEAR');
  Timer? _fpsTimer;
  double _speed = 1, _brightness = 1;
  bool _previewBusy = false;

  Session get s => widget.session;
  LivePlayer get player => s.player;
  bool get _canStore => _current != null && _current!.group == 'Effects' && _loopDuration != null;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    s.frameListeners.add(_onFrame);
    _fpsTimer = Timer.periodic(const Duration(seconds: 2), (_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    s.frameListeners.remove(_onFrame);
    _fpsTimer?.cancel();
    _textCtrl.dispose();
    _countdownLabelCtrl.dispose();
    _preview?.dispose();
    super.dispose();
  }

  void _onFrame(PanelCanvas c) {
    if (_previewBusy || !mounted) return;
    _previewBusy = true;
    ui.decodeImageFromPixels(rgbToRgba(c.rgbBytes, c.width, c.height), c.width, c.height, ui.PixelFormat.rgba8888, (im) {
      _previewBusy = false;
      if (!mounted) {
        im.dispose();
        return;
      }
      setState(() {
        _preview?.dispose();
        _preview = im;
      });
    });
  }

  Future<void> _play(SceneEntry e) async {
    if (busy) return;
    await s.mic.stop();
    final scene = e.create();
    if (scene is ProgressScene) _progress = scene.value;
    if (scene is CountdownScene) _countdownTarget = scene.target;
    _applyParams(scene);
    await player.play(scene);
    if (!mounted) return;
    setState(() {
      _current = e;
      _scene = scene;
      _loopDuration = scene.loopDuration;
    });
  }

  void _applyParams(Scene scene) {
    if (scene is TextFxScene) scene.setParam('style', _style);
    if (scene.supportsColor) scene.setParam('color', colorToInt(_color));
    if (scene.supportsText) scene.setParam('text', scene is CountdownScene ? _countdownLabel : _text);
    if (scene.supportsAutoPlay) scene.setParam('auto', _auto);
    if (scene is CountdownScene) scene.setParam('target', _countdownTarget);
    if (scene is ProgressScene) scene.setParam('value', _progress);
  }

  Future<void> _pickCountdownDate() async {
    final scene = _scene;
    if (scene is! CountdownScene) return;
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 10);
    final lastDate = DateTime(now.year + 100);
    final initialDate = _countdownTarget.isBefore(firstDate) || _countdownTarget.isAfter(lastDate) ? now : _countdownTarget;
    final date = await showDatePicker(context: context, initialDate: initialDate, firstDate: firstDate, lastDate: lastDate);
    if (date == null || !mounted) return;
    setState(() => _countdownTarget = date);
    player.setParam('target', date);
  }

  void _sendInput(SceneInput input) {
    player.input(input);
    if (_auto && (_scene?.supportsAutoPlay ?? false)) setState(() => _auto = false);
  }

  String get _inputHelp {
    final scene = _scene;
    if (scene is TimerScene) return 'Space = start/pause · up/down = ±1 min · Esc = reset';
    if (scene is StopwatchScene) return 'Space = start/stop · Esc = reset';
    if (scene is PongScene) return 'Up/down or W/S = paddle · Esc = reset · idle 3 s = auto-play';
    if (scene is SnakeScene) return 'Arrows / WASD = steer · Esc = reset · idle 3 s = auto-play';
    if (scene is BreakoutScene) return 'Left/right = paddle · Space = launch · Esc = reset · idle 3 s = auto-play';
    if (scene is FlappyScene) return 'Space / up = flap · Esc = reset · idle 3 s = auto-play';
    if (scene is SpaceImpactScene) return 'Up/down or W/S = move · Space = shoot · Esc = reset · idle 3 s = auto-play';
    if (scene is TetrisScene) return 'Arrows / WASD = move/drop · Space = rotate · Esc = reset · idle 3 s = auto-play';
    if (scene is SlotsScene) return 'Space = spin / stop · Esc = reset';
    return 'Space = action · Esc = reset';
  }

  Future<void> _store() async {
    final entry = _current!;
    final scene = entry.create();
    _applyParams(scene);
    final slot = s.store.nextSlot();
    final speed = _speed;
    final brightness = _brightness;
    await run('Store ${entry.name} in slot $slot', () async {
      await s.stopLive();
      if (mounted) setState(() => status = 'Recording ${entry.name}…');
      final gif = await recordSceneGif(
        scene,
        s.panel.width,
        s.panel.height,
        speed: speed,
        brightness: brightness,
        onProgress: (v) => onProgress(v * 0.5),
      );
      if (mounted) setState(() => status = 'Uploading ${(gif.length / 1024).round()} KB…');
      final r = await s.device.uploadGif(
        gif,
        slot: slot,
        save: true,
        onProgress: (v) => onProgress(0.5 + v * 0.5),
      );
      await s.store.add(Program(slot: slot, name: '${entry.name} · seamless loop', kind: 'gif'));
      return r;
    });
    if (mounted) setState(() => s.fps = 0);
  }

  Future<void> _stop() async {
    await player.stop();
    if (!mounted) return;
    setState(() {
      _current = null;
      _scene = null;
      _loopDuration = null;
      _preview = null;
    });
  }

  /// Global handler: arrows reach the game even when a chip, slider or the list has focus.
  bool _onKey(KeyEvent e) {
    if (!(_current?.interactive ?? false) || !widget.active) return false;
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return false;
    final i = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.keyW => SceneInput.up,
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.keyS => SceneInput.down,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.keyA => SceneInput.left,
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.keyD => SceneInput.right,
      LogicalKeyboardKey.space || LogicalKeyboardKey.enter => SceneInput.action,
      LogicalKeyboardKey.escape || LogicalKeyboardKey.backspace => SceneInput.back,
      _ => null,
    };
    if (i == null) return false;
    _sendInput(i);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = s.panel;
    final entries = sceneCatalog.where((e) => e.group == _group).toList();
    final scene = _scene;
    final usesText = scene?.supportsText ?? false;
    return PageBody(children: [
        PixelPreview(image: _preview, aspect: p.width / p.height),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: Text(_current == null ? 'Pick something below' : '${_current!.name} · ${s.fps.toStringAsFixed(1)} fps',
                  style: Theme.of(context).textTheme.titleSmall)),
          if (_current != null)
            FilledButton.tonalIcon(onPressed: busy ? null : _stop, icon: const Icon(Icons.stop), label: const Text('Stop')),
        ]),
        if (_current?.interactive ?? false) ...[
          const SizedBox(height: 8),
          Center(child: _DPad(onInput: _sendInput)),
          Center(
            child: Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (scene?.supportsAutoPlay ?? false)
                FilterChip(
                  label: const Text('Auto-play'),
                  selected: _auto,
                  onSelected: (v) {
                    setState(() => _auto = v);
                    player.setParam('auto', v);
                  },
                ),
              Text(_inputHelp, style: const TextStyle(fontSize: 11)),
            ]),
          ),
        ],
        const SizedBox(height: 8),
        if (_current != null) ...[
          Row(children: [
            const Icon(Icons.speed, size: 18),
            Expanded(
              child: Slider(
                value: _speed, min: 0.25, max: 3, divisions: 11, label: '${_speed.toStringAsFixed(2)}×',
                onChanged: (v) => setState(() => player.speed = _speed = v),
              ),
            ),
            const Icon(Icons.brightness_6, size: 18),
            Expanded(
              child: Slider(
                value: _brightness, min: 0.05, max: 1, divisions: 19, label: '${(_brightness * 100).round()}%',
                onChanged: (v) => setState(() => player.brightness = _brightness = v),
              ),
            ),
          ]),
          if (scene?.supportsColor ?? false)
            ColorRow(
                value: _color,
                onChanged: (c) {
                  setState(() => _color = c);
                  player.setParam('color', colorToInt(c));
                }),
          if (usesText) ...[
            const SizedBox(height: 8),
            TextField(
              key: const Key('scene-text'),
              controller: scene is CountdownScene ? _countdownLabelCtrl : _textCtrl,
              decoration: InputDecoration(
                  labelText: scene is CountdownScene ? 'Label' : 'Text', border: const OutlineInputBorder(), isDense: true),
              onChanged: (v) {
                if (scene is CountdownScene) {
                  _countdownLabel = v;
                } else {
                  _text = v;
                }
                player.setParam('text', v);
              },
            ),
          ],
          if (scene is CountdownScene) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('countdown-target'),
              onPressed: _pickCountdownDate,
              icon: const Icon(Icons.event),
              label: Text(
                'Target date: ${_countdownTarget.year}-'
                '${_countdownTarget.month.toString().padLeft(2, '0')}-'
                '${_countdownTarget.day.toString().padLeft(2, '0')}',
              ),
            ),
          ],
          if (scene is ProgressScene) ...[
            const SizedBox(height: 8),
            Row(children: [
              const Text('Value'),
              Expanded(
                child: Slider(
                  key: const Key('progress-value'),
                  value: _progress,
                  min: 0,
                  max: 1,
                  divisions: 20,
                  label: '${(_progress * 100).round()}%',
                  onChanged: (v) {
                    setState(() => _progress = v);
                    player.setParam('value', v);
                  },
                ),
              ),
              Text('${(_progress * 100).round()}%'),
            ]),
          ],
          if (scene is TextFxScene) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final st in TextFxScene.styles)
                ChoiceChip(
                    label: Text(st),
                    selected: _style == st,
                    onSelected: (_) {
                      setState(() => _style = st);
                      player.setParam('style', st);
                      if (scene.supportsColor) player.setParam('color', colorToInt(_color));
                    }),
            ]),
          ],
        ],
        if (_canStore) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            FilledButton.tonalIcon(
              onPressed: busy ? null : _store,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Store effect on panel'),
            ),
            Text('Slot ${s.store.nextSlot()} · perfect seamless loop · settings baked in',
                style: Theme.of(context).textTheme.bodySmall),
          ]),
          statusBar(context),
        ] else if (_current?.group == 'Effects') ...[
          const SizedBox(height: 12),
          Text('Live only · this effect has no exact loop',
              style: Theme.of(context).textTheme.bodySmall),
        ],
        const Divider(height: 24),
        Wrap(spacing: 6, children: [
          for (final g in sceneGroups)
            ChoiceChip(label: Text(g), selected: _group == g, onSelected: busy ? null : (_) => setState(() => _group = g)),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in entries)
            ActionChip(
              avatar: Icon(e.interactive ? Icons.sports_esports : Icons.play_arrow, size: 16),
              label: Text(e.name),
              backgroundColor: _current == e ? Theme.of(context).colorScheme.primaryContainer : null,
              onPressed: busy ? null : () => _play(e),
            ),
        ]),
      ]);
  }
}

class _DPad extends StatelessWidget {
  final void Function(SceneInput) onInput;
  const _DPad({required this.onInput});
  @override
  Widget build(BuildContext context) {
    Widget b(IconData i, SceneInput inp) => IconButton.filledTonal(
        iconSize: 28, onPressed: () => onInput(inp), icon: Icon(i), padding: const EdgeInsets.all(12));
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Column(mainAxisSize: MainAxisSize.min, children: [
        b(Icons.keyboard_arrow_up, SceneInput.up),
        Row(mainAxisSize: MainAxisSize.min, children: [
          b(Icons.keyboard_arrow_left, SceneInput.left),
          const SizedBox(width: 52),
          b(Icons.keyboard_arrow_right, SceneInput.right),
        ]),
        b(Icons.keyboard_arrow_down, SceneInput.down),
      ]),
      const SizedBox(width: 32),
      Column(mainAxisSize: MainAxisSize.min, children: [
        IconButton.filled(iconSize: 32, padding: const EdgeInsets.all(16), onPressed: () => onInput(SceneInput.action), icon: const Icon(Icons.circle_outlined)),
        const Text('action', style: TextStyle(fontSize: 11)),
        const SizedBox(height: 8),
        IconButton.outlined(onPressed: () => onInput(SceneInput.back), icon: const Icon(Icons.refresh)),
      ]),
    ]);
  }
}
