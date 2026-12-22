import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

// Everything platform-specific is behind one interface with two versions.
import 'app_state_io.dart'
    if (dart.library.js_interop) 'app_state_web.dart'
    as platform;

import '../constants.dart';
import '../layout.dart' as layout;
import '../models/app_button.dart';

/// How the Settings / Move buttons are protected from accidental touches.
enum GuardMode { hold, taps, off }

class AppState extends ChangeNotifier {
  AppState([this._prefs]);

  static const slotCount = 3;
  static const maxButtons = 4;
  static const maxPhrases = 10;
  static const defaultAltPhrase = 'Something Else';

  SharedPreferences? _prefs;

  /// Lets UI code trigger a rebuild after changing a field directly.
  void notify() => notifyListeners();

  /// Changes profile settings, then saves and rebuilds.
  void update(VoidCallback change) {
    change();
    saveState();
    notifyListeners();
  }

  /// Changes app-wide settings, then saves and rebuilds.
  void updateGlobal(VoidCallback change) {
    change();
    saveGlobalSettings();
    notifyListeners();
  }

  // ── Messages for the user (shown as snack bars) ──────────────────
  final _notices = StreamController<String>.broadcast();
  Stream<String> get notices => _notices.stream;

  // ── Buttons ──────────────────────────────────────────────────────
  List<AppButton> buttons = [];
  String? editingBtnId;

  /// Orientation the current layout was made in; null for older profiles.
  bool? layoutLandscape;

  /// Changes whenever phrases are renumbered, so text fields can be re-keyed.
  int phraseRevision = 0;

  // ── Profiles ─────────────────────────────────────────────────────
  int currentSlot = 0;
  List<String> slotNames = [for (var i = 1; i <= slotCount; i++) 'Slot $i'];

  // ── Per-profile settings ─────────────────────────────────────────
  ActivationMode activationMode = ActivationMode.press;
  LabelPosition labelPos = LabelPosition.on;
  bool hapticsEnabled = true;
  bool audioCueEnabled = true;
  bool touchTargetScreen = false; // false = button, true = whole screen
  double debounceTime = 0;
  double scanInterval = 2.0;
  String scanColor = 'Yellow';
  bool scanTick = true;
  bool scanAnnounce = true;
  bool scanResetOnActivate = true;
  bool scanClickToBegin = true;
  bool scanClickToRestart = true;
  bool scanStopButton = false;
  bool scanAltButton = false;
  String scanAltButtonPhrase = defaultAltPhrase;
  bool scanStopOnSelection = false;
  bool scanConfirmTone = false;
  bool scanSubScan = false;
  List<String> switchKeys = ['1', '2', '3', '4'];
  String scanConfirmKey = ' ';
  String bgColorName = 'Very Dark';

  // ── App-wide settings ────────────────────────────────────────────
  String settingsKey =
      'M'; // opens Settings from a keyboard, skipping the guard
  GuardMode guardMode = GuardMode.hold;
  double guardHoldSeconds = 3.0;
  int guardTapCount = 3;
  bool isFullscreen = false;
  double playbackGain = 40.0;
  double ttsVolume = 0.5;
  double ttsRate = 1.0; // 1.0 = normal speed
  String selectedVoiceURI = '';

  Color get backgroundColor => kBgColors
      .firstWhere((b) => b.name == bgColorName, orElse: () => kBgColors[1])
      .color;

  ScanColorDef get currentScanColor => kScanColors.firstWhere(
    (c) => c.name == scanColor,
    orElse: () => kScanColors[0],
  );

  bool get supportsFullscreen => platform.supportsFullscreen;
  bool get supportsHaptics => platform.supportsHaptics;

  // ── Runtime state ────────────────────────────────────────────────
  bool isInitialized = false;
  bool showSettings = false;
  bool isPositioningMode = false;
  String? activeButtonId; // currently pressed
  String? playingButtonId; // currently speaking / playing audio
  bool isSpeaking = false;
  bool inDebounce = false;
  String? outputBarText;
  List<Map<String, dynamic>> ttsVoices = [];

  Timer? _outputBarTimer;
  Timer? _debounceTimer;
  bool _disposed = false;

  bool get wholeScreenIsTarget =>
      touchTargetScreen &&
      buttons.length == 1 &&
      activationMode != ActivationMode.scan;

