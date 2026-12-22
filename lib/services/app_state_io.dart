// Native (Android / iOS / desktop) implementation of the platform interface
// used by AppState. app_state_web.dart implements the same functions for the
// browser — keep the two in step.

import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';

import 'audio_tools.dart';

// ─────────────────────────────────────────────────────────────────────────
// Display
// ─────────────────────────────────────────────────────────────────────────

bool get supportsFullscreen => Platform.isAndroid || Platform.isIOS;

void setFullscreenMode(bool value) {
  SystemChrome.setEnabledSystemUIMode(
    value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
  );
}

/// Only the browser needs telling about the page colour.
void setThemeColor(String hex) {}

// ─────────────────────────────────────────────────────────────────────────
// Haptics
// ─────────────────────────────────────────────────────────────────────────

bool get supportsHaptics => Platform.isAndroid || Platform.isIOS;

Future<void> vibrateDevice() async {
  try {
    // Android's HapticFeedback is silent when "touch feedback" is off in the
    // system settings, so drive the vibrator directly there.
    if (Platform.isAndroid && await Vibration.hasVibrator()) {
      await Vibration.vibrate(duration: 40);
      return;
    }
    await HapticFeedback.mediumImpact();
  } catch (_) {}
}

// ─────────────────────────────────────────────────────────────────────────
// Audio session
// ─────────────────────────────────────────────────────────────────────────

AudioContext _audioContext(AndroidAudioFocus focus) => AudioContext(
  android: AudioContextAndroid(audioFocus: focus),
  // `playback` keeps the app audible when the iPhone's silent switch is on.
  iOS: AudioContextIOS(
    category: AVAudioSessionCategory.playback,
    options: const {AVAudioSessionOptions.mixWithOthers},
  ),
);

/// Recording switches the iOS session to playAndRecord; put it back.
Future<void> _restorePlaybackSession() async {
  if (!Platform.isIOS) return;
  try {
    await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
      IosTextToSpeechAudioCategoryOptions.mixWithOthers,
    ]);
  } catch (_) {}
}

// ─────────────────────────────────────────────────────────────────────────
// Text to speech
// ─────────────────────────────────────────────────────────────────────────

final FlutterTts _tts = FlutterTts();
void Function()? _ttsDone;
Timer? _ttsWatchdog;
int _ttsRequest = 0;
String _appliedVoice = '';
List<Map<String, dynamic>> _voices = [];

Future<void> initSpeech() async {
  _tts.setCompletionHandler(_finishSpeech);
  _tts.setErrorHandler((_) => _finishSpeech());
  try {
    if (Platform.isIOS) {
      await _tts.setSharedInstance(true);
      await _tts.autoStopSharedSession(false);
      await _restorePlaybackSession();
    }
  } catch (_) {}
}

void _finishSpeech() {
  _ttsWatchdog?.cancel();
  final done = _ttsDone;
  _ttsDone = null;
  done?.call();
}

/// Converts the app's "1.0 = normal" speed to flutter_tts's scale, where 0.5
/// is normal on every platform.
double nativeSpeechRate(double rate, {required bool apple}) {
  // Apple's scale is steep above normal: 0.62 is already about twice as fast.
  if (apple && rate > 1) return 0.5 + (rate - 1) * 0.12;
  return rate * 0.5;
}

void ttsSpeak(
  String text,
  double rate,
  double volume,
  String voiceId,
  void Function() onComplete,
) {
  final request = ++_ttsRequest;
  _ttsDone = onComplete;
  // If the engine is missing or drops the request no callback ever arrives;
  // without this the scanner would wait for it forever.
  _ttsWatchdog?.cancel();
  _ttsWatchdog = Timer(
    Duration(milliseconds: 6000 + (text.length * 130 / rate).round()),
    () {
      if (request == _ttsRequest) _finishSpeech();
    },
  );
  () async {
    try {
      await _tts.stop();
      await _applyVoice(voiceId);
      await _tts.setSpeechRate(
        nativeSpeechRate(rate, apple: Platform.isIOS || Platform.isMacOS),
      );
      await _tts.setVolume(volume);
      if (request != _ttsRequest) return; // superseded while waiting
      await _tts.speak(text);
    } catch (_) {
      if (request == _ttsRequest) _finishSpeech();
    }
  }();
}

