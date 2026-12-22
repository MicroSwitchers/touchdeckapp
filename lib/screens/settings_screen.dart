import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../constants.dart';
import '../layout.dart' show kMaxScale, kMinScale;
import '../models/app_button.dart';
import '../services/app_state.dart';
import '../theme.dart';
import '../widgets/color_swatches.dart';
import '../widgets/profile_card.dart';
import '../widgets/settings_widgets.dart';

enum _Tab { buttons, activation, setup }

/// Pops with `true` when the user asked to move the buttons.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  _Tab _tab = _Tab.buttons;

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    // Phones held sideways have no height to spare: one row holds everything.
    final compact = MediaQuery.sizeOf(context).height < 500;

    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                if (compact)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                    child: Row(
                      children: [
                        Expanded(child: _tabs()),
                        const SizedBox(width: 12),
                        FilledButton(
                          onPressed: _close,
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 8, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: const Text(
                              'Settings',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: _close,
                          tooltip: 'Close settings',
                          icon: Icon(Icons.close, size: 28, color: kTextMuted),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                    child: _tabs(),
                  ),
                ],
                Divider(height: 1, color: kHairline),
                Expanded(
                  child: SingleChildScrollView(
                    key: ValueKey(_tab), // each tab starts at the top
                    padding: const EdgeInsets.all(14),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: switch (_tab) {
                        _Tab.buttons => _buttonsTab(state),
                        _Tab.activation => _activationTab(state),
                        _Tab.setup => _setupTab(state),
                      },
                    ),
                  ),
                ),
                if (!compact) ...[
                  Divider(height: 1, color: kHairline),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        onPressed: _close,
                        child: const Text('Done'),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabs() => ChoiceRow(
    choices: [
      for (final (tab, label) in const [
        (_Tab.buttons, 'Buttons'),
        (_Tab.activation, 'Activation'),
        (_Tab.setup, 'Setup'),
      ])
        Choice(
          label,
          selected: _tab == tab,
          onSelected: () => setState(() => _tab = tab),
        ),
    ],
  );

  // ══════════════════════════════════════════════════════════════════
  //  BUTTONS
  // ══════════════════════════════════════════════════════════════════
  List<Widget> _buttonsTab(AppState state) {
    final btn = state.buttons.firstWhere(
      (b) => b.id == state.editingBtnId,
      orElse: () => state.buttons.first,
    );
    return [
      _buttonSelector(state, btn),
      const SizedBox(height: 14),
      SettingsSection(
        title: 'Label',
        icon: Icons.text_fields,
        children: [
          _TextInput(
            key: ValueKey('label-${btn.id}'),
            value: btn.label,
            hint: 'e.g. Yes, No, Help',
            maxLength: 40,
            onChanged: (v) => state.updateButton(btn.id, (b) => b.label = v),
          ),
        ],
      ),
      SettingsSection(
        title: 'Phrases & audio',
        icon: Icons.chat_bubble_outline,
        description:
            'Type text to have it read aloud, or tap the microphone to record '
            'your own voice. With a recording, the text is shown as a caption. '
            'Each press moves on to the next phrase, up to '
            '${AppState.maxPhrases}.',
        children: [
          for (var i = 0; i < btn.phrases.length; i++)
            _phraseCard(state, btn, i),
          if (btn.phrases.length < AppState.maxPhrases)
            OutlinedButton.icon(
              onPressed: () => state.addPhrase(btn.id),
              icon: const Icon(Icons.add),
              label: const Text('Add phrase'),
            ),
        ],
      ),
      SettingsSection(
        title: 'Colour',
        icon: Icons.palette_outlined,
        children: [
          ColorSwatches(
            selected: btn.color.name,
            onSelected: (c) => state.updateButton(btn.id, (b) => b.color = c),
          ),
        ],
      ),
      SettingsSection(
        title: 'Size',
        icon: Icons.aspect_ratio,
        children: [
          SliderTile(
            label: 'Button size',
            valueLabel: '${btn.scale.toStringAsFixed(1)}×',
            value: btn.scale,
            min: kMinScale,
            max: kMaxScale,
            divisions: 22,
            onChanged: (v) => state.updateButton(btn.id, (b) => b.scale = v),
          ),
        ],
      ),
      SettingsSection(
        title: 'Pressing again while it is playing',
        icon: Icons.lock_clock,
        description: btn.blockWhilePlaying
            ? 'Presses are ignored until the message ends. Best for long '
                  'phrases or songs.'
            : 'Pressing again stops the message and plays the next phrase.',
        children: [
          ChoiceRow(
            choices: [
              Choice(
                'Ignore',
                selected: btn.blockWhilePlaying,
                onSelected: () => state.updateButton(
                  btn.id,
                  (b) => b.blockWhilePlaying = true,
                ),
              ),
              Choice(
                'Interrupt',
                selected: !btn.blockWhilePlaying,
                onSelected: () => state.updateButton(
                  btn.id,
                  (b) => b.blockWhilePlaying = false,
                ),
              ),
            ],
          ),
        ],
      ),
      if (state.buttons.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _dangerButton(
            label: 'Delete this button',
            icon: Icons.delete_outline,
            title: 'Delete this button?',
            message:
                'Its phrases and recordings are deleted too. This cannot be '
                'undone.',
            action: 'Delete',
            onConfirmed: () => state.deleteButton(btn.id),
          ),
        ),
      _heading('All buttons'),
      SettingsSection(
        title: 'Label position',
        icon: Icons.text_format,
        children: [
          ChoiceRow(
            choices: [
              for (final (pos, label) in const [
                (LabelPosition.on, 'On button'),
                (LabelPosition.under, 'Under'),
                (LabelPosition.off, 'Hidden'),
              ])
                Choice(
                  label,
                  selected: state.labelPos == pos,
                  onSelected: () => state.update(() => state.labelPos = pos),
                ),
            ],
          ),
        ],
      ),
      SettingsSection(
        title: 'Touch target',
        icon: Icons.touch_app_outlined,
        description: state.buttons.length > 1
            ? 'Whole screen is available when there is only one button.'
            : 'Choose whether to touch the button itself or anywhere on the '
                  'screen.',
        children: [
          ChoiceRow(
            choices: [
              Choice(
                'Whole screen',
                selected: state.touchTargetScreen,
                onSelected: state.buttons.length > 1
                    ? null
                    : () => state.update(() => state.touchTargetScreen = true),
              ),
              Choice(
                'Button only',
                selected: !state.touchTargetScreen,
                onSelected: () =>
                    state.update(() => state.touchTargetScreen = false),
              ),
            ],
          ),
        ],
      ),
      SettingsSection(
        title: 'Layout',
        icon: Icons.grid_view,
        description: 'Drag and resize the buttons on the main screen.',
        children: [
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.open_with),
            label: const Text('Move & place buttons'),
          ),
        ],
      ),
      _dangerButton(
        label: 'Reset buttons to default',
        icon: Icons.refresh,
        title: 'Reset all buttons?',
        message:
            'Every button in this profile, with its phrases and recordings, '
            'is replaced by one blank button. This cannot be undone.',
        action: 'Reset',
        onConfirmed: state.resetToDefault,
      ),
      const SizedBox(height: 14),
    ];
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
    ),
  );

  Widget _buttonSelector(AppState state, AppButton selected) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (i, b) in state.buttons.indexed)
          ChoiceChip(
            selected: b.id == selected.id,
            onSelected: (_) => state.update(() => state.editingBtnId = b.id),
            showCheckmark: false,
            avatar: CircleAvatar(backgroundColor: b.color.primary),
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                b.label.trim().isEmpty ? 'Button ${i + 1}' : b.label,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            labelStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
            padding: const EdgeInsets.all(10),
            backgroundColor: Colors.white.withValues(alpha: 0.05),
            selectedColor: kAccentStrong.withValues(alpha: 0.55),
            side: BorderSide(
              color: b.id == selected.id ? kAccentSoft : kHairline,
              width: b.id == selected.id ? 2 : 1,
            ),
          ),
        if (state.buttons.length < AppState.maxButtons)
          ActionChip(
            onPressed: state.addButton,
            avatar: const Icon(Icons.add, color: kAccentSoft),
            label: const Text('Add button'),
            labelStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: kAccentSoft,
            ),
            padding: const EdgeInsets.all(10),
            backgroundColor: Colors.transparent,
            side: BorderSide(color: kAccent.withValues(alpha: 0.5)),
          ),
      ],
    );
  }

  Widget _phraseCard(AppState state, AppButton btn, int i) {
    final hasAudio = btn.hasAudio[i];
    final hasText = btn.phrases[i].trim().isNotEmpty;
    final recording = state.isRecordingPhrase(btn.id, i);
    final (badge, color) = recording
        ? ('Recording', const Color(0xFFFCA5A5))
        : hasAudio
        ? ('Recorded voice', const Color(0xFF6EE7B7))
        : hasText
        ? ('Spoken text', kAccentSoft)
        : ('Empty', kTextMuted);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: recording ? kDanger : kHairline),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                '${i + 1}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: recording
                    ? _RecordingTimer(started: state.recordingStarted!)
                    : Text(
                        badge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: color),
                      ),
              ),
              if (!recording && (hasAudio || hasText))
                IconButton(
                  tooltip: 'Listen',
                  onPressed: state.isRecording
                      ? null
                      : () => hasAudio
                            ? state.playPreview(btn.id, i)
                            : state.previewPhraseText(btn.phrases[i]),
                  icon: const Icon(Icons.play_arrow_rounded, size: 28),
                ),
              if (hasAudio)
                IconButton(
                  tooltip: 'Delete recording',
                  onPressed: () async {
                    if (await confirmDialog(
                      context,
                      title: 'Delete this recording?',
                      message: 'This cannot be undone.',
                      action: 'Delete',
                    )) {
                      state.deleteRecording(btn.id, i);
                    }
                  },
                  icon: const Icon(Icons.mic_off_outlined, color: kDanger),
                )
              else
                IconButton(
                  tooltip: recording ? 'Stop recording' : 'Record your voice',
                  onPressed: state.isRecording && !recording
                      ? null
                      : () => state.toggleRecording(btn.id, i),
                  style: recording
                      ? IconButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                        )
                      : null,
                  icon: Icon(recording ? Icons.stop_rounded : Icons.mic_none),
                ),
              if (btn.phrases.length > 1)
                IconButton(
                  tooltip: 'Remove phrase ${i + 1}',
                  onPressed: () => _removePhrase(state, btn, i),
                  icon: Icon(Icons.close, color: kTextMuted),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _TextInput(
              key: ValueKey('phrase-${btn.id}-${state.phraseRevision}-$i'),
              value: btn.phrases[i],
              hint: hasAudio ? 'Caption (optional)' : 'What should it say?',
              multiline: true,
              onChanged: (v) =>
                  state.updateButton(btn.id, (b) => b.phrases[i] = v),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _removePhrase(AppState state, AppButton btn, int i) async {
    if (btn.hasAudio[i] &&
        !await confirmDialog(
          context,
          title: 'Remove this phrase?',
          message: 'Its recording is deleted too. This cannot be undone.',
          action: 'Remove',
        )) {
      return;
    }
    await state.removePhrase(btn.id, i);
  }

  Widget _dangerButton({
    required String label,
    required IconData icon,
    required String title,
    required String message,
    required String action,
    required VoidCallback onConfirmed,
  }) {
    return OutlinedButton.icon(
      onPressed: () async {
        if (await confirmDialog(
          context,
          title: title,
          message: message,
          action: action,
        )) {
          onConfirmed();
        }
      },
      icon: Icon(icon),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: kDanger,
        side: BorderSide(color: kDanger.withValues(alpha: 0.4)),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════
  //  ACTIVATION
  // ══════════════════════════════════════════════════════════════════
  List<Widget> _activationTab(AppState state) {
    final mode = state.activationMode;
    final canScan = state.buttons.length > 1;
    void setMode(ActivationMode m) =>
        state.update(() => state.activationMode = m);

    return [
      SettingsSection(
        title: 'Activation method',
        icon: Icons.ads_click,
        description: switch (mode) {
          ActivationMode.press => 'Speaks as soon as a button is touched.',
          ActivationMode.release => 'Speaks when the finger is lifted.',
          ActivationMode.scan =>
            'Highlights each button in turn. Press a switch, or tap anywhere, '
                'to choose the highlighted one.',
        },
        children: [
          ChoiceRow(
            choices: [
              Choice(
                'Press',
                selected: mode == ActivationMode.press,
                onSelected: () => setMode(ActivationMode.press),
              ),
              Choice(
                'Release',
                selected: mode == ActivationMode.release,
                onSelected: () => setMode(ActivationMode.release),
              ),
              Choice(
                'Scan',
                selected: mode == ActivationMode.scan,
                onSelected: canScan ? () => setMode(ActivationMode.scan) : null,
              ),
            ],
          ),
          if (!canScan) ...[
            const SizedBox(height: 10),
            const SettingsNote('Add a second button to use scanning.'),
          ],
        ],
      ),
      if (mode == ActivationMode.scan) ..._scanSections(state),
      SettingsSection(
        title: 'Tap feedback',
        icon: Icons.notifications_none,
        children: [
          ToggleTile(
            title: 'Click sound',
            value: state.audioCueEnabled,
            onChanged: (v) => state.update(() => state.audioCueEnabled = v),
          ),
          ToggleTile(
            title: 'Vibration',
            subtitle: state.supportsHaptics
                ? null
                : 'Not available in this browser or on this device',
            value: state.hapticsEnabled && state.supportsHaptics,
            onChanged: state.supportsHaptics
                ? (v) => state.update(() => state.hapticsEnabled = v)
                : null,
          ),
        ],
      ),
      SettingsSection(
        title: 'Cooldown',
        icon: Icons.hourglass_bottom,
        description:
            'Ignores further presses for a short time, to prevent accidental '
            'double taps.',
        children: [
          SliderTile(
            label: 'Wait after a press',
            valueLabel: state.debounceTime == 0
                ? 'Off'
                : '${state.debounceTime.toStringAsFixed(1)} s',
            value: state.debounceTime,
            min: 0,
            max: 5,
            divisions: 10,
            onChanged: (v) => state.update(() => state.debounceTime = v),
          ),
        ],
      ),
    ];
  }

  List<Widget> _scanSections(AppState state) {
    return [
      SettingsSection(
        title: 'Scan speed',
        icon: Icons.speed,
        children: [
          SliderTile(
            label: 'Time on each button',
            valueLabel: '${state.scanInterval.toStringAsFixed(1)} s',
            value: state.scanInterval,
            min: 0.5,
            max: 5,
            divisions: 9,
            onChanged: (v) => state.update(() => state.scanInterval = v),
          ),
        ],
      ),
      SettingsSection(
        title: 'Highlight colour',
        icon: Icons.palette_outlined,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final c in kScanColors)
                Swatch(
                  name: c.name,
                  color: c.swatch,
                  selected: state.scanColor == c.name,
                  onTap: () => state.update(() => state.scanColor = c.name),
                ),
            ],
          ),
        ],
      ),
      SettingsSection(
        title: 'Choosing a phrase',
        icon: Icons.view_agenda_outlined,
        description: state.scanSubScan
            ? 'After choosing a button, its phrases are scanned so one can be '
                  'picked.'
            : 'Choosing a button speaks its next phrase.',
        children: [
          ChoiceRow(
            choices: [
              Choice(
                'Next phrase',
                selected: !state.scanSubScan,
                onSelected: () => state.update(() => state.scanSubScan = false),
              ),
              Choice(
                'Sub-scan',
                selected: state.scanSubScan,
                onSelected: () => _enableSubScan(state),
              ),
            ],
          ),
        ],
      ),
      SettingsSection(
        title: 'Starting and stopping',
        icon: Icons.play_circle_outline,
        children: [
          ToggleTile(
            title: 'Click to begin',
            subtitle: 'The first press starts scanning',
            value: state.scanClickToBegin,
            onChanged: (v) => state.update(() => state.scanClickToBegin = v),
          ),
          ToggleTile(
            title: 'Click to restart',
            subtitle: 'After scanning stops, a press starts it again',
            value: state.scanClickToRestart,
            onChanged: (v) => state.update(() => state.scanClickToRestart = v),
          ),
          ToggleTile(
            title: 'Stop scan on selection',
            subtitle: 'Scanning stops once a button is chosen',
            value: state.scanStopOnSelection,
            onChanged: (v) => state.update(() => state.scanStopOnSelection = v),
          ),
          ToggleTile(
            title: 'Reset countdown on selection',
            subtitle: 'Gives the full time again after each choice',
            value: state.scanResetOnActivate,
            onChanged: (v) => state.update(() => state.scanResetOnActivate = v),
          ),
        ],
      ),
      SettingsSection(
        title: 'Scan sounds',
        icon: Icons.volume_up_outlined,
        children: [
          ToggleTile(
            title: 'Tick',
            subtitle: 'A click each time the highlight moves',
            value: state.scanTick,
            onChanged: (v) => state.update(() => state.scanTick = v),
          ),
          ToggleTile(
            title: 'Speak button names',
            subtitle: 'Reads each label aloud as it is highlighted',
            value: state.scanAnnounce,
            onChanged: (v) => state.update(() => state.scanAnnounce = v),
          ),
          ToggleTile(
            title: 'Confirmation tone',
            subtitle: 'Plays a tone before the chosen phrase',
            value: state.scanConfirmTone,
            onChanged: (v) => state.update(() => state.scanConfirmTone = v),
          ),
        ],
      ),
      SettingsSection(
        title: 'Extra choices',
        icon: Icons.add_comment_outlined,
        children: [
          ToggleTile(
            title: 'Stop button',
            subtitle: 'Adds a choice that stops scanning',
            value: state.scanStopButton,
            onChanged: (v) => state.update(() => state.scanStopButton = v),
          ),
          ToggleTile(
            title: '“Something else” button',
            subtitle: 'Adds a choice that speaks a phrase of your own',
            value: state.scanAltButton,
            onChanged: (v) => state.update(() => state.scanAltButton = v),
          ),
          if (state.scanAltButton) ...[
            const SizedBox(height: 8),
            _TextInput(
              key: ValueKey('alt-${state.currentSlot}'),
              value: state.scanAltButtonPhrase,
              hint: AppState.defaultAltPhrase,
              onChanged: (v) =>
                  state.update(() => state.scanAltButtonPhrase = v),
            ),
          ],
        ],
      ),
    ];
  }

  void _enableSubScan(AppState state) {
    if (state.scanSubScan) return;
    final turnedOn = [
      if (!state.scanStopOnSelection) '“Stop scan on selection”',
      if (!state.scanConfirmTone) '“Confirmation tone”',
    ];
    state.update(() {
      state.scanSubScan = true;
      state.scanStopOnSelection = true;
      state.scanConfirmTone = true;
    });
    if (turnedOn.isEmpty) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Also turned on ${turnedOn.join(' and ')}, which work best with '
            'sub-scan.',
          ),
        ),
      );
  }

  // ══════════════════════════════════════════════════════════════════
  //  SETUP
  // ══════════════════════════════════════════════════════════════════
  List<Widget> _setupTab(AppState state) {
    return [
      SettingsSection(
        title: 'Profiles',
        icon: Icons.bookmark_outline,
        description:
            'Each profile has its own buttons, recordings, activation settings '
            'and background.',
        children: [
          for (var i = 0; i < AppState.slotCount; i++)
            ProfileCard(
              number: i + 1,
              name: state.slotNames[i],
              selected: state.currentSlot == i,
              selectedLabel: 'In use',
              onTap: () => state.switchToSlot(i),
              onRename: () => _renameProfile(state, i),
            ),
        ],
      ),
      SettingsSection(
        title: 'Background colour',
        icon: Icons.format_color_fill,
        description: 'For this profile.',
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [for (final b in kBgColors) _backgroundChip(state, b)],
          ),
        ],
      ),
      _heading('All profiles'),
      SettingsSection(
        title: 'Speech',
        icon: Icons.record_voice_over_outlined,
        children: [
          ListTile(
            onTap: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => const _VoicePicker(),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text(
              'Voice',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              _voiceLabel(state),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, color: kTextMuted),
            ),
            trailing: Icon(Icons.chevron_right, color: kTextMuted),
          ),
          const SizedBox(height: 8),
          SliderTile(
            label: 'Speed',
            valueLabel: '${state.ttsRate.toStringAsFixed(2)}×',
            value: state.ttsRate,
            min: 0.25,
            max: 2,
            divisions: 7,
            onChanged: (v) => state.updateGlobal(() => state.ttsRate = v),
          ),
          SliderTile(
            label: 'Volume',
            valueLabel: '${(state.ttsVolume * 100).round()}%',
            value: state.ttsVolume,
            min: 0,
            max: 1,
            divisions: 10,
            onChanged: (v) => state.updateGlobal(() => state.ttsVolume = v),
          ),
          OutlinedButton.icon(
            onPressed: () => state.previewPhraseText(
              'This is how your messages will sound.',
            ),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Try it'),
          ),
        ],
      ),
      SettingsSection(
        title: 'Recorded voice',
        icon: Icons.volume_up_outlined,
        description:
            'Quiet recordings are made louder, up to the amount you choose.',
        children: [
          SliderTile(
            label: 'Volume boost',
            valueLabel: state.playbackGain <= 1
                ? 'Off'
                : '${state.playbackGain.round()}×',
            value: state.playbackGain,
            min: 1,
            max: 40,
            divisions: 39,
            onChanged: (v) => state.updateGlobal(() => state.playbackGain = v),
          ),
        ],
      ),
      SettingsSection(
        title: 'Menu guard',
        icon: Icons.lock_outline,
        description:
            'Protects the Settings and Move buttons from accidental touches.',
        children: [
          ChoiceRow(
            choices: [
              for (final (mode, label) in const [
                (GuardMode.hold, 'Hold'),
                (GuardMode.taps, 'Taps'),
                (GuardMode.off, 'Off'),
              ])
                Choice(
                  label,
                  selected: state.guardMode == mode,
                  onSelected: () =>
                      state.updateGlobal(() => state.guardMode = mode),
                ),
            ],
          ),
          if (state.guardMode == GuardMode.hold) ...[
            const SizedBox(height: 14),
            SliderTile(
              label: 'Hold for',
              valueLabel: '${state.guardHoldSeconds.toStringAsFixed(1)} s',
              value: state.guardHoldSeconds,
              min: 1,
              max: 10,
              divisions: 18,
              onChanged: (v) =>
                  state.updateGlobal(() => state.guardHoldSeconds = v),
            ),
          ],
          if (state.guardMode == GuardMode.taps) ...[
            const SizedBox(height: 14),
            SliderTile(
              label: 'Number of taps',
              valueLabel: '${state.guardTapCount}',
              value: state.guardTapCount.toDouble(),
              min: 2,
              max: 5,
              divisions: 3,
              onChanged: (v) =>
                  state.updateGlobal(() => state.guardTapCount = v.round()),
            ),
          ],
        ],
      ),
      SettingsSection(
        title: 'Fullscreen',
        icon: Icons.fullscreen,
        children: [
          ToggleTile(
            title: 'Hide the system bars',
            subtitle: state.supportsFullscreen
                ? 'Swipe from the edge to bring them back for a moment'
                : 'Not available here. On an iPhone, use Share → Add to Home '
                      'Screen for a full-screen app.',
            value: state.isFullscreen && state.supportsFullscreen,
            onChanged: state.supportsFullscreen ? state.setFullscreen : null,
          ),
        ],
      ),
      _heading('Keyboards and switches'),
      SettingsSection(
        title: 'Switch access',
        icon: Icons.keyboard_alt_outlined,
        description:
            'Adapted switches usually act as a keyboard. Choose which key does '
            'what in this profile.',
        children: [
          for (var i = 0; i < AppState.maxButtons; i++)
            KeyTile(
              label: i < state.buttons.length
                  ? state.buttons[i].label.trim().isEmpty
                        ? 'Button ${i + 1}'
                        : state.buttons[i].label
                  : 'Button ${i + 1} (not added)',
              keyLabel: state.switchKeys[i],
              onChanged: i < state.buttons.length
                  ? (k) => state.update(() => state.switchKeys[i] = k)
                  : null,
            ),
          KeyTile(
            label: 'Choose while scanning',
            keyLabel: state.scanConfirmKey,
            onChanged: (k) => state.update(() => state.scanConfirmKey = k),
          ),
        ],
      ),
      SettingsSection(
        title: 'Settings shortcut',
        icon: Icons.vpn_key_outlined,
        description:
            'Opens Settings straight away, for whoever sets up the app. '
            'Applies to all profiles.',
        children: [
          KeyTile(
            label: 'Open Settings',
            keyLabel: state.settingsKey,
            onChanged: (k) => state.updateGlobal(() => state.settingsKey = k),
          ),
        ],
      ),
      SettingsSection(
        title: 'Storage',
        icon: Icons.storage,
        children: [
          _StorageUse(state: state),
          const SizedBox(height: 12),
          _dangerButton(
            label: 'Delete all recordings',
            icon: Icons.delete_outline,
            title: 'Delete all recordings?',
            message:
                'Every recording in “${state.slotNames[state.currentSlot]}” is '
                'deleted. Text is kept, and other profiles are not affected. '
                'This cannot be undone.',
            action: 'Delete',
            onConfirmed: state.clearAllAudio,
          ),
        ],
      ),
    ];
  }

  Widget _backgroundChip(AppState state, BackgroundColorDef b) {
    final selected = state.bgColorName == b.name;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: b.color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected
                ? kAccentSoft
                : Colors.white.withValues(alpha: 0.25),
            width: selected ? 4 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => state.update(() => state.bgColorName = b.name),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Text(
              b.name,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: isLightColor(b.color) ? Colors.black87 : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _voiceLabel(AppState state) {
    final id = state.selectedVoiceURI;
    if (id.isEmpty) return 'Default';
    final match = state.ttsVoices
        .where((v) => v['uri'] == id || v['name'] == id)
        .firstOrNull;
    return match == null ? 'Default' : '${match['name']} (${match['lang']})';
  }

  Future<void> _renameProfile(AppState state, int slot) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(current: state.slotNames[slot]),
    );
    if (name != null) await state.setSlotName(slot, name);
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.current});
  final String current;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.current)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.current.length,
    );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Rename profile', style: TextStyle(fontSize: 20)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 24,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// Text field that saves on every change. Give it a key that identifies what