  // ────────────────────────────────────────────────────────────────
  // INIT
  // ────────────────────────────────────────────────────────────────
  Future<void> init() async {
    final p = _prefs ??= await SharedPreferences.getInstance();

    currentSlot = (p.getInt('activeSlot') ?? 0).clamp(0, slotCount - 1);
    slotNames = [
      for (var i = 0; i < slotCount; i++)
        p.getString('slotName_$i') ?? 'Slot ${i + 1}',
    ];
    await _loadGlobalSettings();
    await _loadState();
    await platform.initSpeech();

    isInitialized = true;
    notifyListeners();

    // Voices can take seconds to appear (or never do), so don't hold up the
    // app for them. Browsers in particular load them in the background.
    for (final delay in const [0, 800, 3000]) {
      await Future.delayed(Duration(milliseconds: delay));
      if (_disposed) return;
      await refreshVoices();
      if (ttsVoices.isNotEmpty) return;
    }
  }

  Future<void> refreshVoices() async {
    final found = await platform.getVoices();
    if (_disposed || found.isEmpty) return;
    ttsVoices = found;
    notifyListeners();
  }

  // ────────────────────────────────────────────────────────────────
  // PERSISTENCE
  // ────────────────────────────────────────────────────────────────

  /// Per-profile settings. App-wide ones are in [saveGlobalSettings].
  Map<String, dynamic> _toStateMap() => {
    'buttons': AppButton.encodeList(buttons),
    'layoutLandscape': layoutLandscape,
    'activationMode': activationMode.name,
    'labelPos': labelPos.name,
    'hapticsEnabled': hapticsEnabled,
    'audioCueEnabled': audioCueEnabled,
    'touchTargetScreen': touchTargetScreen,
    'debounceTime': debounceTime,
    'scanInterval': scanInterval,
    'scanColor': scanColor,
    'scanTick': scanTick,
    'scanAnnounce': scanAnnounce,
    'scanResetOnActivate': scanResetOnActivate,
    'scanClickToBegin': scanClickToBegin,
    'scanClickToRestart': scanClickToRestart,
    'scanStopButton': scanStopButton,
    'scanAltButton': scanAltButton,
    'scanAltButtonPhrase': scanAltButtonPhrase,
    'scanStopOnSelection': scanStopOnSelection,
    'scanConfirmTone': scanConfirmTone,
    'scanSubScan': scanSubScan,
    'switchKeys': jsonEncode(switchKeys),
    'scanConfirmKey': scanConfirmKey,
    'bgColorName': bgColorName,
    'editingBtnId': editingBtnId,
  };

  static T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.firstWhere((v) => v.name == name, orElse: () => fallback);

  /// Reads a number, forcing it into the range the settings sliders accept.
  static double _number(Object? v, double fallback, double min, double max) =>
      ((v as num?)?.toDouble() ?? fallback).clamp(min, max);

  /// Restores a profile. An empty map gives a brand-new one.
  void _fromStateMap(Map<String, dynamic> m) {
    try {
      buttons = AppButton.decodeList(m['buttons'] as String);
    } catch (_) {
      buttons = [];
    }
    if (buttons.isEmpty) buttons = [_defaultButton()];
    for (final b in buttons) {
      b.scale = b.scale.clamp(layout.kMinScale, layout.kMaxScale);
    }
    layoutLandscape = m['layoutLandscape'] as bool?;

    activationMode = _enum(
      ActivationMode.values,
      m['activationMode'],
      ActivationMode.press,
    );
    labelPos = _enum(LabelPosition.values, m['labelPos'], LabelPosition.on);
    hapticsEnabled = m['hapticsEnabled'] as bool? ?? true;
    audioCueEnabled = m['audioCueEnabled'] as bool? ?? true;
    touchTargetScreen = m['touchTargetScreen'] as bool? ?? false;
    debounceTime = _number(m['debounceTime'], 0, 0, 5);
    scanInterval = _number(m['scanInterval'], 2, 0.5, 5);
    scanColor = m['scanColor'] as String? ?? 'Yellow';
    scanTick = m['scanTick'] as bool? ?? true;
    scanAnnounce = m['scanAnnounce'] as bool? ?? true;
    scanResetOnActivate = m['scanResetOnActivate'] as bool? ?? true;
    scanClickToBegin = m['scanClickToBegin'] as bool? ?? true;
    scanClickToRestart = m['scanClickToRestart'] as bool? ?? true;
    scanStopButton = m['scanStopButton'] as bool? ?? false;
    scanAltButton = m['scanAltButton'] as bool? ?? false;
    scanAltButtonPhrase =
        m['scanAltButtonPhrase'] as String? ?? defaultAltPhrase;
    scanStopOnSelection = m['scanStopOnSelection'] as bool? ?? false;
    scanConfirmTone = m['scanConfirmTone'] as bool? ?? false;
    scanSubScan = m['scanSubScan'] as bool? ?? false;

    switchKeys = ['1', '2', '3', '4'];
    try {
      final saved = (jsonDecode(m['switchKeys'] as String) as List)
          .map((e) => '$e')
          .toList();
      switchKeys = List.generate(4, (i) => i < saved.length ? saved[i] : '');
    } catch (_) {}
    scanConfirmKey = m['scanConfirmKey'] as String? ?? ' ';
    bgColorName = m['bgColorName'] as String? ?? 'Very Dark';

    editingBtnId = m['editingBtnId'] as String?;
    if (!buttons.any((b) => b.id == editingBtnId)) {
      editingBtnId = buttons.first.id;
    }
    _enforceButtonCountRules();
  }

