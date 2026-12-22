// Browser implementation of the platform interface used by AppState.
// app_state_io.dart implements the same functions for native — keep the two
// in step.
//
// The JS side (window.tdTTS, tdAudio, tdStore, …) lives in web/index.html.

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Calls window.[object].[method], returning null if either is missing.
JSAny? _call(String object, String method, [List<JSAny?> args = const []]) {
  try {
    final target = globalContext[object];
    if (target == null) return null;
    return (target as JSObject).callMethodVarArgs(method.toJS, args);
  } catch (_) {
    return null;
  }
}

Future<T?> _await<T extends JSAny?>(JSAny? promise) async {
  if (promise == null) return null;
  try {
    return await (promise as JSPromise<T>).toDart;
  } catch (_) {
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Display
// ─────────────────────────────────────────────────────────────────────────

/// False on iPhone, where Safari has no Fullscreen API for pages.
bool get supportsFullscreen {
  final enabled = _call('tdScreen', 'canFullscreen');
  return enabled != null && (enabled as JSBoolean).toDart;
}

void setFullscreenMode(bool value) =>
    _call('tdScreen', 'setFullscreen', [value.toJS]);

/// Keeps the browser / PWA status bar the same colour as the app.
void setThemeColor(String hex) =>
    _call('tdScreen', 'setThemeColor', [hex.toJS]);

// ─────────────────────────────────────────────────────────────────────────
// Haptics — Android Chrome only; iOS Safari has no vibration API
// ─────────────────────────────────────────────────────────────────────────

bool get supportsHaptics {
  try {
    return (globalContext['navigator'] as JSObject).has('vibrate');
  } catch (_) {
    return false;
  }
}

Future<void> vibrateDevice() async => _call('navigator', 'vibrate', [40.toJS]);

// ─────────────────────────────────────────────────────────────────────────
// Text to speech
// ─────────────────────────────────────────────────────────────────────────

void Function()? _ttsDone;
void Function()? _playbackDone;

/// Registers the JS → Dart completion callbacks.
Future<void> initSpeech() async {
  globalContext['tdTTSDone'] = () {
    final done = _ttsDone;
    _ttsDone = null;
    done?.call();
  }.toJS;
  globalContext['tdAudioDone'] = () {
    final done = _playbackDone;
    _playbackDone = null;
    done?.call();
  }.toJS;
}

void ttsSpeak(
  String text,
  double rate,
  double volume,
  String voiceId,
  void Function() onComplete,
) {
  if (globalContext['tdTTS'] == null) {
    onComplete();
    return;
  }
  _ttsDone = onComplete;
  _call('tdTTS', 'speak', [text.toJS, rate.toJS, volume.toJS, voiceId.toJS]);
}

void ttsStop() {
  // Leave the silent iOS warm-up utterance alone when nothing real is playing.
  if (_ttsDone == null) return;
  _ttsDone = null;
  _call('tdTTS', 'stop');
}

Future<List<Map<String, dynamic>>> getVoices() async {
  try {
    final json = _call('tdTTS', 'getVoices');
    if (json == null) return [];
    return (jsonDecode((json as JSString).toDart) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  } catch (_) {
    return [];
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Interface sounds
// ─────────────────────────────────────────────────────────────────────────

void playTick() => _call('tdTick', 'tick');
void playScanStartSound() => _call('tdTick', 'start');

/// Resolves once the tone has finished sounding.
Future<void> playConfirmTone() async {
  playScanStartSound();
  await Future.delayed(const Duration(milliseconds: 310));
}

// ─────────────────────────────────────────────────────────────────────────
// Recordings
//
// Audio is kept in IndexedDB (via tdStore). Versions up to 1.1 kept it as
// base64 in localStorage, whose ~5 MB limit is only a few minutes of sound;
// loadRecordings moves those over. [_urls] maps '<buttonId>_<phrase>' to a blob
// URL so playback can start synchronously, which iOS Safari requires.
// ─────────────────────────────────────────────────────────────────────────

final Map<String, String> _urls = {};

String _storeKey(String btnId, int idx, int slot) => '$slot/${btnId}_$idx';

AudioRecorder createRecorder() => AudioRecorder();

Future<RecordConfig> recordingConfig(AudioRecorder recorder) async {
  // Safari records AAC; some Chromium builds and Firefox only offer Opus.
  var encoder = AudioEncoder.wav;
  for (final candidate in const [AudioEncoder.aacLc, AudioEncoder.opus]) {
    if (await recorder.isEncoderSupported(candidate)) {
      encoder = candidate;
      break;
    }
  }
  return RecordConfig(encoder: encoder, bitRate: 96000, numChannels: 1);
}

/// Frees the iOS audio session for the microphone. The delay lets speech that
/// was just cancelled finish releasing it.
Future<void> prepareRecording() async {
  _call('tdRecord', 'prepare');
  await Future.delayed(const Duration(milliseconds: 150));
}

Future<void> finishRecording() async => _call('tdRecord', 'cleanup');

/// The browser recorder returns a blob URL and ignores the path.
Future<String> newRecordingPath() async => '';

/// Stores a finished recording. Returns false if it could not be saved; it
/// still plays until the page is closed.
Future<bool> saveRecording(
  String source,
  String btnId,
  int idx,
  int slot,
) async {
  _urls['${btnId}_$idx'] = source;
  final ok = await _await<JSBoolean>(
    _call('tdStore', 'put', [_storeKey(btnId, idx, slot).toJS, source.toJS]),
  );
  return ok?.toDart ?? false;
}

Future<void> deleteRecording(String btnId, int idx, int slot) async {
  _urls.remove('${btnId}_$idx');
  await _await(_call('tdStore', 'remove', [_storeKey(btnId, idx, slot).toJS]));
}

Future<void> moveRecording(String btnId, int from, int to, int slot) async {
  final url = _urls.remove('${btnId}_$from');
  if (url == null) {
    _urls.remove('${btnId}_$to');
  } else {
    _urls['${btnId}_$to'] = url;
  }
  await _await(
    _call('tdStore', 'move', [
      _storeKey(btnId, from, slot).toJS,
      _storeKey(btnId, to, slot).toJS,
    ]),
  );
}

/// Keys of every recording saved for [slot], or null if storage could not be
/// read.
Future<Set<String>?> loadRecordings(int slot, SharedPreferences prefs) async {
  _urls.clear();

  final legacyPrefix = 'slot_${slot}_audio_';
  final legacy = prefs
      .getKeys()
      .where((k) => k.startsWith(legacyPrefix))
      .toList();
  for (final key in legacy) {
    final id = key.substring(legacyPrefix.length);
    final data = prefs.getString(key);
    final url = data == null
        ? null
        : (_call('tdAudio', 'fromBase64', [data.toJS]) as JSString?)?.toDart;
    if (url == null) continue;
    _urls[id] = url;
    final moved = await _await<JSBoolean>(
      _call('tdStore', 'put', ['$slot/$id'.toJS, url.toJS]),
    );
    if (moved?.toDart ?? false) await prefs.remove(key);
  }

  final json = await _await<JSString?>(
    _call('tdStore', 'load', ['$slot/'.toJS]),
  );
  if (json == null) return _urls.isEmpty ? null : _urls.keys.toSet();
  for (final MapEntry(:key, :value)
      in (jsonDecode(json.toDart) as Map<String, dynamic>).entries) {
    _urls[key.substring('$slot/'.length)] = value as String;
  }
  return _urls.keys.toSet();
}

Future<int> recordingsSize(int slot) async {
  final size = await _await<JSNumber>(
    _call('tdStore', 'size', ['$slot/'.toJS]),
  );
  return size?.toDartInt ?? 0;
}

Future<void> clearRecordings(int slot) async {
  _urls.clear();
  await _await(_call('tdStore', 'clear', ['$slot/'.toJS]));
}

// ─────────────────────────────────────────────────────────────────────────
// Playback — a plain <audio> element, started synchronously so that iOS
// Safari still sees it as part of the user's tap
// ─────────────────────────────────────────────────────────────────────────

void playRecording(
  String btnId,
  int idx,
  int slot,
  double gain,
  void Function() onComplete,
) {
  final url = _urls['${btnId}_$idx'];
  if (url == null || globalContext['tdAudio'] == null) {
    onComplete();
    return;
  }
  _playbackDone = onComplete;
  _call('tdAudio', 'play', [url.toJS, gain.toJS]);
}

void stopPlayback() {
  if (_playbackDone == null) return;
  _playbackDone = null;
  _call('tdAudio', 'stop');
}
