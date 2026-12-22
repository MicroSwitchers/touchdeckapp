import 'package:flutter/material.dart';

import '../theme.dart';

/// One of the three profiles, as listed on the start screen and in Settings.
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.number,
    required this.name,
    required this.selected,
    required this.selectedLabel,
    this.onTap,
    this.onRename,
  });

  final int number;
  final String name;
  final bool selected;
  final String selectedLabel;
  final VoidCallback? onTap;
  final VoidCallback? onRename;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected
            ? const Color(0xFF312E81).withValues(alpha: 0.55)
            : Colors.white.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? const Color(0xFF818CF8) : kHairline,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? kAccentStrong
                          : Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Text(
                      '$number',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: kTextStrong,
                          ),
                        ),
                        if (selected)
                          Text(
                            selectedLabel,
                            style: const TextStyle(
                              fontSize: 13,
                              color: kAccentSoft,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (onRename != null)
                    IconButton(
                      onPressed: onRename,
                      tooltip: 'Rename $name',
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: kTextMuted,
                      ),
                    )
                  else
                    Icon(Icons.chevron_right, color: kTextMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