  /// Scanning needs several buttons; the whole-screen target needs exactly one.
  void _enforceButtonCountRules() {
    if (buttons.length > 1) {
      touchTargetScreen = false;
    } else if (activationMode == ActivationMode.scan) {
      activationMode = ActivationMode.press;
      stopScan();
    }
  }

  Future<void> _loadState() async {
    final p = _prefs!;
    Map<String, dynamic>? saved;
    try {
      saved =
          jsonDecode(p.getString('slot_${currentSlot}_state')!)
              as Map<String, dynamic>;
    } catch (_) {}
    // Before profiles existed, each setting had its own key of the same name.
    final legacy = saved == null && currentSlot == 0;
    _fromStateMap(
      saved ??
          {
            if (legacy)
              for (final k in p.getKeys())
                if (!k.contains('_')) k: p.get(k),
          },
    );
    if (legacy) await saveState();
    phraseRevision++;

    // Trust what is actually stored over the saved flags.
    final found = await platform.loadRecordings(currentSlot, p);
    if (found == null) return;
    for (final b in buttons) {
      for (var i = 0; i < b.hasAudio.length; i++) {
        b.hasAudio[i] = found.contains('${b.id}_$i');
      }
    }
  }

  Future<void> saveState() async {
    await _prefs?.setString(
      'slot_${currentSlot}_state',
      jsonEncode(_toStateMap()),
    );
  }

  Future<void> saveGlobalSettings() async {
    final p = _prefs;
    if (p == null) return;
    await p.setString('global_settingsKey', settingsKey);
    await p.setString('global_guardMode', guardMode.name);
    await p.setDouble('global_guardHoldSeconds', guardHoldSeconds);
    await p.setInt('global_guardTapCount', guardTapCount);
    await p.setBool('global_isFullscreen', isFullscreen);
    await p.setDouble('global_ttsRate', ttsRate);
    await p.setDouble('global_ttsVolume', ttsVolume);
    await p.setString('global_selectedVoiceURI', selectedVoiceURI);
    await p.setDouble('global_playbackGain', playbackGain);
  }

  Future<void> _loadGlobalSettings() async {
    final p = _prefs!;
    Object? Function(String) read = (k) => p.get('global_$k');
    // First launch since these became app-wide: take them from the first
    // profile, or from the even older one-key-per-setting format.
    final migrate = !p.containsKey('global_settingsKey');
    if (migrate) {
      read = p.get;
      try {
        final m = jsonDecode(p.getString('slot_0_state')!) as Map;
        read = (k) => m[k];
      } catch (_) {}
    }
    settingsKey = read('settingsKey') as String? ?? 'M';
    guardMode = _enum(GuardMode.values, read('guardMode'), GuardMode.hold);
    guardHoldSeconds = _number(read('guardHoldSeconds'), 3, 1, 10);
    guardTapCount = _number(read('guardTapCount'), 3, 2, 5).round();
    isFullscreen = read('isFullscreen') as bool? ?? false;
    ttsRate = _number(read('ttsRate'), 1, 0.25, 2);
    ttsVolume = _number(read('ttsVolume'), 0.5, 0, 1);
    selectedVoiceURI = read('selectedVoiceURI') as String? ?? '';
    playbackGain = _number(read('playbackGain'), 40, 1, 40);
    if (migrate) await saveGlobalSettings();
  }

  AppButton _defaultButton() =>
      AppButton(id: const Uuid().v4(), color: kColors[0], scale: 1.2);

  // ────────────────────────────────────────────────────────────────
  // PROFILES
  // ────────────────────────────────────────────────────────────────
  Future<void> switchToSlot(int newSlot) async {
    if (newSlot == currentSlot || newSlot < 0 || newSlot >= slotCount) return;
    await stopRecording(); // it belongs to the profile being left
    stopScan();
    _silence();
    _hideOutputBar();
    await _storageQueue;
    await saveState();

    currentSlot = newSlot;
    await _prefs!.setInt('activeSlot', newSlot);
    await _loadState();
    notifyListeners();
  }

