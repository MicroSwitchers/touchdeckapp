import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../constants.dart';
import '../layout.dart';
import '../models/app_button.dart';
import '../services/app_state.dart';
import '../theme.dart';
import '../widgets/big_button.dart';
import '../widgets/color_swatches.dart';
import '../widgets/guard_button.dart';
import '../widgets/output_bar.dart';
import '../widgets/scan_overlays.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final AppState _state = context.read<AppState>();
  Size _canvas = Size.zero;

  // Drag / pinch in layout mode
  Offset? _dragStartFocal;
  Offset? _dragStartCenter;
  double _dragStartScale = 1;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _state.startScan();
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
        _state.onAppHidden();
      case AppLifecycleState.resumed:
        // Also sent after brief interruptions such as a permission prompt,
        // where scanning was never stopped.
        if (_state.scanIdx < 0) _state.onAppResumed();
      default:
        break;
    }
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    final state = _state;
    if (state.showSettings || state.isPositioningMode) return false;
    final key = event.logicalKey.keyLabel;
    if (key.isEmpty) return false;

    if (key == state.settingsKey) {
      _openSettings();
      return true;
    }
    if (state.activationMode == ActivationMode.scan &&
        key == state.scanConfirmKey) {
      state.activateScanTarget();
      return true;
    }
    final index = state.switchKeys.indexOf(key);
    if (index >= 0 && index < state.buttons.length) {
      state.activateButton(state.buttons[index].id);
      return true;
    }
    return false;
  }

  Future<void> _openSettings() async {
    if (_state.showSettings) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    _state.openSettings();
    final moveButtons = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const SettingsScreen()));
    if (!mounted) return;
    if (moveButtons ?? false) {
      _state.closeSettings();
      _openMoveMode();
    } else {
      _state.closeSettings();
    }
  }

  void _openMoveMode() {
    ScaffoldMessenger.of(context).clearSnackBars();
    // Start from what is on screen, which differs from what is saved when the
    // layout was made for the other orientation.
    final shown = _placements(_canvas);
    _state.startPositioning();
    final base = baseButtonSize(_canvas);
    _state.update(() {
      for (final (i, b) in _state.buttons.indexed) {
        b.position = _toPercent(shown[i].center);
        b.scale = (shown[i].diameter / base).clamp(kMinScale, kMaxScale);
      }
      _state.layoutLandscape = isLandscape(_canvas);
    });
  }

  Offset _toPercent(Offset p) =>
      Offset(p.dx / _canvas.width * 100, p.dy / _canvas.height * 100);

  List<ButtonPlacement> _placements(Size canvas) => placeButtons(
    _state.buttons,
    canvas,
    labelsUnder: _state.labelPos == LabelPosition.under,
    avoidOverlap:
        !_state.isPositioningMode &&
        _state.layoutLandscape != isLandscape(canvas),
  );

  // ────────────────────────────────────────────────────────────────
  // BUILD
  // ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final light = isLightColor(state.backgroundColor);
    final scanning =
        state.activationMode == ActivationMode.scan && !state.isPositioningMode;
    state.applyThemeColor();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        // iOS: brightness of the bar itself. Android: brightness of its icons.
        statusBarBrightness: light ? Brightness.light : Brightness.dark,
        statusBarIconBrightness: light ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: light
            ? Brightness.dark
            : Brightness.light,
      ),
      child: PopScope(
        // Android's back gesture leaves layout mode before it leaves the app.
        canPop: !state.isPositioningMode,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) state.finishPositioning();
        },
        child: Scaffold(
          backgroundColor: state.backgroundColor,
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              if (state.isPositioningMode)
                Positioned.fill(
                  child: CustomPaint(painter: _GridPainter(isLight: light)),
                ),
              // The key keeps the buttons alive when the grid appears below them;
              // without it they would vanish and replay their entrance.
              Positioned.fill(
                key: const ValueKey('canvas'),
                child: SafeArea(child: _buildCanvas(state)),
              ),
              if (state.wholeScreenIsTarget && !state.isPositioningMode)
                Positioned.fill(child: _wholeScreenTarget(state)),
              if (!state.isPositioningMode) _buildBottomArea(state, scanning),
              if (scanning) ...[
                if (state.inSubScan)
                  Positioned.fill(
                    child: SafeArea(child: SubScanPanel(state: state)),
                  ),
                Positioned.fill(
                  child: Semantics(
                    button: true,
                    label: 'Switch',
                    onTap: state.activateScanTarget,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (_) => state.activateScanTarget(),
                    ),
                  ),
                ),
              ],
              if (state.isPositioningMode)
                Positioned.fill(
                  child: SafeArea(child: _buildLayoutControls(state)),
                )
              else
                Positioned(
                  top: 0,
                  right: 0,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 14, 0),
                      child: Row(
                        children: [
                          GuardButton(
                            icon: Icons.open_with,
                            label: 'Move buttons',
                            action: 'move buttons',
                            onOpen: _openMoveMode,
                          ),
                          const SizedBox(width: 10),
                          GuardButton(
                            icon: Icons.settings_outlined,
                            label: 'Settings',
                            action: 'open Settings',
                            onOpen: _openSettings,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Captions, the "press to begin" hint and the extra scan targets.
  Widget _buildBottomArea(AppState state, bool scanning) {
    final extras = scanning && (state.scanAltButton || state.scanStopButton);
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (scanning && state.scanPaused)
                  const OutputBar(text: 'Press your switch to begin scanning')
                else if (!(scanning && state.inSubScan))
                  OutputBar(
                    text: state.outputBarText,
                    isPlaying: state.isSpeaking && state.outputBarText == null,
                  ),
                if (extras) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (state.scanAltButton)
                        Flexible(
                          child: ScanExtraButton(
                            icon: Icons.record_voice_over_outlined,
                            label: state.altPhrase,
                            highlighted: state.scanAltHighlighted,
                            scanColor: state.currentScanColor,
                            activateCount: state.scanAltActivateCount,
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      const SizedBox(width: 12),
                      if (state.scanStopButton)
                        ScanExtraButton(
                          icon: Icons.stop_circle_outlined,
                          label: 'Stop',
                          highlighted: state.scanStopHighlighted,
                          scanColor: state.currentScanColor,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ────────────────────────────────────────────────────────────────
  // CANVAS
  // ────────────────────────────────────────────────────────────────
  Widget _buildCanvas(AppState state) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final canvas = _canvas = constraints.biggest;
        final placements = _placements(canvas);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (i, btn) in state.buttons.indexed)
              ..._buildButton(state, btn, i, placements[i]),
          ],
        );
      },
    );
  }

  List<Widget> _buildButton(
    AppState state,
    AppButton btn,
    int index,
    ButtonPlacement at,
  ) {
    final scanning = state.activationMode == ActivationMode.scan;
    final highlighted = scanning && !state.inSubScan && index == state.scanIdx;
    final confirmed = scanning && state.scanConfirmedBtnId == btn.id;
    final left = at.center.dx - at.diameter / 2;
    final top = at.center.dy - at.diameter / 2;

    Widget button = BigButton(
      data: btn,
      size: at.diameter,
      isPressed: state.activeButtonId == btn.id,
      isSpeaking:
          !state.inSubScan &&
          state.isSpeaking &&
          state.playingButtonId == btn.id,
      isScanHighlighted: highlighted,
      isScanConfirmed: confirmed,
      scanColorDef: highlighted || confirmed ? state.currentScanColor : null,
      showLabel: state.labelPos == LabelPosition.on,
      isPositioningMode: state.isPositioningMode,
      onPress: () => _press(state, btn),
      onRelease: (inside) => _release(state, btn, inside: inside),
      onSemanticTap: state.isPositioningMode
          ? null
          : () => state.activateButton(btn.id),
    );
    // Always wrapped, for the same reason as the key on the canvas.
    button = _draggable(state, btn, at, button);

    final labelWidth = (at.diameter * 1.25).clamp(120.0, 420.0);
    return [
      Positioned(key: ValueKey(btn.id), left: left, top: top, child: button),
      if (state.labelPos == LabelPosition.under && btn.label.trim().isNotEmpty)
        Positioned(
          left: (at.center.dx - labelWidth / 2).clamp(
            0,
            (_canvas.width - labelWidth).clamp(0, double.infinity),
          ),
          top: top + at.diameter + buttonDepth(at.diameter) + 8,
          width: labelWidth,
          child: IgnorePointer(
            child: Center(child: _underLabel(btn.label.trim(), state)),
          ),
        ),
      if (state.isPositioningMode)
        Positioned(
          left: at.center.dx + at.diameter * 0.5 - 44,
          top: at.center.dy + at.diameter * 0.5 - 44,
          child: IconButton.filled(
            onPressed: () => _showButtonSheet(state, btn),
            tooltip: 'Colour and delete',
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              fixedSize: const Size.square(44),
              side: BorderSide(color: btn.color.primary, width: 3),
            ),
            icon: const Icon(Icons.palette_outlined, size: 22),
          ),
        ),
    ];
  }

  Widget _underLabel(String label, AppState state) {
    final ink = isLightColor(state.backgroundColor)
        ? Colors.black
        : Colors.white;
    return Container(
      height: kUnderLabelHeight - 12,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ink.withValues(alpha: 0.25)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: ink.withValues(alpha: 0.92),
          ),
        ),
      ),
    );
  }

  Widget _draggable(
    AppState state,
    AppButton btn,
    ButtonPlacement at,
    Widget child,
  ) {
    final active = state.isPositioningMode;
    void resize(double scale) =>
        btn.scale = scale.clamp(kMinScale, kMaxScale).toDouble();

    return Listener(
      onPointerSignal: (event) {
        if (!active || event is! PointerScrollEvent) return;
        state.updateButton(
          btn.id,
          (b) => resize(b.scale + (event.scrollDelta.dy > 0 ? -0.05 : 0.05)),
        );
      },
      // One finger moves, two fingers resize.
      child: GestureDetector(
        onScaleStart: !active
            ? null
            : (d) {
                _dragStartFocal = d.focalPoint;
                _dragStartCenter = at.center;
                _dragStartScale = btn.scale;
              },
        onScaleUpdate: !active
            ? null
            : (d) {
                if (_dragStartFocal == null) return;
                final r = at.diameter / 2;
                final c = _dragStartCenter! + (d.focalPoint - _dragStartFocal!);
                if (d.pointerCount > 1) resize(_dragStartScale * d.scale);
                btn.position = _toPercent(
                  Offset(
                    c.dx.clamp(
                      r,
                      (_canvas.width - r).clamp(r, double.infinity),
                    ),
                    c.dy.clamp(
                      r,
                      (_canvas.height - r).clamp(r, double.infinity),
                    ),
                  ),
                );
                state.layoutLandscape = isLandscape(_canvas);
                state.notify();
              },
        onScaleEnd: !active
            ? null
            : (_) {
                _dragStartFocal = null;
                state.saveState();
              },
        child: child,
      ),
    );
  }

  // ────────────────────────────────────────────────────────────────
  // TOUCH
  // ────────────────────────────────────────────────────────────────
  void _press(AppState state, AppButton btn) {
    if (state.isPositioningMode ||
        state.activationMode == ActivationMode.scan) {
      return;
    }
    state.activeButtonId = btn.id;
    if (state.activationMode == ActivationMode.press) {
      state.activateButton(btn.id, autoClearVisual: false);
    }
    state.notify();
  }

  void _release(AppState state, AppButton btn, {required bool inside}) {
    if (state.activeButtonId != btn.id) return;
    state.activeButtonId = null;
    if (inside && state.activationMode == ActivationMode.release) {
      state.activateButton(btn.id, autoClearVisual: false);
    }
    state.notify();
  }

  int? _screenPointer;

  Widget _wholeScreenTarget(AppState state) {
    final btn = state.buttons.first;
    void lift(int pointer, {required bool inside}) {
      if (pointer != _screenPointer) return;
      _screenPointer = null;
      _release(state, btn, inside: inside);
    }

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_screenPointer != null) return;
        _screenPointer = e.pointer;
        _press(state, btn);
      },
      onPointerUp: (e) => lift(e.pointer, inside: true),
      onPointerCancel: (e) => lift(e.pointer, inside: false),
    );
  }

  // ────────────────────────────────────────────────────────────────
  // LAYOUT MODE
  // ────────────────────────────────────────────────────────────────
  Widget _buildLayoutControls(AppState state) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: kAccentStrong,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Text(
                'Drag to move  •  Pinch or scroll to resize',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.all(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Material(
              color: kSheet,
              elevation: 8,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: kHairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: Row(
                children: [
                  _tool(
                    Icons.add_circle_outline,
                    'Add',
                    state.buttons.length < AppState.maxButtons
                        ? state.addButton
                        : null,
                  ),
                  _tool(
                    Icons.grid_view,
                    'Arrange',
                    () => state.arrangeGrid(_canvas),
                  ),
                  _tool(Icons.undo, 'Undo', state.undoPositioning),
                  _tool(
                    Icons.check,
                    'Done',
                    state.finishPositioning,
                    primary: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tool(
    IconData icon,
    String label,
    VoidCallback? onTap, {
    bool primary = false,
  }) {
    final color = onTap == null
        ? Colors.white.withValues(alpha: 0.3)
        : Colors.white;
    return Expanded(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: Material(
          color: primary ? const Color(0xFF047857) : Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
              child: Column(
                children: [
                  Icon(icon, size: 24, color: color),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showButtonSheet(AppState state, AppButton btn) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                btn.label.isEmpty ? 'Button colour' : '${btn.label} colour',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              ColorSwatches(
                selected: btn.color.name,
                onSelected: (c) {
                  state.updateButton(btn.id, (b) => b.color = c);
                  Navigator.pop(ctx);
                },
              ),
              if (state.buttons.length > 1) ...[
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await confirmDialog(
                      ctx,
                      title: 'Delete this button?',
                      message:
                          'Its phrases and recordings are deleted too. '
                          'This cannot be undone.',
                      action: 'Delete',
                    );
                    if (!ok || !ctx.mounted) return;
                    Navigator.pop(ctx);
                    state.deleteButton(btn.id);
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete button'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kDanger,
                    side: BorderSide(color: kDanger.withValues(alpha: 0.4)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Dot grid shown in layout mode.
class _GridPainter extends CustomPainter {
  const _GridPainter({required this.isLight});
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = (isLight ? Colors.black : Colors.white).withValues(alpha: 0.2);
    const spacing = 40.0;
    for (var x = spacing; x < size.width; x += spacing) {
      for (var y = spacing; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.isLight != isLight;
}
