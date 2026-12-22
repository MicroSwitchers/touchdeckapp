import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Caption for the phrase being spoken, or an animated waveform while a
/// recording without a caption is playing. Takes no space when idle.
class OutputBar extends StatelessWidget {
  const OutputBar({super.key, this.text, this.isPlaying = false});

  final String? text;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    final caption = text ?? '';
    final size = MediaQuery.sizeOf(context);
    final Widget content;
    if (caption.isNotEmpty) {
      content = _bubble(
        size,
        key: ValueKey(caption),
        child: Text(
          caption,
          textAlign: TextAlign.center,
          maxLines: size.height < 500 ? 2 : 4,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: size.shortestSide < 400 ? 20 : 26,
            fontWeight: FontWeight.w600,
            height: 1.25,
            color: Colors.white,
          ),
        ),
      );
    } else if (isPlaying) {
      content = _bubble(
        size,
        key: const ValueKey('__wave__'),
        child: const _Waveform(),
      );
    } else {
      content = const SizedBox.shrink();
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: content,
    );
  }

  Widget _bubble(Size size, {required Key key, required Widget child}) {
    return Container(
      key: key,
      constraints: BoxConstraints(maxWidth: math.min(size.width * 0.9, 900)),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: BoxDecoration(
        // Solid enough to read on every background, including white.
        color: const Color(0xF01A1A24),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _Waveform extends StatefulWidget {
  const _Waveform();

  @override
  State<_Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<_Waveform>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  // Whole-number speeds so the loop has no visible jump.
  static const _phases = [0.0, 1.05, 2.1, 0.52, 1.57];
  static const _speeds = [1, 2, 1, 2, 1];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Playing recording',
      child: SizedBox(
        height: 28,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < _phases.length; i++)
                Container(
                  width: 5,
                  height:
                      16.5 +
                      11.5 *
                          math.sin(
                            _controller.value * 2 * math.pi * _speeds[i] +
                                _phases[i],
                          ),
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