  Future<void> setSlotName(int slot, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    slotNames[slot] = trimmed;
    notifyListeners();
    await _prefs!.setString('slotName_$slot', trimmed);
  }

  // ────────────────────────────────────────────────────────────────
  // BUTTON MANAGEMENT
  // ────────────────────────────────────────────────────────────────
  AppButton? _button(String? id) =>
      buttons.where((b) => b.id == id).firstOrNull;

  // File moves and deletions run one at a time, in order.
  Future<void> _storageQueue = Future.value();
  Future<void> _queueStorage(Future<void> Function() job) =>
      _storageQueue = _storageQueue.then((_) => job()).catchError((Object e) {
        debugPrint('Recording storage failed: $e');
      });

  void addButton() {
    if (buttons.length >= maxButtons) return;

    // Put it at the point furthest from every existing button.
    var best = const Offset(50, 50);
    var bestDistance = -1.0;
    for (double x = 10; x <= 90; x += 5) {
      for (double y = 10; y <= 90; y += 5) {
        final p = Offset(x, y);
        final d = buttons.map((b) => (b.position - p).distance).reduce(min);
        if (d > bestDistance) {
          bestDistance = d;
          best = p;
        }
      }
    }
    final used = buttons.map((b) => b.color.name).toSet();
    final btn = AppButton(
      id: const Uuid().v4(),
      color: kColors.firstWhere((c) => !used.contains(c.name)),
      position: best,
    );
    update(() {
      buttons.add(btn);
      editingBtnId = btn.id;
      _enforceButtonCountRules();
    });
  }

  Future<void> deleteButton(String id) async {
    if (_currentRecordingBtnId == id) await stopRecording();
    final btn = _button(id);
    if (btn == null) return;
    final slot = currentSlot;
    if (playingButtonId == id) _silence();
    update(() {
      buttons.remove(btn);
      if (buttons.isEmpty) buttons.add(_defaultButton());
      if (editingBtnId == id) editingBtnId = buttons.first.id;
      _enforceButtonCountRules();
    });
    await _queueStorage(() => _deleteRecordingsOf(btn, slot));
  }

  Future<void> _deleteRecordingsOf(AppButton btn, int slot) async {
    for (var i = 0; i < btn.phrases.length; i++) {
      if (btn.hasAudio[i]) await platform.deleteRecording(btn.id, i, slot);
    }
  }

  Future<void> resetToDefault() async {
    await stopRecording();
    final slot = currentSlot;
    _silence();
    stopScan();
    update(() {
      buttons = [_defaultButton()];
      editingBtnId = buttons.first.id;
      layoutLandscape = null;
      touchTargetScreen = false;
      _enforceButtonCountRules();
    });
    await _queueStorage(() => platform.clearRecordings(slot));
  }

  void updateButton(String id, void Function(AppButton) change) {
    final btn = _button(id);
    if (btn != null) update(() => change(btn));
  }

  void addPhrase(String id) {
    final btn = _button(id);
    if (btn == null || btn.phrases.length >= maxPhrases) return;
    update(() {
      btn.phrases.add('');
      btn.hasAudio.add(false);
    });
  }

  Future<void> removePhrase(String id, int idx) async {
    await stopRecording(); // it is stored by phrase number
    final btn = _button(id);
    if (btn == null || btn.phrases.length <= 1 || idx >= btn.phrases.length) {
      return;
    }
    final slot = currentSlot;
    final before = List.of(btn.hasAudio);
    _silence();
    update(() {
      btn.phrases.removeAt(idx);
      btn.hasAudio.removeAt(idx);
      if (btn.phraseIndex > idx || btn.phraseIndex >= btn.phrases.length) {
        btn.phraseIndex--;
      }
      phraseRevision++;
    });
    // Recordings are numbered by phrase, so later ones move up by one.
    await _queueStorage(() async {
      if (before[idx]) await platform.deleteRecording(id, idx, slot);
      for (var i = idx + 1; i < before.length; i++) {
        if (before[i]) await platform.moveRecording(id, i, i - 1, slot);
      }
    });
  }

  // ────────────────────────────────────────────────────────────────
  // ACTIVATION
  // ────────────────────────────────────────────────────────────────

  /// Activates a button in response to a touch or a mapped key.
  /// Returns false if it was ignored.
  bool activateButton(String btnId, {bool autoClearVisual = true}) {
    final btn = _button(btnId);
    if (btn == null || isPositioningMode || showSettings || inDebounce) {
      return false;
    }
    if (_isBlockedByPlayback(btn)) return false;
    _startDebounce();
    _fire(btn, autoClearVisual: autoClearVisual);
    return true;
  }