/// is being edited: it only reads [value] when first shown.
class _TextInput extends StatelessWidget {
  const _TextInput({
    super.key,
    required this.value,
    required this.hint,
    required this.onChanged,
    this.multiline = false,
    this.maxLength,
  });
  final String value;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool multiline;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value,
      onChanged: onChanged,
      maxLength: maxLength,
      minLines: 1,
      maxLines: multiline ? 4 : 1,
      textInputAction: TextInputAction.done,
      textCapitalization: TextCapitalization.sentences,
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      style: const TextStyle(fontSize: 17),
      decoration: InputDecoration(hintText: hint, counterText: ''),
    );
  }
}

class _RecordingTimer extends StatefulWidget {
  const _RecordingTimer({required this.started});
  final DateTime started;

  @override
  State<_RecordingTimer> createState() => _RecordingTimerState();
}

class _RecordingTimerState extends State<_RecordingTimer> {
  late final Timer _timer = Timer.periodic(
    const Duration(milliseconds: 500),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = DateTime.now().difference(widget.started);
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return Text(
      'Recording  ${d.inMinutes}:$seconds',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: Color(0xFFFCA5A5),
      ),
    );
  }
}

/// Space used by this profile's recordings, measured again whenever they change.
class _StorageUse extends StatefulWidget {
  const _StorageUse({required this.state});
  final AppState state;

