import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../theme.dart';
import '../widgets/profile_card.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _fadeCtrl;
  late final AnimationController _slideCtrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _slideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fade = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slide = Tween(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOut));

    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) {
        _fadeCtrl.forward();
        _slideCtrl.forward();
      }
    });
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
    super.dispose();
  }

  void _goHome() {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const HomeScreen(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
        transitionDuration: const Duration(milliseconds: 450),
      ),
    );
  }

  bool _leaving = false;

  Future<void> _selectSlot(AppState state, int slot) async {
    if (_leaving) return; // ignore a double tap
    _leaving = true;
    // Straight from the tap, because browsers only allow it then.
    state.applyFullscreen();
    if (slot != state.currentSlot) {
      await state.switchToSlot(slot);
    }
    if (mounted) _goHome();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      backgroundColor: const Color(0xFF09090B),
      body: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                // Phones held sideways: branding beside the profiles.
                final sideBySide = box.maxHeight < 560 && box.maxWidth >= 560;
                final profiles = _profiles(state);
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 20,
                        ),
                        child: sideBySide
                            ? ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 960,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(child: _brand(88)),
                                    const SizedBox(width: 32),
                                    Expanded(child: profiles),
                                  ],
                                ),
                              )
                            : ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 520,
                                ),
                                child: Column(
                                  children: [
                                    _brand(120),
                                    const SizedBox(height: 32),
                                    profiles,
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _brand(double iconSize) {
    return Column(
      children: [
        Container(
          width: iconSize,
          height: iconSize,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(iconSize / 4),
            boxShadow: [
              BoxShadow(
                color: kAccent.withValues(alpha: 0.35),
                blurRadius: 40,
                spreadRadius: 4,
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(painter: _IconPainter()),
        ),
        const SizedBox(height: 18),
        const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'TapDeck',
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
              height: 1,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Quick and flexible talking switch configurations',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: kTextMuted, height: 1.4),
        ),
        const SizedBox(height: 10),
        Text(
          'by Niall Brown · Early Childhood Vision Consultant',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: kTextMuted),
        ),
      ],
    );
  }

  Widget _profiles(AppState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Choose a profile',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: kTextStrong,
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < AppState.slotCount; i++)
          ProfileCard(
            number: i + 1,
            name: state.slotNames[i],
            selected: state.isInitialized && state.currentSlot == i,
            selectedLabel: 'Last used',
            onTap: state.isInitialized ? () => _selectSlot(state, i) : null,
          ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, size: 18, color: Colors.amber.shade400),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'For informal and recreational use only. Not a primary '
                'communication device. All data is saved locally on your '
                'device.',
                style: TextStyle(fontSize: 13, color: kTextMuted, height: 1.5),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Icon painter — matches the SVG (512×512 coordinate space) ────────────────

class _IconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 512.0;

    // Background
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = const Color(0xFF09090B),
    );

    final bubblePaint = Paint()..color = const Color(0xFF6366F1);

    // Rim highlight (rect2-9): x=157 y=108 w=232 h=210 rx=116 — lighter tint
    final rimPaint = Paint()..color = const Color(0xFF9292F4);
    canvas.drawRRect(
      RRect.fromLTRBR(
        157 * s,
        108 * s,
        389 * s,
        318 * s,
        Radius.circular(116 * s),
      ),
      rimPaint,
    );

    // Main bubble (rect2): x=140 y=110 w=232 h=210 rx=116
    canvas.drawRRect(
      RRect.fromLTRBR(
        140 * s,
        110 * s,
        372 * s,
        320 * s,
        Radius.circular(116 * s),
      ),
      bubblePaint,
    );

    // Bubble tail: translated points (180,288) (156,362) (250,288)
    final tailPath = Path()
      ..moveTo(180 * s, 288 * s)
      ..lineTo(156 * s, 362 * s)
      ..lineTo(250 * s, 288 * s)
      ..close();
    canvas.drawPath(tailPath, bubblePaint);

    // Sound-wave bars
    final barR = Radius.circular(15 * s);

    // Left bar — x=184 y=174 w=30 h=89, 85% opacity
    canvas.drawRRect(
      RRect.fromLTRBR(184 * s, 174 * s, 214 * s, 263 * s, barR),
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
    // Centre bar — x=241 y=152 w=30 h=131, 100% opacity
    canvas.drawRRect(
      RRect.fromLTRBR(241 * s, 152 * s, 271 * s, 283 * s, barR),
      Paint()..color = Colors.white,
    );
    // Right bar — x=298 y=174 w=30 h=89, 85% opacity
    canvas.drawRRect(
      RRect.fromLTRBR(298 * s, 174 * s, 328 * s, 263 * s, barR),
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
