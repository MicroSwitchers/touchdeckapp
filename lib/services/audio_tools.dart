// Pure-Dart audio helpers for the native platforms: tone synthesis and a
// loudness boost for recorded messages. No plugins, so all of it is testable.

import 'dart:math' as math;
import 'dart:typed_data';

/// One note of a synthesised tone.
class Note {
  const Note(
    this.frequency, {
    this.startMs = 0,
    required this.durationMs,
    this.volume = 1,
    this.decayMs,
  });
  final double frequency;
  final int startMs;
  final int durationMs;
  final double volume;

  /// Makes the note die away from the start, like a tap, instead of holding.
  final double? decayMs;
}

/// Same sounds the web build makes with the Web Audio API.
const kTickNotes = [Note(1800, durationMs: 30, volume: 0.35, decayMs: 4)];
const kStartNotes = [
  Note(440, durationMs: 90),
  Note(660, startMs: 85, durationMs: 110),
];

const _toneRate = 44100;

/// Renders [notes] to a mono 16-bit WAV file.
Uint8List toneWav(List<Note> notes, {double gain = 0.35}) {
  final endMs = notes.map((n) => n.startMs + n.durationMs).reduce(math.max);
  final samples = Float64List(_toneRate * (endMs + 20) ~/ 1000);
  for (final n in notes) {
    final start = _toneRate * n.startMs ~/ 1000;
    final length = _toneRate * n.durationMs ~/ 1000;
    const fade = _toneRate * 5 ~/ 1000; // 5 ms fades avoid audible clicks
    for (var i = 0; i < length; i++) {
      final decay = n.decayMs;
      final envelope = decay == null
          ? math.min(1.0, math.min(i / fade, (length - i) / fade))
          : math.exp(-i * 1000 / (_toneRate * decay));
      samples[start + i] +=
          math.sin(2 * math.pi * n.frequency * i / _toneRate) *
          gain *
          n.volume *
          envelope;
    }
  }
  final out = ByteData(44 + samples.length * 2);
  void tag(int offset, String s) {
    for (var i = 0; i < 4; i++) {
      out.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  out.setUint32(4, 36 + samples.length * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  out.setUint32(16, 16, Endian.little);
  out.setUint16(20, 1, Endian.little); // PCM
  out.setUint16(22, 1, Endian.little); // mono
  out.setUint32(24, _toneRate, Endian.little);
  out.setUint32(28, _toneRate * 2, Endian.little);
  out.setUint16(32, 2, Endian.little);
  out.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  out.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    out.setInt16(
      44 + i * 2,
      (samples[i].clamp(-1.0, 1.0) * 32767).round(),
      Endian.little,
    );
  }
  return out.buffer.asUint8List();
}

/// Returns a louder copy of a 16-bit PCM WAV, or null when [wav] is in some
/// other format and should be played untouched.
///
/// System players cannot go above 100 % volume, so the boost is applied to the
/// samples. A limiter keeps the result below full scale, and the gain is capped
/// relative to the recording's own peak so that a recording which is already
/// loud does not just have its background noise raised.
Uint8List? boostWav(Uint8List wav, double gain) {
  if (wav.length < 44) return null;
  final view = ByteData.sublistView(wav);
  String tag(int o) => String.fromCharCodes(wav, o, o + 4);
  if (tag(0) != 'RIFF' || tag(8) != 'WAVE') return null;

  int? dataStart;
  var dataLength = 0;
  var channels = 1;
  var rate = 44100;
  var offset = 12;
  while (offset + 8 <= wav.length) {
    final id = tag(offset);
    final size = view.getUint32(offset + 4, Endian.little);
    if (id == 'fmt ' && offset + 24 <= wav.length) {
      if (view.getUint16(offset + 22, Endian.little) != 16) return null;
      channels = math.max(1, view.getUint16(offset + 10, Endian.little));
      rate = view.getUint32(offset + 12, Endian.little);
    } else if (id == 'data') {
      dataStart = offset + 8;
      // Some recorders leave the size at 0 or 0xFFFFFFFF; trust the file.
      final available = wav.length - dataStart;
      dataLength = size == 0 || size > available ? available : size;
      break;
    }
    offset += 8 + size + (size & 1);
  }
  if (dataStart == null || dataLength < 2) return null;

  final count = dataLength ~/ 2;
  var peak = 0;
  for (var i = 0; i < count; i++) {
    peak = math.max(
      peak,
      view.getInt16(dataStart + i * 2, Endian.little).abs(),
    );
  }
  if (peak == 0) return null;

  const ceiling = 0.97 * 32767;
  const maxDrive = 2.5; // how far past full scale the limiter may be pushed
  final applied = math.max(1.0, math.min(gain, maxDrive * 32767 / peak));

  final out = Uint8List.fromList(wav);
  final outView = ByteData.sublistView(out);
  final release = math.exp(-1 / (rate * channels * 0.08)); // 80 ms
  var envelope = 0.0;
  for (var i = 0; i < count; i++) {
    final v = view.getInt16(dataStart + i * 2, Endian.little) * applied;
    envelope = math.max(v.abs(), envelope * release);
    final limited = envelope > ceiling ? v * ceiling / envelope : v;
    outView.setInt16(dataStart + i * 2, limited.round(), Endian.little);
  }
  return out;
}