  @override
  State<_StorageUse> createState() => _StorageUseState();
}

class _StorageUseState extends State<_StorageUse> {
  Object? _measured;
  int? _bytes;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final signature =
        '${state.currentSlot} '
        '${state.buttons.map((b) => '${b.id}${b.hasAudio}').join()}';
    if (signature != _measured) {
      _measured = signature;
      state.recordingsSize().then((bytes) {
        if (mounted && _measured == signature) setState(() => _bytes = bytes);
      });
    }
    return SettingsNote(switch (_bytes) {
      null => 'Measuring…',
      0 => 'No recordings in this profile.',
      final b => 'Recordings in this profile use ${AppState.formatBytes(b)}.',
    });
  }
}

class _VoicePicker extends StatefulWidget {
  const _VoicePicker();

  @override
  State<_VoicePicker> createState() => _VoicePickerState();
}

class _VoicePickerState extends State<_VoicePicker> {
  String _filter = '';

  @override
  void initState() {
    super.initState();
    context.read<AppState>().refreshVoices();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final language = PlatformDispatcher.instance.locale.languageCode;
    String lang(Map<String, dynamic> v) => '${v['lang']}';
    final query = _filter.toLowerCase();
    final voices =
        state.ttsVoices
            .where(
              (v) => '${v['name']} ${v['lang']}'.toLowerCase().contains(query),
            )
            .toList()
          // The device's own language first, then alphabetically.
          ..sort((a, b) {
            int rank(Map<String, dynamic> v) =>
                lang(v).startsWith(language) ? 0 : 1;
            final byLanguage = rank(a).compareTo(rank(b));
            if (byLanguage != 0) return byLanguage;
            return '${lang(a)} ${a['name']}'.compareTo(
              '${lang(b)} ${b['name']}',
            );
          });

    void choose(String id) {
      state.updateGlobal(() => state.selectedVoiceURI = id);
      state.previewPhraseText('Hello, this is my voice.');
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _filter = v),
                      decoration: const InputDecoration(
                        hintText: 'Search voices or languages',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: voices.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return _tile(
                      'Default',
                      state.ttsVoices.isEmpty
                          ? 'No other voices found on this device yet'
                          : 'Your device’s usual voice',
                      state.selectedVoiceURI.isEmpty,
                      () => choose(''),
                    );
                  }
                  final v = voices[i - 1];
                  return _tile(
                    '${v['name']}',
                    lang(v),
                    state.selectedVoiceURI == v['uri'],
                    () => choose('${v['uri']}'),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(String name, String note, bool selected, VoidCallback onTap) {
    return ListTile(
      onTap: onTap,
      selected: selected,
      selectedColor: Colors.white,
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(note, style: TextStyle(color: kTextMuted)),
      trailing: selected
          ? const Icon(Icons.check_circle, color: kAccentSoft)
          : null,
    );
  }
}