Future<void> _applyVoice(String voiceId) async {
  if (voiceId == _appliedVoice) return;
  if (voiceId.isEmpty) {
    await _tts.clearVoice();
  } else {
    if (_voices.isEmpty) await getVoices();
    // Older versions stored the voice name rather than its identifier.
    final match = _voices
        .where((v) => v['uri'] == voiceId || v['name'] == voiceId)
        .firstOrNull;
    if (match == null) return;
    await _tts.setVoice({
      'name': match['name'] as String,
      'locale': match['lang'] as String,
      if (match['identifier'] != null)
        'identifier': match['identifier'] as String,
    });
  }
  _appliedVoice = voiceId;
}

void ttsStop() {
  _ttsRequest++;
  _ttsDone = null;
  _ttsWatchdog?.cancel();
  _tts.stop().catchError((_) => null);
}

Future<List<Map<String, dynamic>>> getVoices() async {
  try {
    final raw = await _tts.getVoices.timeout(const Duration(seconds: 10));
    _voices = [
      for (final v in (raw as List? ?? const []))
        if (v is Map && v['name'] != null)
          {
            'name': '${v['name']}',
            'lang': '${v['locale'] ?? ''}',
            'uri': '${v['identifier'] ?? v['name']}',
            if (v['identifier'] != null) 'identifier': '${v['identifier']}',
          },
    ];
  } catch (_) {}
  return _voices;
}

// ─────────────────────────────────────────────────────────────────────────
// Interface sounds
// ─────────────────────────────────────────────────────────────────────────

final Map<String, Future<AudioPlayer>> _tonePlayers = {};

Future<AudioPlayer> _loadTone(String name, List<Note> notes) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/td_tone_$name.wav');
  await file.writeAsBytes(toneWav(notes), flush: true);
  final player = AudioPlayer()..positionUpdater = null; // not needed
  // Never take audio focus: a tick must not interrupt speech.
  await player.setAudioContext(_audioContext(AndroidAudioFocus.none));
  await player.setReleaseMode(ReleaseMode.stop);
  await player.setSource(DeviceFileSource(file.path));
  return player;
}

Future<void> _playTone(String name, List<Note> notes) async {
  try {
    final player = await (_tonePlayers[name] ??= _loadTone(name, notes));
    await player.stop();
    await player.resume();
  } catch (_) {
    _tonePlayers.remove(name);
  }
}

void playTick() => _playTone('tick', kTickNotes);
void playScanStartSound() => _playTone('start', kStartNotes);

/// Resolves once the tone has finished sounding.
Future<void> playConfirmTone() async {
  playScanStartSound();
  await Future.delayed(const Duration(milliseconds: 310));
}

// ─────────────────────────────────────────────────────────────────────────
// Recordings
//
// Stored as DOCS/td_audio_[sSLOT_]BUTTON_PHRASE.wav. Versions
// up to 1.1 wrote .m4a, which still plays (without the volume boost).
// ─────────────────────────────────────────────────────────────────────────

AudioRecorder createRecorder() => AudioRecorder();

Future<RecordConfig> recordingConfig(AudioRecorder recorder) async =>
    const RecordConfig(
      encoder: AudioEncoder.wav,
      sampleRate: 44100,
      numChannels: 1,
    );

Future<void> prepareRecording() async {}
Future<void> finishRecording() => _restorePlaybackSession();

String _prefix(int slot) => slot == 0 ? 'td_audio_' : 'td_audio_s${slot}_';

Future<String> _basePath(String btnId, int idx, int slot) async {
  final dir = await getApplicationDocumentsDirectory();
  return '${dir.path}/${_prefix(slot)}${btnId}_$idx';
}

/// Records to a scratch file so a failed attempt never damages an existing one.
Future<String> newRecordingPath() async =>
    '${(await getTemporaryDirectory()).path}/td_recording.wav';

/// Stores a finished recording. Returns false if it could not be saved.
Future<bool> saveRecording(
  String source,
  String btnId,
  int idx,
  int slot,
) async {
  try {
    final file = File(source);
    if (await file.length() <= 44) return false; // header only: no sound
    await deleteRecording(btnId, idx, slot);
    await file.copy('${await _basePath(btnId, idx, slot)}.wav');
    await file.delete();
    return true;
  } catch (_) {
    return false;
  }
}

Future<File?> _findRecording(String btnId, int idx, int slot) async {
  final base = await _basePath(btnId, idx, slot);
  for (final ext in const ['wav', 'm4a']) {
    final file = File('$base.$ext');
    if (await file.exists()) return file;
  }
  return null;
}

