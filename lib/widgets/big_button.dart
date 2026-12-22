import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../constants.dart';
import '../layout.dart' show buttonDepth;
import '../models/app_button.dart';

/// A single large circular 3D-style button with polished visuals.
class BigButton extends StatefulWidget {
  final AppButton data;
  final bool isPressed;
  final bool isSpeaking;
  final bool isScanHighlighted;
  final ScanColorDef? scanColorDef;
  final bool isScanConfirmed;
  final bool showLabel;
  final bool isPositioningMode;

  /// Diameter in pixels.
  final double size;

  /// Finger down on the button.
  final VoidCallback? onPress;

  /// Finger lifted. The argument is false if it had slid off the button.
  final ValueChanged<bool>? onRelease;

  /// Activation by a screen reader or other assistive technology.
  final VoidCallback? onSemanticTap;

  const BigButton({
    super.key,
    required this.data,
    this.isPressed = false,
    this.isSpeaking = false,
    this.isScanHighlighted = false,
    this.scanColorDef,
    this.isScanConfirmed = false,
    this.showLabel = true,
    this.isPositioningMode = false,
    required this.size,
    this.onPress,
    this.onRelease,
    this.onSemanticTap,
  });

  @override
  State<BigButton> createState() => _BigButtonState();
}

class _BigButtonState extends State<BigButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _entranceController;
  late Animation<double> _scaleAnim;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _scaleAnim = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.elasticOut,
    );
    _fadeAnim = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeIn,
    );
    _entranceController.forward();
  }

  int? _pointer; // the finger that is holding this button

  void _onPointerDown(PointerDownEvent e) {
    if (_pointer != null || e.buttons != kPrimaryButton) return;
    _pointer = e.pointer;
    widget.onPress?.call();
  }

  void _onPointerUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    // A finger may wander while pressing; only leaving the button cancels.
    final r = widget.size / 2;
    widget.onRelease?.call((e.localPosition - Offset(r, r)).distance <= r + 24);
  }

  void _onPointerCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    widget.onRelease?.call(false);
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.data.color;
    final pressed = widget.isPressed;
    final size = widget.size;
    final depth = buttonDepth(size);

    // Face sits at top:0, slab peeks out below
    return FadeTransition(
      opacity: _fadeAnim,
      child: ScaleTransition(
        scale: _scaleAnim,
        child: Semantics(
          button: true,
          label: widget.data.label.isEmpty
              ? 'Message button'
              : widget.data.label,
          onTap: widget.onSemanticTap,
          excludeSemantics: true,
          child: Listener(
            onPointerDown: _onPointerDown,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerCancel,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              curve: Curves.easeOut,
              width: size,
              height: size + (pressed ? 2.0 : depth),
              transform: Matrix4.translationValues(
                0,
                pressed ? depth - 2.0 : 0,
                0,
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // ── 3D Cylinder Body (Base) ────────────
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    bottom:
                        0, // Fills the entire AnimatedContainer height (size + depth)
                    child: Container(
                      decoration: BoxDecoration(
                        // Larger than needed, so that the scan ring stays round.
                        borderRadius: BorderRadius.circular(size),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color.lerp(c.dark, Colors.black, 0.15)!,
                            Color.lerp(c.dark, Colors.black, 0.65)!,
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.60),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                            spreadRadius: -4,
                          ),
                          // Soft colored drop shadow — visible depth, no glare
                          if (!pressed)
                            BoxShadow(
                              color: c.primary.withValues(alpha: 0.28),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                              spreadRadius: -4,
                            ),
                          // Press / activation glow
                          if (pressed && !widget.isSpeaking) ...[
                            BoxShadow(
                              color: c.glowColor,
                              blurRadius: 28,
                              spreadRadius: 4,
                            ),
                          ],
                          // Speaking glow
                          if (widget.isSpeaking) ...[
                            BoxShadow(
                              color: c.glowColor,
                              blurRadius: 32,
                              spreadRadius: 6,
                            ),
                          ],
                          // Scan ring
                          if (widget.isScanHighlighted &&
                              widget.scanColorDef != null) ...[
                            BoxShadow(
                              color: widget.scanColorDef!.ring,
                              blurRadius: 0,
                              spreadRadius: 8,
                            ),
                            BoxShadow(
                              color: widget.scanColorDef!.glow,
                              blurRadius: 48,
                              spreadRadius: 6,
                            ),
                          ],
                          // Scan confirmed — brighter ring + glow in the highlight colour
                          if (widget.isScanConfirmed &&
                              widget.scanColorDef != null) ...[
                            BoxShadow(
                              color: widget.scanColorDef!.ring,
                              blurRadius: 0,
                              spreadRadius: 14,
                            ),
                            BoxShadow(
                              color: widget.scanColorDef!.glow.withValues(
                                alpha: 0.75,
                              ),
                              blurRadius: 48,
                              spreadRadius: 12,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  // ── Face tile — matte, high-contrast, no glare ──────
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        // Gentle matte gradient: slightly lighter at top, slightly
                        // darker at bottom — gives clear 3D depth without glare.
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color.lerp(
                              c.primary,
                              Colors.white,
                              pressed ? 0.0 : 0.12,
                            )!,
                            c.primary,
                            Color.lerp(c.primary, Colors.black, 0.22)!,
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                        // Colored border using the button's own dark shade — no white glare
                        border: Border.all(
                          color: Color.lerp(c.dark, Colors.black, 0.25)!,
                          width: 3.0,
                        ),
                      ),
                    ),
                  ),

                  // ── Pressed inner shadow (depth cue when tapped) ─────
                  if (pressed)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.30),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.5],
                          ),
                        ),
                      ),
                    ),

                  // ── Pressed / activated glow border ─────────────────
                  if (pressed && !widget.isSpeaking)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: c.glowColor, width: 5.0),
                        ),
                      ),
                    ),

                  // ── Speaking border ──────────────────────────────────
                  if (widget.isSpeaking)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: c.glowColor,
                            width:
                                6.0, // thicker ring — clearly visible for low vision
                          ),
                        ),
                      ),
                    ),

                  // ── Layout mode ──────────────────────────────────────
                  if (widget.isPositioningMode)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: size * 0.08,
                      child: Icon(
                        Icons.open_with_rounded,
                        size: size * 0.18,
                        color: c.textColor.withValues(alpha: 0.9),
                      ),
                    ),

                  // ── Label ────────────────────────────────────────────
                  if (widget.showLabel && widget.data.label.trim().isNotEmpty)
                    Positioned(
                      left: size * 0.09,
                      right: size * 0.09,
                      top: 0,
                      height: size,
                      child: Center(child: _label(c, size)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The label at the largest size that fits without splitting a word.
  Widget _label(ButtonColorDef c, double size) {
    final text = widget.data.label.trim();
    final longest = text
        .split(RegExp(r'\s+'))
        .reduce((a, b) => a.length >= b.length ? a : b);
    TextStyle style(double fontSize) => TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      letterSpacing: 0.3,
      height: 1.1,
      color: c.textColor,
      shadows: [
        Shadow(
          blurRadius: 4,
          offset: const Offset(0, 2),
          color: (c.textColor == Colors.black ? Colors.white : Colors.black)
              .withValues(alpha: 0.55),
        ),
      ],
    );

    final width = size * 0.82;
    var fontSize = size * 0.17;
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    while (fontSize > 10) {
      painter
        ..text = TextSpan(text: longest, style: style(fontSize))
        ..layout();
      final wordFits = painter.width <= width;
      painter
        ..text = TextSpan(text: text, style: style(fontSize))
        ..layout(maxWidth: width);
      if (wordFits && painter.height <= size * 0.56) break;
      fontSize *= 0.92;
    }
    painter.dispose();

    return Text(
      text,
      textAlign: TextAlign.center,
      textScaler: TextScaler.noScaling, // already as big as the button allows
      maxLines: 5,
      overflow: TextOverflow.ellipsis,
      style: style(fontSize),
    );
  }
}
