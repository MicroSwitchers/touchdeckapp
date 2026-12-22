import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:touch_deck/services/app_state.dart';

/// Stands in for the native plugins and records what was spoken.
class FakeDevice {
  final spoken = <String>[];
  final docs = Directory.systemTemp.createTempSync('tapdeck_test');

  /// When true, speech finishes as soon as it starts.
  bool instantSpeech = false;

  void install() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
      call,
    ) async {
      if (call.method == 'speak') {
        final args = call.arguments;
        spoken.add(args is Map ? args['text'] as String : args as String);
        if (instantSpeech) finishSpeech();
      }
      if (call.method == 'getVoices') {
        return [
          {'name': 'Test voice', 'locale': 'en-CA'},
          {'name': 'Voix', 'locale': 'fr-CA'},
        ];
      }
      return 1;
    });
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => docs.path,
    );
    for (final name in const [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
      'vibration',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => 1);
    }
    addTearDown(() {
      try {
        docs.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows keeps files locked for a moment after use.
      }
    });
  }

  void finishSpeech() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          'flutter_tts',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('speak.onComplete'),
          ),
          (_) {},
        );
  }
}

Map<String, dynamic> button(
  String id, {
  String label = '',
  List<String> phrases = const [''],
  List<bool>? hasAudio,
  double x = 50,
  double y = 50,
  double scale = 1,
  bool block = false,
}) => {
  'id': id,
  'label': label,
  'phrases': phrases,
  'hasAudio': hasAudio ?? [for (final _ in phrases) false],
  'color': {'name': 'Blue'},
  'posX': x,
  'posY': y,
  'scale': scale,
  'blockWhilePlaying': block,
};

/// Saved data for profile 1.
Future<SharedPreferences> prefsWith(
  List<Map<String, dynamic>> buttons, [
  Map<String, dynamic> settings = const {},
  Map<String, Object> other = const {},
]) {
  SharedPreferences.setMockInitialValues({
    'slot_0_state': jsonEncode({'buttons': jsonEncode(buttons), ...settings}),
    ...other,
  });
  return SharedPreferences.getInstance();
}

Future<AppState> stateWith(
  List<Map<String, dynamic>> buttons, [
  Map<String, dynamic> settings = const {},
]) async {
  final state = AppState(await prefsWith(buttons, settings));
  await state.init();
  addTearDown(state.dispose);
  return state;
}
