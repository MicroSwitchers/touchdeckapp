// Runs the real app, with the real speech, audio and storage plugins, on an
// Android or iOS device:
//
//   flutter test integration_test -d <device>
//
// The microphone test needs permission first; it is skipped without it. See
// README.md.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:touch_deck/constants.dart';
import 'package:touch_deck/main.dart';
import 'package:touch_deck/services/app_state.dart';
import 'package:touch_deck/services/audio_tools.dart';
import 'package:touch_deck/widgets/big_button.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> run(WidgetTester tester, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Pumps until [done]; returns how long it took, or fails.
  Future<Duration> until(
    WidgetTester tester,
    bool Function() done,
    String what, {
    int seconds = 20,
  }) async {
    final watch = Stopwatch()..start();
    while (!done()) {
      if (watch.elapsed.inSeconds >= seconds) fail('Timed out: $what');
      await tester.pump(const Duration(milliseconds: 20));
    }
    return watch.elapsed;
  }

  Future<AppState> launch(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(TapDeckApp(key: UniqueKey(), prefs: prefs));
    final state = tester.element(find.text('TapDeck')).read<AppState>();
    await until(tester, () => state.isInitialized, 'start-up');
    await run(tester, 1100);
    await tester.ensureVisible(find.text('Slot 1'));
    await tester.tap(find.text('Slot 1'));
    await run(tester, 1200);
    expect(find.byType(BigButton), findsWidgets);
    return state;
  }

  Future<AppState> freshLaunch(WidgetTester tester) async {
    await (await SharedPreferences.getInstance()).clear();
    final state = await launch(tester);
    state.updateGlobal(() => state.guardMode = GuardMode.off);
    await tester.pump();
    return state;
  }

  Future<void> tapButton(WidgetTester tester, [int i = 0]) async {
    await tester.tap(find.byType(BigButton).at(i));
    await tester.pump();
  }

  testWidgets('speaks typed phrases at a sensible speed', (tester) async {
    final state = await freshLaunch(tester);
    const text = 'Hello there, I would like to go outside and play now please';
    state.updateButton(state.buttons.first.id, (b) => b.phrases[0] = text);
    await tester.pump();

    // The first use of an engine includes loading it.
    await tapButton(tester);
    expect(state.isSpeaking, isTrue);
    await until(tester, () => !state.isSpeaking, 'first speech');

    Future<Duration> speak(double rate) async {
      state.updateGlobal(() => state.ttsRate = rate);
      await tapButton(tester);
      return until(tester, () => !state.isSpeaking, 'speech at $rate');
    }

    final normal = await speak(1);
    final fast = await speak(2);
    debugPrint('RESULT speech normal=$normal fast=$fast');
    // Twelve words: about 3 to 5 seconds at a natural speed.
    expect(normal.inMilliseconds, inInclusiveRange(2000, 7000));
    expect(fast, lessThan(normal));
  });

  testWidgets('finds voices and can use one', (tester) async {
    final state = await freshLaunch(tester);
    await until(tester, () => state.ttsVoices.isNotEmpty, 'voices');
    final voice = state.ttsVoices.firstWhere(
      (v) =>
          '${v['lang']}'.startsWith('en') &&
          !'${v['name']}'.contains('network'),
      orElse: () => state.ttsVoices.first,
    );
    debugPrint(
      'RESULT voices=${state.ttsVoices.length} using=${voice['name']}',
    );
    state.updateGlobal(() => state.selectedVoiceURI = voice['uri'] as String);
    state.updateButton(state.buttons.first.id, (b) => b.phrases[0] = 'Hello');
    await tapButton(tester);
    await until(tester, () => !state.isSpeaking, 'speech with a chosen voice');
    state.updateGlobal(() => state.selectedVoiceURI = '');
    await tapButton(tester);
    await until(tester, () => !state.isSpeaking, 'default voice again');
  });

  testWidgets('plays recordings, boosted, for their full length', (
    tester,
  ) async {
    final state = await freshLaunch(tester);
    final id = state.buttons.first.id;
    final docs = await getApplicationDocumentsDirectory();
    File('${docs.path}/td_audio_${id}_0.wav').writeAsBytesSync(
      toneWav(const [Note(440, durationMs: 1500)], gain: 0.05),
    );
    state.updateButton(id, (b) => b.hasAudio[0] = true);
    for (final gain in [1.0, 40.0]) {
      state.updateGlobal(() => state.playbackGain = gain);
      await tapButton(tester);
      expect(state.isSpeaking, isTrue);
      final took = await until(tester, () => !state.isSpeaking, 'playback');
      debugPrint('RESULT playback gain=$gain took=$took');
      expect(took.inMilliseconds, inInclusiveRange(1300, 5000));
    }
    expect(await state.recordingsSize(), greaterThan(100000));
    await state.clearAllAudio();
    expect(await state.recordingsSize(), 0);
  });

  testWidgets('scanning ticks, speaks names and selects', (tester) async {
    final state = await freshLaunch(tester);
    state.addButton();
    state.update(() {
      state.buttons[0]
        ..label = 'Yes'
        ..phrases[0] = 'Yes please';
      state.buttons[1]
        ..label = 'No'
        ..phrases[0] = 'No thanks';
      state.activationMode = ActivationMode.scan;
      state.scanInterval = 0.5;
      state.scanConfirmTone = true;
    });
    state.startScan();
    await tester.pump();
    expect(find.text('Press your switch to begin scanning'), findsOneWidget);
    await tester.tapAt(const Offset(40, 300));
    await tester.pump();
    expect(state.scanPaused, isFalse);
    await until(tester, () => state.scanIdx == 1, 'the scanner moving on');
    await tester.tapAt(const Offset(40, 300));
    await until(
      tester,
      () => state.playingButtonId == state.buttons[1].id,
      'the selection being spoken',
    );
    await until(tester, () => state.scanIdx == 0, 'scanning carrying on');
    state.stopScan();
  });

  testWidgets('settings are typed, saved and still there after a restart', (
    tester,
  ) async {
    final state = await freshLaunch(tester);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await run(tester, 800);
    await tester.enterText(find.byType(TextFormField).first, 'Snack');
    await run(tester, 300);
    for (final tab in ['Activation', 'Setup']) {
      await tester.tap(find.text(tab).first);
      await run(tester, 300);
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -600),
      );
      await run(tester, 300);
    }
    state.update(() => state.bgColorName = 'White');
    await tester.tap(find.text('Done').last);
    await run(tester, 800);
    expect(find.text('Snack'), findsOneWidget);

    final again = await launch(tester);
    expect(again, isNot(same(state)));
    expect(find.text('Snack'), findsOneWidget);
    expect(again.bgColorName, 'White');
  });

  testWidgets('records from the microphone and plays it back', (tester) async {
    final allowed = await AudioRecorder().hasPermission(request: false);
    if (!allowed) {
      debugPrint('RESULT microphone skipped: no permission');
      return;
    }
    final state = await freshLaunch(tester);
    final id = state.buttons.first.id;
    state.openSettings();
    await state.toggleRecording(id, 0);
    expect(state.isRecording, isTrue);
    await run(tester, 2000);
    await state.toggleRecording(id, 0);
    expect(state.isRecording, isFalse);
    expect(state.buttons.first.hasAudio[0], isTrue);
    final bytes = await state.recordingsSize();
    state.closeSettings();
    await tester.pump();
    await tapButton(tester);
    final took = await until(tester, () => !state.isSpeaking, 'playback');
    debugPrint('RESULT microphone bytes=$bytes playback=$took');
    expect(bytes, greaterThan(100000));
    expect(took.inMilliseconds, greaterThan(1300));
    // Speech must still work after the microphone was used.
    await state.deleteRecording(id, 0);
    state.updateButton(id, (b) => b.phrases[0] = 'Back to speech');
    await tapButton(tester);
    await until(tester, () => !state.isSpeaking, 'speech after recording');
  });
}