  bool _isBlockedByPlayback(AppButton btn) =>
      btn.blockWhilePlaying && isSpeaking && playingButtonId == btn.id;

  void _startDebounce() {
    if (debounceTime <= 0) return;
    inDebounce = true;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_seconds(debounceTime), () => inDebounce = false);
  }

  static Duration _seconds(double s) =>
      Duration(milliseconds: (s * 1000).round());

  /// Speaks the button's next phrase, with feedback. [phrase] forces one.
  void _fire(AppButton btn, {bool autoClearVisual = true, int? phrase}) {
    if (hapticsEnabled) platform.vibrateDevice();
    // In scan mode the confirmation tone, when on, is the audible feedback.
    if (audioCueEnabled &&
        !(activationMode == ActivationMode.scan && scanConfirmTone)) {
      platform.playTick();
    }

    if (autoClearVisual) {
      activeButtonId = btn.id;
      Future.delayed(const Duration(milliseconds: 200), () {
        if (_disposed || activeButtonId != btn.id) return;
        activeButtonId = null;
        notifyListeners();
      });
    }

    final slots = btn.filledSlots;
    if (slots.isEmpty) {
      _silence();
      showOutputBar('No message yet — add one in Settings');
      return;
    }
    // Skip empty phrases, wherever in the list they are.
    final start = phrase ?? btn.phraseIndex;
    final idx = slots.firstWhere((s) => s >= start, orElse: () => slots.first);
    btn.phraseIndex = slots.firstWhere(
      (s) => s > idx,
      orElse: () => slots.first,
    );
    if (slots.length > 1) saveState();

    _playPhrase(btn, idx, btn.id);
  }

  /// Plays phrase [idx] of [btn] and shows its caption. The button label is
  /// never used as the caption.
  void _playPhrase(AppButton btn, int idx, String playingId) {
    final text = btn.phrases[idx].trim();
    if (btn.hasAudio[idx]) {
      _output(playingId, (done) {
        platform.playRecording(btn.id, idx, currentSlot, playbackGain, done);
      });
      // Without a caption the output bar shows a waveform instead.
      text.isEmpty ? _hideOutputBar() : showOutputBar(text);
    } else {
      _speak(text, playingId);
      showOutputBar(text);
    }
  }

  // ── Sound output — one thing at a time ───────────────────────────
  int _outputId = 0;

  /// Stops whatever is playing and starts something new. Only the newest
  /// output may report completion, so late callbacks are harmless.
  void _output(String playingId, void Function(VoidCallback done) start) {
    _silence();
    final id = ++_outputId;
    isSpeaking = true;
    playingButtonId = playingId;
    start(() {
      if (_disposed || id != _outputId || !isSpeaking) return;
      isSpeaking = false;
      playingButtonId = null;
      _onOutputComplete();
      notifyListeners();
    });
    notifyListeners();
  }

  void _speak(String text, String playingId) {
    if (text.isEmpty) return;
    _output(playingId, (done) {
      platform.ttsSpeak(text, ttsRate, ttsVolume, selectedVoiceURI, done);
    });
  }

  void _silence() {
    _outputId++;
    platform.ttsStop();
    platform.stopPlayback();
    isSpeaking = false;
    playingButtonId = null;
  }

  void setFullscreen(bool v) {
    updateGlobal(() => isFullscreen = v);
    // While Settings is open a browser would block typing in fullscreen, so
    // there it is applied on the way out.
    if (!kIsWeb) applyFullscreen();
  }

  void applyFullscreen() => platform.setFullscreenMode(isFullscreen);

  void applyThemeColor() {
    final rgb = backgroundColor.toARGB32() & 0xFFFFFF;
    platform.setThemeColor('#${rgb.toRadixString(16).padLeft(6, '0')}');
  }

  // ── Previews in Settings ─────────────────────────────────────────
  static const _previewId = '__preview__';

  void playPreview(String btnId, int idx) => _output(_previewId, (done) {
    platform.playRecording(btnId, idx, currentSlot, playbackGain, done);
  });

  void previewPhraseText(String text) => _speak(text.trim(), _previewId);

  // ────────────────────────────────────────────────────────────────
  // RECORDING
  // ────────────────────────────────────────────────────────────────
  AudioRecorder? _recorder;
  bool isRecording = false;
  bool _recorderBusy = false; // starting or stopping
  String? _currentRecordingBtnId;
  int? _currentRecordingIdx;
  DateTime? recordingStarted;

  bool isRecordingPhrase(String btnId, int idx) =>
      isRecording &&
      _currentRecordingBtnId == btnId &&
      _currentRecordingIdx == idx;

  Future<void> toggleRecording(String btnId, int idx) async {
    if (_recorderBusy) return;
    if (isRecording) return stopRecording();
    _recorderBusy = true;
    _silence();
    notifyListeners();
    try {
      await platform.prepareRecording();
      final recorder = _recorder ??= platform.createRecorder();
      if (!await recorder.hasPermission()) {
        _notices.add(
          'Microphone access is off. Allow it for TapDeck in your '
          'device settings to record.',
        );
        await platform.finishRecording();
        return;
      }
      await recorder.start(
        await platform.recordingConfig(recorder),
        path: await platform.newRecordingPath(),
      );
      // The web recorder swallows errors, such as a microphone that is in use.
      if (kIsWeb && !await recorder.isRecording()) {
        throw StateError('the browser did not start recording');
      }
      // Settings may have been closed while the permission prompt was up.
      if (!showSettings) {
        await recorder.cancel();
        await platform.finishRecording();
        return;
      }
      _currentRecordingBtnId = btnId;
      _currentRecordingIdx = idx;
      recordingStarted = DateTime.now();
      isRecording = true;
    } catch (e) {
      debugPrint('Recording failed: $e');
      _notices.add(
        'Could not start recording. Is another app using the '
        'microphone?',
      );
      await platform.finishRecording();
    } finally {
      _recorderBusy = false;
      notifyListeners();
    }
  }

  Future<void> stopRecording() async {
    if (!isRecording || _recorderBusy) return;
    _recorderBusy = true;
    final btn = _button(_currentRecordingBtnId);
    final idx = _currentRecordingIdx!;
    try {
      final source = await _recorder!.stop();
      if (source == null) {
        _notices.add('Nothing was recorded. Please try again.');
      } else if (btn != null && idx < btn.phrases.length) {
        if (await platform.saveRecording(source, btn.id, idx, currentSlot)) {
          btn.hasAudio[idx] = true;
          await saveState();
        } else {
          _notices.add('That recording could not be saved.');
        }
      }
    } catch (e) {
      debugPrint('Stopping the recording failed: $e');
      _notices.add('That recording could not be saved.');
    } finally {
      isRecording = false;
      _recorderBusy = false;
      _currentRecordingBtnId = null;
      _currentRecordingIdx = null;
      recordingStarted = null;
      await platform.finishRecording();
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> deleteRecording(String btnId, int idx) async {
    _silence();
    final slot = currentSlot;
    updateButton(btnId, (b) => b.hasAudio[idx] = false);
    await _queueStorage(() => platform.deleteRecording(btnId, idx, slot));
  }

  /// Bytes used by this profile's recordings.
  Future<int> recordingsSize() async {
    await _storageQueue;
    return platform.recordingsSize(currentSlot);
  }

  /// Deletes every recording in this profile.
  Future<void> clearAllAudio() async {
    await stopRecording();
    _silence();
    final slot = currentSlot;
    update(() {
      for (final b in buttons) {
        b.hasAudio.fillRange(0, b.hasAudio.length, false);
      }
    });
    await _queueStorage(() => platform.clearRecordings(slot));
    notifyListeners();
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes bytes';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  // ────────────────────────────────────────────────────────────────
  // OUTPUT BAR
  // ────────────────────────────────────────────────────────────────

  /// Control and invisible characters that some fonts draw as boxes. Zero-width
  /// joiners stay: emoji and several scripts need them.
  static final _badChars = RegExp(
    r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F\u00AD\u200B\u2028\u2029\uFEFF\uFFFD-\uFFFF]',
  );

  void showOutputBar(String text) {
    final clean = text.replaceAll(_badChars, '').trim();
    outputBarText = clean.isEmpty ? null : clean;
    _armOutputBarTimer(6);
    notifyListeners();
  }

  void _armOutputBarTimer(double seconds) {
    _outputBarTimer?.cancel();
    _outputBarTimer = Timer(_seconds(seconds), () {
      if (isSpeaking) return; // stays up until the speech ends
      outputBarText = null;
      notifyListeners();
    });
  }

  void _hideOutputBar() {
    _outputBarTimer?.cancel();
    outputBarText = null;
    notifyListeners();
  }

  void _onOutputComplete() {
    if (outputBarText != null && !(_outputBarTimer?.isActive ?? false)) {
      _armOutputBarTimer(1.5);
    }
    if (!_scanWaitingForAudio || !_scanCanRun) return;
    _scanWaitingForAudio = false;
    _scheduleTick();
  }

  // ────────────────────────────────────────────────────────────────
  // SCANNING
  //
  // One timer drives both the main scan (over buttons) and the sub-scan (over
  // one button's phrases). It never runs while something is being spoken: the
  // next step is scheduled when the speech finishes.
  // ────────────────────────────────────────────────────────────────
  Timer? _scanTimer;
  int scanIdx = -1; // -1 = stopped
  bool _scanPaused = false;
  bool _scanWaitingForAudio = false;
  bool _scanConfirming = false; // confirmation tone is playing
  String? _scanConfirmedBtnId;
  int _scanAltActivateCount = 0;
  String? _subScanBtnId;
  int _subScanPhraseIdx = 0;
  List<int> _subScanSlots = [];

  /// Waiting for the first switch press.
  bool get scanPaused => _scanPaused;
  bool get inSubScan => _subScanBtnId != null;
  String? get subScanBtnId => _subScanBtnId;
  int get subScanPhraseIdx => _subScanPhraseIdx;
  List<int> get subScanValidSlots => List.unmodifiable(_subScanSlots);
  String? get scanConfirmedBtnId => _scanConfirmedBtnId;
  int get scanAltActivateCount => _scanAltActivateCount;

  int get _altSlot => buttons.length;
  int get _stopSlot => buttons.length + (scanAltButton ? 1 : 0);
  int get _scanTotal => _stopSlot + (scanStopButton ? 1 : 0);
  bool get scanStopHighlighted => scanStopButton && scanIdx == _stopSlot;
  bool get scanAltHighlighted => scanAltButton && scanIdx == _altSlot;

  String get altPhrase => scanAltButtonPhrase.trim().isEmpty
      ? defaultAltPhrase
      : scanAltButtonPhrase.trim();

  bool get _scanCanRun =>
      activationMode == ActivationMode.scan &&
      !_scanPaused &&
      !showSettings &&
      !isPositioningMode &&
      scanIdx >= 0;

  /// Starts scanning from the first button, or waits for the first switch
  /// press when "Click to Begin" is on. Does nothing outside scan mode.
  void startScan() {
    stopScan();
    if (activationMode != ActivationMode.scan ||
        showSettings ||
        isPositioningMode) {
      return;
    }
    if (scanClickToBegin) {
      scanIdx = 0;
      _scanPaused = true;
      notifyListeners();
    } else {
      _beginScan();
    }
  }

  void _beginScan() {
    _scanPaused = false;
    scanIdx = 0;
    _announceScanTarget();
    _scheduleTick();
    notifyListeners();
  }

  void stopScan() {
    _scanTimer?.cancel();
    _scanTimer = null;
    _scanPaused = false;
    _scanWaitingForAudio = false;
    scanIdx = -1;
    _exitSubScan();
  }

  void _exitSubScan() {
    _subScanBtnId = null;
    _subScanPhraseIdx = 0;
    _subScanSlots = [];
  }

  void _scheduleTick() {
    _scanTimer?.cancel();
    _scanTimer = null;
    _scanWaitingForAudio = isSpeaking;
    if (!isSpeaking) _scanTimer = Timer(_seconds(scanInterval), _onTick);
  }

  void _onTick() {
    _scanTimer = null;
    if (!_scanCanRun) return;
    if (inSubScan) {
      _subScanPhraseIdx = (_subScanPhraseIdx + 1) % _subScanSlots.length;
    } else {
      scanIdx = (scanIdx + 1) % _scanTotal;
    }
    if (scanTick) platform.playTick();
    inSubScan ? _announceSubPhrase() : _announceScanTarget();
    _scheduleTick();
    notifyListeners();
  }

  void _announceScanTarget() {
    final String text;
    if (scanStopHighlighted) {
      text = 'Stop';
    } else if (scanAltHighlighted) {
      text = altPhrase;
    } else {
      text = buttons[scanIdx].label.trim();
    }
    // The "scan:" prefix keeps this from counting as the button's own message.
    if (scanAnnounce && !isSpeaking) _speak(text, 'scan:$scanIdx');
    showOutputBar(text);
  }

  void _announceSubPhrase() {
    final btn = _button(_subScanBtnId);
    if (btn == null) return;
    _playPhrase(btn, _subScanSlots[_subScanPhraseIdx], 'scan:${btn.id}');
  }

  /// The switch was pressed (or the screen tapped) in scan mode.
  Future<void> activateScanTarget() async {
    if (activationMode != ActivationMode.scan ||
        showSettings ||
        isPositioningMode ||
        inDebounce ||
        _scanConfirming) {
      return;
    }

    if (_scanPaused || scanIdx < 0) {
      if (!_scanPaused && !scanClickToRestart) return;
      _startDebounce();
      platform.playScanStartSound();
      _beginScan();
      return;
    }

    if (scanStopHighlighted) {
      _startDebounce();
      _speak('Stop', 'scan_stop_btn');
      stopScan();
      notifyListeners();
      return;
    }

    if (scanAltHighlighted) {
      _startDebounce();
      _scanAltActivateCount++;
      _speak(altPhrase, 'scan_alt_btn');
      showOutputBar(altPhrase);
      _continueAfterSelection();
      return;
    }

    final btn = _button(_subScanBtnId) ?? buttons[scanIdx];
    if (_isBlockedByPlayback(btn)) return;
    _startDebounce();

    // First press of a sub-scan: move on to choosing one of the phrases.
    if (scanSubScan && !inSubScan && btn.filledSlots.length > 1) {
      _silence();
      _subScanBtnId = btn.id;
      _subScanPhraseIdx = 0;
      _subScanSlots = btn.filledSlots;
      _announceSubPhrase();
      _scheduleTick();
      notifyListeners();
      return;
    }

    final phrase = inSubScan ? _subScanSlots[_subScanPhraseIdx] : null;
    _scanTimer?.cancel();
    _scanTimer = null;
    _exitSubScan();
    if (scanConfirmTone) {
      _silence();
      _scanConfirming = true;
      notifyListeners();
      await platform.playConfirmTone();
      _scanConfirming = false;
      // Settings may have opened, or the app closed, during the tone.
      if (_disposed || !_scanCanRun) return;
    }
    _fire(btn, phrase: phrase);
    _flashScanConfirm(btn.id);
    if (scanStopOnSelection) {
      stopScan();
      notifyListeners();
    } else {
      _continueAfterSelection();
    }
  }

  void _continueAfterSelection() {
    // With "Reset Countdown" off, a countdown that is still running is kept.
    if (scanResetOnActivate || _scanTimer == null) _scheduleTick();
    notifyListeners();
  }

  void _flashScanConfirm(String btnId) {
    _scanConfirmedBtnId = btnId;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 650), () {
      if (_disposed || _scanConfirmedBtnId != btnId) return;
      _scanConfirmedBtnId = null;
      notifyListeners();
    });
  }

  // ────────────────────────────────────────────────────────────────
  // LAYOUT MODE
  // ────────────────────────────────────────────────────────────────
  Map<String, (Offset, double)> _layoutBefore = {};
  bool? _landscapeBefore;

  void startPositioning() {
    stopScan();
    _silence();
    _hideOutputBar();
    isPositioningMode = true;
    _layoutBefore = {for (final b in buttons) b.id: (b.position, b.scale)};
    _landscapeBefore = layoutLandscape;
    notifyListeners();
  }

  void finishPositioning() {
    isPositioningMode = false;
    saveState();
    startScan();
    notifyListeners();
  }

  /// Puts buttons back where they were when layout mode was opened.
  void undoPositioning() => update(() {
    for (final b in buttons) {
      if (_layoutBefore[b.id] case (final position, final scale)) {
        b.position = position;
        b.scale = scale;
      }
    }
    layoutLandscape = _landscapeBefore;
  });

  void arrangeGrid(Size canvas) => update(() {
    layout.arrangeButtons(
      buttons,
      canvas,
      labelsUnder: labelPos == LabelPosition.under,
    );
    layoutLandscape = layout.isLandscape(canvas);
  });

  // ────────────────────────────────────────────────────────────────
  // SCREENS & APP LIFECYCLE
  // ────────────────────────────────────────────────────────────────
  void openSettings() {
    stopScan();
    _silence();
    _hideOutputBar();
    activeButtonId = null;
    showSettings = true;
    if (kIsWeb) platform.setFullscreenMode(false);
    notifyListeners();
  }

  void closeSettings() {
    if (!showSettings) return;
    stopRecording();
    _silence();
    showSettings = false;
    applyFullscreen();
    saveState();
    if (!isPositioningMode) startScan();
    notifyListeners();
  }

  /// Nobody can see or stop the app in the background, so go quiet.
  void onAppHidden() {
    stopRecording();
    stopScan();
    _silence();
    activeButtonId = null;
    notifyListeners();
  }

  void onAppResumed() {
    if (showSettings) return;
    applyFullscreen();
    startScan();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _scanTimer?.cancel();
    _debounceTimer?.cancel();
    _outputBarTimer?.cancel();
    _silence();
    _recorder?.dispose();
    _notices.close();
    super.dispose();
  }
}
