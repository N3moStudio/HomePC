import 'package:flutter/widgets.dart';
import 'package:flutter_hbb/common/widgets/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the pointer moves immediately after a two-finger swipe',
      (tester) async {
    var scrolls = 0;
    var moves = 0;
    await tester.pumpWidget(RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        CustomTouchGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<CustomTouchGestureRecognizer>(
                () => CustomTouchGestureRecognizer(resetOnLift: true),
                (recognizer) {
          recognizer.onTwoFingerScaleUpdate = (event) {
            if (event.pointerCount == 2) scrolls++;
          };
          recognizer.onOneFingerPanUpdate = (_) => moves++;
        }),
      },
      child: const SizedBox.expand(),
    ));
    final first = await tester.startGesture(const Offset(150, 180));
    final second = await tester.startGesture(const Offset(250, 180));
    await first.moveBy(const Offset(0, 52));
    await second.moveBy(const Offset(0, 52));
    await first.up();
    await second.up();
    expect(scrolls, greaterThan(0));
    expect(moves, 0);
    await tester.pump(const Duration(milliseconds: 16));
    final next = await tester.startGesture(const Offset(150, 200));
    await next.moveBy(const Offset(52, 0));
    await next.moveBy(const Offset(10, 0));
    await next.up();
    await tester.pump(const Duration(milliseconds: 250));
    expect(moves, greaterThan(0));
  });
}
