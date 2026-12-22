// Works out where the big buttons go. Pure geometry, shared by the canvas,
// "Auto Arrange" and the tests.

import 'dart:math';
import 'dart:ui';

import 'models/app_button.dart';

/// Limits for [AppButton.scale].
const double kMinScale = 0.3;
const double kMaxScale = 2.5;

const double _gap = 12;

/// Space kept free by Auto Arrange for the Settings / Move buttons.
const double kTopBarHeight = 80;

/// Height taken by a label shown under a button.
const double kUnderLabelHeight = 52;

bool isLandscape(Size canvas) => canvas.width > canvas.height;

/// Diameter of a button at scale 1: 42 % of the shorter side, limited so that
/// it is neither tiny on small phones nor enormous on tablets.
double baseButtonSize(Size canvas) =>
    (min(canvas.width, canvas.height) * 0.42).clamp(110.0, 290.0);

/// How far the 3D edge sticks out below the face of a button.
double buttonDepth(double diameter) => (diameter * 22 / 290).clamp(6.0, 30.0);

/// Where a button is actually drawn.
class ButtonPlacement {
  const ButtonPlacement(this.center, this.diameter);
  final Offset center;
  final double diameter;
}

/// Turns saved percentages into on-screen placements for [canvas].
///
/// Every button is kept completely on screen. With [avoidOverlap] all buttons
/// are also shrunk together until none touch, which is needed when the layout
/// was made for the other orientation.
List<ButtonPlacement> placeButtons(
  List<AppButton> buttons,
  Size canvas, {
  required bool labelsUnder,
  required bool avoidOverlap,
}) {
  final base = baseButtonSize(canvas);
  final extra = labelsUnder ? kUnderLabelHeight : 0.0;

  List<ButtonPlacement> place(double factor) => [
    for (final b in buttons)
      () {
        final room = min(canvas.width, canvas.height - extra) - 8;
        var d = base * b.scale * factor;
        d = min(d, room - buttonDepth(d));
        final r = d / 2;
        final below = r + buttonDepth(d) + extra;
        return ButtonPlacement(
          Offset(
            _clamp(canvas.width * b.position.dx / 100, r, canvas.width - r),
            _clamp(
              canvas.height * b.position.dy / 100,
              r,
              canvas.height - below,
            ),
          ),
          d,
        );
      }(),
  ];

  bool overlaps(List<ButtonPlacement> p) {
    for (var i = 0; i < p.length; i++) {
      for (var j = i + 1; j < p.length; j++) {
        final need =
            (p[i].diameter + p[j].diameter) / 2 +
            buttonDepth(max(p[i].diameter, p[j].diameter)) +
            extra;
        if ((p[i].center - p[j].center).distance < need) return true;
      }
    }
    return false;
  }

  var result = place(1);
  if (!avoidOverlap) return result;
  for (var f = 0.95; f >= 0.35 && overlaps(result); f -= 0.05) {
    result = place(f);
  }
  return result;
}

double _clamp(double v, double lo, double hi) =>
    lo > hi ? (lo + hi) / 2 : v.clamp(lo, hi);

/// Spreads [buttons] over [canvas] in whichever grid makes them biggest.
void arrangeButtons(
  List<AppButton> buttons,
  Size canvas, {
  required bool labelsUnder,
}) {
  final n = buttons.length;
  if (n == 0) return;
  final base = baseButtonSize(canvas);
  final extra = labelsUnder ? kUnderLabelHeight : 0.0;
  // Captions appear along the bottom edge.
  final bottom = min(76.0, canvas.height * 0.16);
  final height = canvas.height - kTopBarHeight - bottom;

  var bestCols = 1;
  var bestSize = 0.0;
  for (var cols = 1; cols <= n; cols++) {
    final rows = (n / cols).ceil();
    final cellW = canvas.width / cols - _gap;
    final cellH = height / rows - _gap - extra;
    final size = min(cellW, cellH / (1 + 22 / 290));
    if (size > bestSize) {
      bestSize = size;
      bestCols = cols;
    }
  }
  final scale = (bestSize / base).clamp(kMinScale, 1.9);
  final d = base * scale;
  final rows = (n / bestCols).ceil();
  for (var i = 0; i < n; i++) {
    final row = i ~/ bestCols;
    final inRow = row == rows - 1 ? n - row * bestCols : bestCols;
    final x = (i % bestCols + 0.5) / inRow * canvas.width;
    final cellMiddle = kTopBarHeight + (row + 0.5) * height / rows;
    final y = cellMiddle - (buttonDepth(d) + extra) / 2;
    buttons[i]
      ..position = Offset(x / canvas.width * 100, y / canvas.height * 100)
      ..scale = scale;
  }
}
