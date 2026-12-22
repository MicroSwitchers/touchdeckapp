import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:touch_deck/constants.dart';
import 'package:touch_deck/services/app_state.dart';
import 'package:touch_deck/services/app_state_io.dart';

import 'helpers.dart';

Future<void> settle([int ms = 60]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeDevice device;
  setUp(() => device = FakeDevice()..install());

  File recording(String id, int i) =>
      File('${device.docs.path}/td_audio_${id}_$i.wav');

  group('activation', () {
    test('cycles through phrases and skips empty ones', () async {
      final s = await stateWith([
        button('a', phrases: ['', 'one', ' ', 'two']),
      ]);
      for (var i = 0; i < 3; i++) {
        expect(s.activateButton('a'), isTrue);
        await settle();
      }
      expect(device.spoken, ['one', 'two', 'one']);
    });

    test('a button with nothing to say explains itself', () async {
      final s = await stateWith([button('a', label: 'Hi')]);
      s.activateButton('a');
      expect(s.isSpeaking, isFalse);
      expect(s.outputBarText, contains('Settings'));
    });

    test('ignores presses while playing only when asked to', () async {
      final s = await stateWith([
        button('a', phrases: ['one', 'two'], block: true),
      ]);
      expect(s.activateButton('a'), isTrue);
      await settle();
      expect(s.activateButton('a'), isFalse);
      device.finishSpeech();
      await settle();
      expect(s.isSpeaking, isFalse);
      expect(s.activateButton('a'), isTrue);
    });

    test('cooldown ignores a double tap', () async {
      final s = await stateWith(
        [
          button('a', phrases: ['one']),
        ],
        {'debounceTime': 0.5},
      );
      expect(s.activateButton('a'), isTrue);
      expect(s.activateButton('a'), isFalse);
      await settle(600);
      expect(s.activateButton('a'), isTrue);
    });
  });

  group('recordings', () {
    test('move up when an earlier phrase is removed', () async {
      for (var i = 0; i < 3; i++) {
        recording('a', i).writeAsStringSync('audio $i');
      }
      final s = await stateWith([
        button('a', phrases: ['x', '', 'z'], hasAudio: [true, true, true]),
      ]);
      await s.removePhrase('a', 0);
      expect(s.buttons.first.phrases, ['', 'z']);
      expect(s.buttons.first.hasAudio, [true, true]);
      expect(recording('a', 0).readAsStringSync(), 'audio 1');
      expect(recording('a', 1).readAsStringSync(), 'audio 2');
      expect(recording('a', 2).existsSync(), isFalse);
    });

    test('are deleted with their button, leaving others alone', () async {
      recording('a', 0).writeAsStringSync('a');
      recording('b', 0).writeAsStringSync('b');
      final s = await stateWith([
        button('a', hasAudio: [true]),
        button('b', hasAudio: [true]),
      ]);
      await s.deleteButton('a');
      expect(recording('a', 0).existsSync(), isFalse);
      expect(recording('b', 0).existsSync(), isTrue);
    });

    test('clearing works with more than three phrases', () async {
      recording('a', 4).writeAsStringSync('a');
      final other = File('${device.docs.path}/td_audio_s1_z_0.wav')
        ..writeAsStringSync('other profile');
      final s = await stateWith([
        button('a', phrases: ['1', '2', '3', '4', '']),
      ]);
      expect(s.buttons.first.hasAudio[4], isTrue, reason: 'found on disk');
      expect(await s.recordingsSize(), 1);
      await s.clearAllAudio();
      expect(s.buttons.first.hasAudio, List.filled(5, false));
      expect(await s.recordingsSize(), 0);
      expect(other.existsSync(), isTrue);
    });

    test('a missing file falls back to the text', () async {
      final s = await stateWith([
        button('a', phrases: ['hello'], hasAudio: [true]),
      ]);
      s.activateButton('a');
      await settle();
      expect(device.spoken, ['hello']);
    });
  });

  group('profiles', () {
    test('keep their own buttons and share app-wide settings', () async {
      final s = await stateWith([button('a', label: 'First')]);
      s.updateGlobal(() => s.ttsRate = 1.5);
      await s.switchToSlot(1);
      expect(s.buttons.single.label, '');
      expect(s.ttsRate, 1.5);
      s.updateButton(s.buttons.single.id, (b) => b.label = 'Second');
      await s.switchToSlot(0);
      expect(s.buttons.single.label, 'First');

      final reopened = AppState(await SharedPreferences.getInstance());
      await reopened.init();
      addTearDown(reopened.dispose);
      expect(reopened.buttons.single.label, 'First');
      expect(reopened.ttsRate, 1.5);
    });

    test('a new install has the M shortcut and one button', () async {
      SharedPreferences.setMockInitialValues({});
      final s = AppState();
      await s.init();
      addTearDown(s.dispose);
      expect(s.settingsKey, 'M');
      expect(s.buttons, hasLength(1));
    });

    test('data from before profiles existed is kept', () async {
      SharedPreferences.setMockInitialValues({
        'buttons': '[{"id":"old","label":"Old","phrases":["hi"]}]',
        'bgColorName': 'White',
        'ttsRate': 1.25,
      });
      final s = AppState();
      await s.init();
      addTearDown(s.dispose);
      expect(s.buttons.single.label, 'Old');
      expect(s.bgColorName, 'White');
      expect(s.ttsRate, 1.25);
    });

    test('damaged or out-of-range data is repaired', () async {
      final s = await stateWith(
        [
          {
            ...button('a', phrases: ['1', '2'], scale: 99),
            'hasAudio': [false],
          },
        ],
        {'scanInterval': 80, 'switchKeys': 'oops', 'activationMode': 'scan'},
      );
      expect(s.buttons.single.scale, lessThanOrEqualTo(2.5));
      expect(s.buttons.single.hasAudio, hasLength(2));
      expect(s.scanInterval, 5);
      expect(s.switchKeys, ['1', '2', '3', '4']);
      expect(s.activationMode, ActivationMode.press);
    });
  });

  group('scanning', () {
    final two = [
      button('a', label: 'A', phrases: ['a1', 'a2']),
      button('b', label: 'B', phrases: ['b1']),
    ];
    Map<String, dynamic> scan([Map<String, dynamic> more = const {}]) => {
      'activationMode': 'scan',
      'scanInterval': 0.5,
      'scanTick': false,
      ...more,
    };

    test('waits for a press, announces, advances and selects', () async {
      device.instantSpeech = true;
      final s = await stateWith(two, scan());
      s.startScan();
      expect(s.scanPaused, isTrue);
      await s.activateScanTarget();
      await settle();
      expect(s.scanIdx, 0);
      expect(device.spoken, ['A']);
      await settle(560);
      expect((s.scanIdx, device.spoken.last), (1, 'B'));
      await s.activateScanTarget();
      await settle();
      expect(device.spoken.last, 'b1');
      await settle(560);
      expect(s.scanIdx, 0, reason: 'keeps going after a selection');
    });

    test('holds its place while something is being said', () async {
      final s = await stateWith(two, scan({'scanClickToBegin': false}));
      s.startScan();
      await settle(800);
      expect(s.scanIdx, 0);
      device.finishSpeech();
      await settle(600);
      expect(s.scanIdx, 1);
    });

    test('sub-scan speaks the chosen phrase, then carries on', () async {
      device.instantSpeech = true;
      final s = await stateWith(
        two,
        scan({
          'scanClickToBegin': false,
          'scanSubScan': true,
          // Used to leave the scanner stuck.
          'scanResetOnActivate': false,
        }),
      );
      s.startScan();
      await s.activateScanTarget();
      expect(s.inSubScan, isTrue);
      await settle(600);
      expect(s.subScanPhraseIdx, 1);
      await s.activateScanTarget();
      await settle();
      expect(s.inSubScan, isFalse);
      expect(device.spoken.last, 'a2');
      await settle(600);
      expect(s.scanIdx, 1);
    });

    test('stops on selection and restarts on the next press', () async {
      device.instantSpeech = true;
      final s = await stateWith(
        two,
        scan({'scanClickToBegin': false, 'scanStopOnSelection': true}),
      );
      s.startScan();
      await s.activateScanTarget();
      expect(s.scanIdx, -1);
      await s.activateScanTarget();
      expect(s.scanIdx, 0);
    });

    test('includes the extra choices', () async {
      device.instantSpeech = true;
      final s = await stateWith(
        two,
        scan({
          'scanClickToBegin': false,
          'scanStopButton': true,
          'scanAltButton': true,
          'scanAltButtonPhrase': '',
        }),
      );
      s.startScan();
      await settle(1150);
      expect(s.scanAltHighlighted, isTrue);
      await s.activateScanTarget();
      await settle();
      expect(device.spoken.last, 'Something Else');
      await settle(540);
      expect(s.scanStopHighlighted, isTrue);
      await s.activateScanTarget();
      expect(s.scanIdx, -1);
    });

    test('pauses in the background and resumes afterwards', () async {
      final s = await stateWith(two, scan({'scanClickToBegin': false}));
      s.startScan();
      s.onAppHidden();
      expect((s.scanIdx, s.isSpeaking), (-1, false));
      s.onAppResumed();
      expect(s.scanIdx, 0);
    });

    test('is turned off when only one button is left', () async {
      final s = await stateWith(two, scan());
      await s.deleteButton('b');
      expect(s.activationMode, ActivationMode.press);
    });
  });

  test('normal speed is normal on both platforms', () {
    expect(nativeSpeechRate(1, apple: false), 0.5);
    expect(nativeSpeechRate(1, apple: true), 0.5);
    expect(nativeSpeechRate(2, apple: false), 1);
    expect(nativeSpeechRate(2, apple: true), lessThan(0.7));
  });
}
