import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../theme.dart';

/// Round corner button protected by the Menu Access Guard: depending on the
/// setting it opens after a hold, after several taps, or straight away.
class GuardButton extends StatefulWidget {
  const GuardButton({
    super.key,
    required this.icon,
    required this.label,
    required this.action,
    required this.onOpen,
  });
  final IconData icon;
  final String label;

  /// Completes "Hold for 3s to …".
  final String action;
  final VoidCallback onOpen;

  @override
  State<GuardButton> createState() => _GuardButtonState();
}

class _GuardButtonState extends State<GuardButton>
    with SingleTickerProviderStateMixin {
  bool _disposed = false;
  late final AnimationController _hold = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (_disposed || status != AnimationStatus.completed) return;
      _hold.value = 0;
      widget.onOpen();
    });
  int _taps = 0;
  Timer? _tapReset;

  @override
  void dispose() {
    _disposed = true;
    _tapReset?.cancel();
    _hold.dispose();
    super.dispose();
  }

  void _down(AppState state) {
    if (state.guardMode != GuardMode.hold) return;
    _hint('Hold for ${_seconds(state.guardHoldSeconds)} to ${widget.action}');
    _hold
      ..duration = Duration(
        milliseconds: (state.guardHoldSeconds * 1000).round(),
      )
      ..forward(from: 0);
  }

  void _up() {
    if (_disposed) return;
    _hold.value = 0;
  }

  void _tap(AppState state) {
    switch (state.guardMode) {
      case GuardMode.hold:
        break;
      case GuardMode.off:
        widget.onOpen();
      case GuardMode.taps:
        _tapReset?.cancel();
        if (_taps + 1 >= state.guardTapCount) {
          setState(() => _taps = 0);
          widget.onOpen();
          return;
        }
        setState(() => _taps++);
        _hint('Tap ${state.guardTapCount} times quickly to ${widget.action}');
        _tapReset = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) setState(() => _taps = 0);
        });
    }
  }

  static String _seconds(double s) =>
      s == s.roundToDouble() ? '${s.round()}s' : '${s.toStringAsFixed(1)}s';

  void _hint(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(text, textAlign: TextAlign.center),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final ink = isLightColor(state.backgroundColor)
        ? Colors.black
        : Colors.white;
    return Semantics(
      button: true,
      label: widget.label,
      // The guard is against stray touches; assistive tech is deliberate.
      onTap: widget.onOpen,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => _down(state),
        onPointerUp: (_) => _up(),
        onPointerCancel: (_) => _up(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _tap(state),
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ink.withValues(alpha: 0.10),
              border: Border.all(color: ink.withValues(alpha: 0.22)),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedBuilder(
                  animation: _hold,
                  builder: (context, _) => SizedBox.square(
                    dimension: 50,
                    child: CircularProgressIndicator(
                      value: _hold.value,
                      strokeWidth: 4,
                      color: const Color(0xFF818CF8),
                    ),
                  ),
                ),
                Icon(widget.icon, size: 26, color: ink.withValues(alpha: 0.72)),
                if (_taps > 0)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: CircleAvatar(
                      radius: 10,
                      backgroundColor: kAccentStrong,
                      child: Text(
                        '${state.guardTapCount - _taps}',
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
