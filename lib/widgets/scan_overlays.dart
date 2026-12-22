import 'package:flutter/material.dart';

import '../constants.dart';
import '../services/app_state.dart';
import '../theme.dart';

/// "Stop" or "Something Else": extra targets the scanner steps through.
class ScanExtraButton extends StatefulWidget {
  const ScanExtraButton({
    super.key,
    required this.icon,
    required this.label,
    required this.highlighted,
    required this.scanColor,
    this.activateCount = 0,
  });
  final IconData icon;
  final String label;
  final bool highlighted;
  final ScanColorDef scanColor;

  /// Flashes each time this goes up.
  final int activateCount;

  @override
  State<ScanExtraButton> createState() => _ScanExtraButtonState();
}

class _ScanExtraButtonState extends State<ScanExtraButton>
    with SingleTickerProviderStateMixin {
  late final _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    value: 1,
  );

  @override
  void didUpdateWidget(ScanExtraButton old) {
    super.didUpdateWidget(old);
    if (widget.activateCount > old.activateCount) _flash.forward(from: 0);
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.highlighted;
    final color = on ? widget.scanColor.ring : Colors.white;
    return AnimatedBuilder(
      animation: _flash,
      builder: (context, child) {
        final t = 1 - _flash.value; // 1 at the moment of activation
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: on ? color : Colors.white.withValues(alpha: 0.35),
              width: on ? 4 : 1.5,
              strokeAlign: BorderSide.strokeAlignOutside,
            ),
            boxShadow: [
              if (on || t > 0)
                BoxShadow(
                  color: widget.scanColor.glow,
                  blurRadius: 18 + 30 * t,
                  spreadRadius: 2 + 10 * t,
                ),
            ],
          ),
          child: child,
        );
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(widget.icon, size: 22, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              widget.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The phrases of one button, while the scanner steps through them.
class SubScanPanel extends StatefulWidget {
  const SubScanPanel({super.key, required this.state});
  final AppState state;

  @override
  State<SubScanPanel> createState() => _SubScanPanelState();
}

class _SubScanPanelState extends State<SubScanPanel> {
  final _activeKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final btn = state.buttons
        .where((b) => b.id == state.subScanBtnId)
        .firstOrNull;
    if (btn == null) return const SizedBox.shrink();
    final accent = state.currentScanColor.ring;

    // Long lists scroll by themselves to keep the current phrase in view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _activeKey.currentContext;
      if (row == null || !row.mounted) return;
      Scrollable.ensureVisible(
        row,
        alignment: 0.5,
        duration: const Duration(milliseconds: 200),
      );
    });

    return Center(
      child: Container(
        margin: const EdgeInsets.all(20),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: const Color(0xF2000000),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accent, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (btn.label.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                child: Text(
                  btn.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final (row, slot) in state.subScanValidSlots.indexed)
                      _row(
                        btn.phrases[slot].trim(),
                        slot,
                        btn.hasAudio[slot],
                        accent,
                        active: row == state.subScanPhraseIdx,
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                'Press to choose',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: kTextMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    String text,
    int slot,
    bool hasAudio,
    Color accent, {
    required bool active,
  }) {
    return Container(
      key: active ? _activeKey : null,
      padding: const EdgeInsets.fromLTRB(15, 14, 20, 14),
      decoration: BoxDecoration(
        color: active ? accent.withValues(alpha: 0.22) : null,
        border: Border(
          left: BorderSide(
            color: active ? accent : Colors.transparent,
            width: 6,
          ),
        ),
      ),
      child: Row(
        children: [
          if (hasAudio) ...[
            Icon(Icons.mic, size: 20, color: active ? accent : kTextMuted),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              text.isEmpty ? 'Recording ${slot + 1}' : text,
              style: TextStyle(
                fontSize: 22,
                height: 1.25,
                fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                color: active ? Colors.white : kTextMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
