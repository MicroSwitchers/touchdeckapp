import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:touch_deck/layout.dart';
import 'package:touch_deck/main.dart';
import 'package:touch_deck/constants.dart';
import 'package:touch_deck/models/app_button.dart';
import 'package:touch_deck/services/app_state.dart';
import 'package:touch_deck/widgets/big_button.dart';

import 'helpers.dart';

/// Logical sizes of real devices, from the smallest phone to a big tablet.
const screens = <String, Size>{
  'iPhone SE (1st gen)': Size(320, 568),
  'small Android': Size(360, 640),
  'iPhone SE': Size(375, 667),
  'iPhone 16': Size(393, 852),
  'iPhone 16 Pro Max': Size(440, 956),
  'fold, open': Size(673, 841),
  'iPad mini': Size(744, 1133),
  'iPad Pro 13"': Size(1032, 1376),
};

final four = [
  button('a', label: 'Yes', phrases: ['Yes please', 'Yes'], x: 26, y: 25),
  button('b', label: 'No thank you', phrases: ['No'], x: 74, y: 25),
  button('c', label: 'Extraordinarily', phrases: ['Help'], x: 26, y: 75),
  button('d', label: 'More', phrases: ['More'], x: 74, y: 75),
];

void main() {
  late FakeDevice device;
  setUp(() => device = FakeDevice()..install());

  Future<AppState> open(
    WidgetTester tester,
    List<Map<String, dynamic>> buttons, {
    Size size = const Size(393, 852),
    double text = 1,
    EdgeInsets insets = EdgeInsets.zero,
    Map<String, dynamic> settings = const {},
    Map<String, Object> other = const {},
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1
      ..padding = FakeViewPadding(
        left: insets.left,
        top: insets.top,
        right: insets.right,
        bottom: insets.bottom,
      );
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final prefs = await prefsWith(buttons, settings, other);
    await tester.pumpWidget(TapDeckApp(prefs: prefs));
    final state = tester.element(find.text('TapDeck')).read<AppState>();
    // Loading looks for recordings on disk, which needs real time.
    for (var i = 0; i < 400 && !state.isInitialized; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    expect(state.isInitialized, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull, reason: 'start screen');
    return state;
  }

  Future<void> goHome(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Slot 1'));
    await tester.tap(find.text('Slot 1'));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 600)); // entrance
    }
    expect(find.byType(BigButton), findsWidgets);
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Activation'), findsOneWidget);
  }

  /// Unmounts the app and lets its timers run out.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  for (final MapEntry(key: name, value: portrait) in screens.entries) {
    for (final size in [portrait, portrait.flipped]) {
      for (final text in [1.0, 1.6]) {
        testWidgets('$name ${size.width.round()}×${size.height.round()}, '
            'text ×$text: every screen fits', (tester) async {
          final notch = size.width < size.height
              ? const EdgeInsets.only(top: 47, bottom: 34)
              : const EdgeInsets.only(left: 47, right: 47, bottom: 21);
          final state = await open(
            tester,
            four,
            size: size,
            text: text,
            insets: portrait.width > 380 ? notch : EdgeInsets.zero,
            settings: {
              'activationMode': 'scan',
              'scanAltButton': true,
              'scanStopButton': true,
              'labelPos': 'under',
              'scanInterval': 5.0,
            },
            other: {'global_guardMode': 'off', 'global_settingsKey': 'M'},
          );
          await goHome(tester);

          Future<void> check(String what) async {
            await tester.pump(const Duration(milliseconds: 200)); // resizing
            expect(tester.takeException(), isNull, reason: what);
            final area = Offset.zero & size;
            final rects = [
              for (final e in find.byType(BigButton).evaluate())
                tester.getRect(find.byWidget(e.widget)),
            ];
            for (final (i, r) in rects.indexed) {
              expect(area.contains(r.topLeft), isTrue, reason: '$what: $r');
              expect(
                area.inflate(0.1).contains(r.bottomRight),
                isTrue,
                reason: '$what: $r',
              );
              for (final other in rects.skip(i + 1)) {
                final gap =
                    (r.topCenter + Offset(0, r.width / 2)) -
                    (other.topCenter + Offset(0, other.width / 2));
                expect(
                  gap.distance,
                  greaterThanOrEqualTo((r.width + other.width) / 2 - 0.5),
                  reason: '$what: buttons overlap',
                );
              }
            }
          }

          await check('scan mode');
          state.showOutputBar(
            'A fairly long caption that has to wrap onto more than one line',
          );
          await tester.pump(const Duration(milliseconds: 300));
          await check('caption');

          await tester.tap(find.byIcon(Icons.open_with).first);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(find.text('Arrange'));
          await tester.pump(const Duration(milliseconds: 100));
          await check('arranged');
          await tester.tap(find.text('Done'));
          await tester.pump(const Duration(milliseconds: 100));
          await check('after layout mode');

          // The same layout with the device turned.
          tester.view.physicalSize = size.flipped;
          tester.view.padding = FakeViewPadding.zero;
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull, reason: 'rotated');
          tester.view.physicalSize = size;
          await tester.pump(const Duration(milliseconds: 100));

          await openSettings(tester);
          for (final tab in ['Buttons', 'Activation', 'Setup']) {
            await tester.tap(find.text(tab).first);
            await tester.pump(const Duration(milliseconds: 300));
            expect(tester.takeException(), isNull, reason: '$tab tab');
          }
          await finish(tester);
        });
      }
    }
  }

  testWidgets('press speaks on touch, release on lift', (tester) async {
    final state = await open(tester, [
      button('a', label: 'Hi', phrases: ['Hello']),
    ]);
    await goHome(tester);
    var g = await tester.startGesture(tester.getCenter(find.text('Hi')));
    await tester.pump();
    expect(state.isSpeaking, isTrue);
    // Wandering inside the button must not cancel.
    await g.moveBy(const Offset(40, 0));
    await g.up();
    await tester.pump();
    expect(state.activeButtonId, isNull);
    expect(state.outputBarText, 'Hello');

    state.update(() => state.activationMode = ActivationMode.release);
    device.finishSpeech();
    await tester.pump();
    g = await tester.startGesture(tester.getCenter(find.text('Hi')));
    await tester.pump();
    expect(state.isSpeaking, isFalse);
    await g.moveBy(const Offset(40, 0));
    await g.up();
    await tester.pump();
    expect(state.isSpeaking, isTrue);

    device.finishSpeech();
    await tester.pump();
    g = await tester.startGesture(tester.getCenter(find.text('Hi')));
    await g.moveBy(const Offset(0, 350)); // slid right off
    await g.up();
    await tester.pump();
    expect(state.isSpeaking, isFalse);
    await finish(tester);
  });

  testWidgets('whole-screen target works anywhere but on the menu', (
    tester,
  ) async {
    final state = await open(
      tester,
      [
        button('a', phrases: ['Hello']),
      ],
      settings: {'touchTargetScreen': true},
    );
    await goHome(tester);
    await tester.tapAt(const Offset(20, 800));
    await tester.pump();
    expect(state.isSpeaking, isTrue);
    device.finishSpeech();
    await tester.pump();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pump();
    expect(state.isSpeaking, isFalse);
    expect(find.textContaining('Hold for 3s'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('menu guard: hold', (tester) async {
    final state = await open(tester, four);
    await goHome(tester);
    final g = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.settings_outlined)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2500));
    expect(state.showSettings, isFalse);
    await tester.pump(const Duration(milliseconds: 600));
    await g.up();
    await tester.pump(const Duration(milliseconds: 600));
    expect(state.showSettings, isTrue);
    await finish(tester);
  });

  testWidgets('menu guard: taps', (tester) async {
    final state = await open(
      tester,
      four,
      other: {'global_guardMode': 'taps', 'global_settingsKey': 'M'},
    );
    await goHome(tester);
    for (var i = 0; i < 3; i++) {
      expect(state.showSettings, isFalse);
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.showSettings, isTrue);
    await finish(tester);
  });

  testWidgets('dragging moves a button and Undo puts it back', (tester) async {
    final state = await open(
      tester,
      four,
      other: {'global_guardMode': 'off', 'global_settingsKey': 'M'},
    );
    await goHome(tester);
    await tester.tap(find.byIcon(Icons.open_with));
    await tester.pump();
    final before = state.buttons.first.position;
    await tester.drag(find.byType(BigButton).first, const Offset(60, 120));
    await tester.pump();
    final after = state.buttons.first.position;
    expect(after.dx, greaterThan(before.dx + 5));
    expect(after.dy, greaterThan(before.dy + 5));
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect((state.buttons.first.position - before).distance, lessThan(1));
    await finish(tester);
  });

  testWidgets('removing a phrase keeps the right text in the right box', (
    tester,
  ) async {
    await open(
      tester,
      [
        button('a', phrases: ['first', 'second', 'third']),
      ],
      other: {'global_guardMode': 'off', 'global_settingsKey': 'M'},
    );
    await goHome(tester);
    await openSettings(tester);
    await tester.ensureVisible(find.byTooltip('Remove phrase 1'));
    await tester.tap(find.byTooltip('Remove phrase 1'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
    expect(find.text('third'), findsOneWidget);
    await finish(tester);
  });

  test('auto arrange keeps clear of the menu and fills the space', () {
    for (final size in [
      for (final s in screens.values) ...[s, s.flipped],
    ]) {
      for (var n = 1; n <= 4; n++) {
        final buttons = [for (var i = 0; i < n; i++) AppButton(id: '$i')];
        arrangeButtons(buttons, size, labelsUnder: false);
        final placed = placeButtons(
          buttons,
          size,
          labelsUnder: false,
          avoidOverlap: false,
        );
        for (final p in placed) {
          expect(p.center.dy - p.diameter / 2, greaterThanOrEqualTo(79));
          expect(p.diameter, greaterThan(90), reason: '$size with $n');
        }
      }
    }
  });
}
