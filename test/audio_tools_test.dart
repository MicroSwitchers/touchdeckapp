import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:touch_deck/services/audio_tools.dart';

int peak(Uint8List wav) {
  final v = ByteData.sublistView(wav);
  var p = 0;
  for (var i = 44; i + 1 < wav.length; i += 2) {
    final s = v.getInt16(i, Endian.little).abs();
    if (s > p) p = s;
  }
  return p;
}

void main() {
  Uint8List tone(double level) =>
      toneWav(const [Note(440, durationMs: 300)], gain: level);

  test('boosts quiet recordings by the requested amount', () {
    final quiet = tone(0.01);
    expect(peak(boostWav(quiet, 10)!) / peak(quiet), closeTo(10, 0.1));
  });

  test('never clips, however high the boost', () {
    for (final level in [0.02, 0.3, 0.99]) {
      expect(peak(boostWav(tone(level), 40)!), lessThanOrEqualTo(31800));
    }
  });

  test('leaves the length alone and rejects other formats', () {
    final t = tone(0.1);
    expect(boostWav(t, 5)!.length, t.length);
    expect(boostWav(Uint8List(200), 5), isNull);
    expect(boostWav(Uint8List(3), 5), isNull);
  });

  test('the tick is a light tap, not a beep', () {
    final tick = toneWav(kTickNotes);
    expect(peak(tick) / 32767, lessThan(0.13));
    // Practically silent after 20 ms.
    final tail = ByteData.sublistView(tick, 44 + 44100 * 20 ~/ 1000 * 2);
    for (var i = 0; i < tail.lengthInBytes; i += 2) {
      expect(tail.getInt16(i, Endian.little).abs(), lessThan(40));
    }
  });

  test('copes with an unfinished header', () {
    final t = tone(0.1);
    ByteData.sublistView(t).setUint32(40, 0, Endian.little);
    expect(boostWav(t, 5), isNotNull);
  });
}
