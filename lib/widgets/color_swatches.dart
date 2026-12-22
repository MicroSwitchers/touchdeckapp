import 'package:flutter/material.dart';

import '../constants.dart';
import '../theme.dart';

/// The button colours, as finger-sized swatches that wrap to any width.
class ColorSwatches extends StatelessWidget {
  const ColorSwatches({
    super.key,
    required this.selected,
    required this.onSelected,
  });
  final String selected;
  final ValueChanged<ButtonColorDef> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final c in kColors)
          Swatch(
            name: c.name,
            color: c.primary,
            selected: c.name == selected,
            onTap: () => onSelected(c),
          ),
      ],
    );
  }
}

class Swatch extends StatelessWidget {
  const Swatch({
    super.key,
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      child: Tooltip(
        message: name,
        excludeFromSemantics: true,
        child: Material(
          color: color,
          shape: CircleBorder(
            side: BorderSide(
              color: selected
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.18),
              width: selected ? 4 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox.square(
              dimension: 48,
              child: selected
                  ? Icon(
                      Icons.check,
                      color: isLightColor(color) ? Colors.black : Colors.white,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks before something destructive. True only if [action] was chosen.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(title, style: const TextStyle(fontSize: 20)),
      content: Text(
        message,
        style: TextStyle(fontSize: 15, color: kTextMuted, height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFDC2626),
          ),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}