Future<void> deleteRecording(String btnId, int idx, int slot) async {
  final base = await _basePath(btnId, idx, slot);
  for (final ext in const ['wav', 'm4a']) {
    final file = File('$base.$ext');
    if (await file.exists()) await file.delete();
  }
}

Future<void> moveRecording(String btnId, int from, int to, int slot) async {
  await deleteRecording(btnId, to, slot);
  final file = await _findRecording(btnId, from, slot);
  if (file == null) return;
  final ext = file.path.split('.').last;
  await file.rename('${await _basePath(btnId, to, slot)}.$ext');
}

Future<List<File>> _recordingFiles(int slot) async {
  final dir = await getApplicationDocumentsDirectory();
  final otherSlot = RegExp(r'^td_audio_s\d_');
  return [
    await for (final f in dir.list())
      if (f is File)
        if (f.uri.pathSegments.last case final name
            when name.startsWith(_prefix(slot)) &&
                (slot != 0 || !otherSlot.hasMatch(name)))
          f,
  ];
}

/// Keys (`<buttonId>_<phrase>`) of every recording saved for [slot], or null
/// if storage could not be read.
Future<Set<String>?> loadRecordings(int slot, SharedPreferences prefs) async {
  try {
    return {
      for (final f in await _recordingFiles(slot))
        f.uri.pathSegments.last
            .substring(_prefix(slot).length)
            .replaceFirst(RegExp(r'\.\w+$'), ''),
    };
  } catch (_) {
    return null;
  }
}

Future<int> recordingsSize(int slot) async {
  try {
    var total = 0;
    for (final f in await _recordingFiles(slot)) {
      total += await f.length();
    }
    return total;
  } catch (_) {
    return 0;
  }
}

Future<void> clearRecordings(int slot) async {
  for (final f in await _recordingFiles(slot)) {
    await f.delete();
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Playback
// ─────────────────────────────────────────────────────────────────────────

Future<AudioPlayer>? _playerFuture;
void Function()? _playbackDone;
int _playbackRequest = 0;

Future<AudioPlayer> _createPlayer() async {
  final player = AudioPlayer()..positionUpdater = null; // not needed
  await player.setAudioContext(
    _audioContext(AndroidAudioFocus.gainTransientMayDuck),
  );
  player.onPlayerComplete.listen((_) => _finishPlayback());
  return player;
}

void _finishPlayback() {
  final done = _playbackDone;
  _playbackDone = null;
  done?.call();
}

void playRecording(
  String btnId,
  int idx,
  int slot,
  double gain,
  void Function() onComplete,
) {
  final request = ++_playbackRequest;
  _playbackDone = onComplete;
  () async {
    try {
      final file = await _findRecording(btnId, idx, slot);
      if (file == null) throw const FileSystemException('missing recording');
      final path = await _boostedPath(file, gain);
      final player = await (_playerFuture ??= _createPlayer());
      if (request != _playbackRequest) return;
      await player.play(DeviceFileSource(path));
      if (request != _playbackRequest) await player.stop();
    } catch (_) {
      if (request == _playbackRequest) _finishPlayback();
    }
  }();
}

void stopPlayback() {
  _playbackRequest++;
  _playbackDone = null;
  _playerFuture?.then((p) => p.stop()).catchError((_) {});
}

/// Path of a boosted copy of [file], cached until the recording or the boost
/// changes.
Future<String> _boostedPath(File file, double gain) async {
  if (gain <= 1 || !file.path.endsWith('.wav')) return file.path;
  final name = file.uri.pathSegments.last.replaceFirst('.wav', '');
  final modified = (await file.lastModified()).millisecondsSinceEpoch;
  final dir = Directory('${(await getTemporaryDirectory()).path}/td_boosted');
  await dir.create(recursive: true);
  final cached = File(
    '${dir.path}/$name.$modified.${gain.toStringAsFixed(1)}.wav',
  );
  if (await cached.exists()) return cached.path;

  final boosted = await compute(_boostInIsolate, (
    await file.readAsBytes(),
    gain,
  ));
  if (boosted == null) return file.path;
  await for (final old in dir.list()) {
    if (old is File && old.uri.pathSegments.last.startsWith('$name.')) {
      await old.delete();
    }
  }
  await cached.writeAsBytes(boosted, flush: true);
  return cached.path;
}

Uint8List? _boostInIsolate((Uint8List, double) job) => boostWav(job.$1, job.$2);
