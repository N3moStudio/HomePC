import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_hbb/mobile/home_pc/controls.dart';
import 'package:flutter_hbb/mobile/home_pc/gestures.dart';
import 'package:flutter_hbb/mobile/home_pc/link.dart';
import 'package:flutter_hbb/mobile/home_pc/style.dart';
import 'package:flutter_hbb/common/widgets/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('precision is stable and normal swipes adapt to speed and frame rate',
      () {
    final motion = PointerMotion();
    Offset sample(double distance, int ms, {bool precise = false}) {
      motion.reset();
      motion.move(Offset.zero, Duration.zero, precise: precise);
      return motion.move(Offset(distance, 0), Duration(milliseconds: ms),
          precise: precise);
    }

    expect(sample(1, 20).dx, closeTo(.65, .001));
    expect(sample(-14, 12).dx, closeTo(-20.3, .001));
    expect(sample(14, 12, precise: true).dx, closeTo(4.2, .001));
    expect(sample(4, 10).dx * 2, closeTo(sample(8, 20).dx, .001));
    expect(sample(.1, 12, precise: true).dx, greaterThan(0));
  });

  test('retry only transient connection failures while bounded', () {
    int? delay(String text, [int n = 0]) =>
        retryDelay('error', 'Connection Error', text, n);
    expect([for (var i = 0; i < 8; i++) delay('Reset by the peer', i)],
        [1, 2, 4, 6, 8, 8, 8, null]);
    expect(
        delay('PC timed out. Check the PC and Tailscale on both devices.'), 1);
    for (final reason in [
      'certificate error',
      'Wrong Password',
      'Permission denied',
      'closed manually',
      'authentication'
    ]) {
      expect(delay('$reason: timeout'), isNull);
    }
    expect(delay('Unknown error'), isNull);
    expect(retryDelay('info', 'Connection Error', 'timeout', 0), isNull);
    expect(retryDelay('error', 'Other', 'timeout', 0), isNull);
  });

  test('status probe refuses unrelated names, local and public addresses',
      () async {
    for (final s in ['100.64.0.1', '100.127.255.254', 'fd7a:115c:a1e0::1234']) {
      expect(isPrivateRoute(InternetAddress(s)), isTrue);
    }
    for (final s in [
      '100.63.255.255',
      '100.128.0.1',
      '192.168.1.1',
      '127.0.0.1',
      '8.8.8.8',
      'fd7a:115c:a1e1::1',
      '::1'
    ]) {
      expect(isPrivateRoute(InternetAddress(s)), isFalse);
    }
    expect(await checkPcLink('example.com'), PcLink.offline);
  });

  testWidgets(
      'foreground status refresh, certificate warning and timer disposal',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HomeStatus(
                query: () async => [
                      PcLink.online,
                      PcLink.offline,
                      PcLink.unverified
                    ][calls++]))));
    await tester.pumpAndSettle();
    expect(find.text('Online'), findsOneWidget);
    await tester.tap(find.text('Online'));
    await tester.pumpAndSettle();
    expect(find.text('Offline or VPN disconnected'), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(find.text('Check PC certificate'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 60));
    expect(calls, 3);
  });

  testWidgets('view-only dock passes desktop taps through and hides input',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Stack(fit: StackFit.expand, children: [
      GestureDetector(onTap: () => taps++, behavior: HitTestBehavior.opaque),
      HomeDock(
          precise: false,
          touch: false,
          keyboard: null,
          mode: null,
          lens: null,
          menu: () {},
          disconnect: () {}),
    ]))));
    expect(find.byTooltip('Keyboard'), findsNothing);
    await tester.tapAt(const Offset(30, 30));
    await tester.tap(find.byTooltip('Disconnect'));
    expect(taps, 1);
  });

  testWidgets('lens samples its frame with the cursor near an edge',
      (tester) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(Colors.white, BlendMode.src);
    final picture = recorder.endRecording();
    final frame = picture.toImageSync(128, 128);
    for (final x in [1.0, 127.0]) {
      await tester.pumpWidget(CustomPaint(
          painter: HomeLens(frame, Offset(x, 1), Offset(x * 6, 1), .33)));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    frame.dispose();
    picture.dispose();
  });

  testWidgets('tap twice to drag releases on cancel and tap never starts later',
      (tester) async {
    final log = <String>[];
    await tester.pumpWidget(RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          HoldTapMoveGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                  HoldTapMoveGestureRecognizer>(
              () => HoldTapMoveGestureRecognizer(releaseOnLift: true), (r) {
            r.onHoldDragStart = (_) => log.add('down');
            r.onHoldDragEnd = (_) => log.add('up');
            r.onHoldDragCancel = () => log.add('cancel');
            r.onHoldDragUpdate = (_) => log.add('move');
          }),
          DoubleTapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
                  () => DoubleTapGestureRecognizer(),
                  (r) => r.onDoubleTap = () => log.add('double')),
        },
        child: const SizedBox.expand()));
    const pos = Offset(60, 60);
    Future<TestGesture> press() async {
      await tester.tapAt(pos);
      await tester.pump(const Duration(milliseconds: 90));
      return tester.startGesture(pos);
    }

    final quick = await press();
    await quick.up();
    await tester.pump(const Duration(milliseconds: 450));
    expect(log, ['double']);
    log.clear();
    final drag = await press();
    await drag.moveBy(const Offset(48, 0));
    await drag.cancel();
    await tester.pump(const Duration(milliseconds: 450));
    expect(log, ['down', 'move', 'cancel']);
    log.clear();
    final hold = await press();
    await tester.pump(const Duration(milliseconds: 350));
    await hold.up();
    expect(log, ['down', 'up']);
  });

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
