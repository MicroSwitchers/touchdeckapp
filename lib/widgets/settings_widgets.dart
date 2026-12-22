import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// A titled group of related settings.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.description,
  });
  final String title;
  final IconData icon;
  final String? description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 22, color: kAccentSoft),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (description != null) ...[
            const SizedBox(height: 6),
            SettingsNote(description!),
          ],
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class SettingsNote extends StatelessWidget {
  const SettingsNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(fontSize: 14, height: 1.45, color: kTextMuted),
  );
}

/// One choice out of a few, side by side. [onSelected] null disables a choice.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({super.key, required this.choices});
  final List<Choice> choices;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (i, c) in choices.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _chip(c)),
        ],
      ],
    );
  }

  Widget _chip(Choice c) {
    final enabled = c.onSelected != null;
    final color = c.selected
        ? Colors.white
        : Colors.white.withValues(alpha: enabled ? 0.75 : 0.35);
    return Semantics(
      button: true,
      selected: c.selected,
      enabled: enabled,
      child: Material(
        color: c.selected
            ? kAccentStrong.withValues(alpha: 0.55)
            : Colors.white.withValues(alpha: 0.05),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: c.selected ? kAccentSoft : kHairline,
            width: c.selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: c.onSelected,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: [
                  if (c.icon != null) ...[
                    Icon(c.icon, size: 20, color: color),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    c.label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: color,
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
}

class Choice {
  const Choice(
    this.label, {
    required this.selected,
    this.onSelected,
    this.icon,
  });
  final String label;
  final bool selected;
  final VoidCallback? onSelected;
  final IconData? icon;
}

/// An on/off setting. The whole row is the touch target.
class ToggleTile extends StatelessWidget {
  const ToggleTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      value: value,
      onChanged: onChanged,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      subtitle: subtitle == null ? null : SettingsNote(subtitle!),
    );
  }
}

class SliderTile extends StatelessWidget {
  const SliderTile({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              valueLabel,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: kAccentSoft,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          semanticFormatterCallback: (_) => '$label $valueLabel',
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// A key that can be re-assigned.
class KeyTile extends StatelessWidget {
  const KeyTile({
    super.key,
    required this.label,
    required this.keyLabel,
    required this.onChanged,
  });
  final String label;
  final String keyLabel;

  /// Called with '' to clear. Null disables the row.
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    final display = switch (keyLabel) {
      '' => 'Not set',
      ' ' => 'Space',
      _ => keyLabel,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                color: Colors.white.withValues(alpha: enabled ? 0.92 : 0.4),
              ),
            ),
          ),
          if (enabled && keyLabel.isNotEmpty)
            IconButton(
              onPressed: () => onChanged!(''),
              tooltip: 'Clear key',
              icon: Icon(Icons.close, size: 20, color: kTextMuted),
            ),
          const SizedBox(width: 4),
          OutlinedButton(
            onPressed: enabled
                ? () async {
                    final key = await showDialog<String>(
                      context: context,
                      builder: (_) => _KeyCaptureDialog(label: label),
                    );
                    if (key != null) onChanged!(key);
                  }
                : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(display, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyCaptureDialog extends StatelessWidget {
  const _KeyCaptureDialog({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) {
        final key = event.logicalKey.keyLabel;
        // Android's Back is a key too, but here it should close the dialog.
        if (event is! KeyDownEvent || key.isEmpty || key == 'Go Back') {
          return KeyEventResult.ignored;
        }
        Navigator.of(context).pop(key);
        return KeyEventResult.handled;
      },
      child: AlertDialog(
        scrollable: true,
        title: Text(label, style: const TextStyle(fontSize: 18)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.keyboard_alt_outlined,
              color: kAccentSoft,
              size: 44,
            ),
            const SizedBox(height: 14),
            Text(
              'Press a key on your keyboard, or press your switch.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: kTextMuted, height: 1.5),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}
