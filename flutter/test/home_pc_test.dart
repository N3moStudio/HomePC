import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/mobile/home_pc/access.dart';
import 'package:flutter_hbb/mobile/home_pc/controls.dart';
import 'package:flutter_hbb/mobile/home_pc/link.dart';
import 'package:flutter_hbb/mobile/home_pc/gestures.dart';
import 'package:flutter_hbb/mobile/home_pc/home.dart';
import 'package:flutter_hbb/mobile/home_pc/scan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_code_scanner/qr_code_scanner.dart';

void main() {
  uiTests();
  final sample = Platform.environment['HOMEPC_PAIRING_FILE'];
  if (sample != null) {
    testWidgets('the QR decoded on Windows opens the expected TLS endpoint',
        (tester) async {
      final payload = File(sample).readAsStringSync();
      final name = pairingName(payload);
      expect(name, 'atlas.tail123.ts.net');
      final access = HomeAccess();
      expect(await access.begin(name!), isNull);
      expect(access.id, 'atlas.tail123.ts.net:8443');
      access.end();
    });
  }

  testWidgets('a failed profile read blocks pairing until Retry succeeds',
      (tester) async {
    var reads = 0;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(HomeAccess.channel, (call) async {
      expect(call.method, 'load');
      reads++;
      if (reads == 1) throw PlatformException(code: 'unavailable');
      if (reads == 2) return {'host': 'invalid', 'protected': true};
      return {'host': 'atlas.tail123.ts.net', 'protected': true};
    });
    await tester.pumpWidget(MaterialApp(
      home: HomePcPage(
        launch: (_, __, ___) async => fail('Unexpected session'),
        removePeer: (_) async => fail('Unexpected removal'),
      ),
    ));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Connect'), findsNothing);
      expect(find.text('Scan pairing code'), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
    }
    expect(find.text('atlas.tail123.ts.net'), findsOneWidget);
    expect(find.text('Connect with Face ID'), findsOneWidget);
  });

  testWidgets('switching apps during biometric unlock prevents a session',
      (tester) async {
    final approval = Completer<String>();
    var prompts = 0;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(HomeAccess.channel, (call) async {
      if (call.method == 'load') {
        return {
          'host': 'atlas.tail123.ts.net',
          'protected': true,
          'touchID': true
        };
      }
      expect(call.method, 'unlock');
      prompts++;
      return approval.future;
    });
    await tester.pumpWidget(MaterialApp(
      home: HomePcPage(
        launch: (_, __, ___) async => fail('Started a background session'),
        removePeer: (_) async {},
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect with Touch ID'));
    await tester.tap(find.text('Connect with Touch ID'));
    await tester.pump();
    expect(prompts, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    approval.complete('test-only');
    await tester.pumpAndSettle();
    expect(find.text('Connect with Touch ID'), findsOneWidget);
  });

  test('only a full Tailscale device name can start a connection', () {
    expect(pcName(' DESK-1.tail123.ts.net. '), 'desk-1.tail123.ts.net');
    for (final input in [
      'desk',
      '100.74.9.1',
      'desk.ts.net',
      'x.y.ts.net:21118',
      'desk.tail123.ts.net.example.org',
      '-desk.tail123.ts.net',
      'user@desk.tail123.ts.net',
      'desk.tail123.ts.net/r'
    ]) {
      expect(pcName(input), isNull);
    }
  });

  test('pairing codes carry only a PC name', () {
    expect(
        pairingName('homepc-v1:atlas.tail123.ts.net'), 'atlas.tail123.ts.net');
    for (final code in [
      null,
      'atlas.tail123.ts.net',
      'config=anything',
      'homepc-v1:https://atlas.tail123.ts.net',
      'homepc-v1:atlas.tail123.ts.net?password=anything'
    ]) {
      expect(pairingName(code), isNull);
    }
  });

  testWidgets('the scan frame fits after rotation and Connect stays tappable',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(HomeAccess.channel, (_) async => null);
    late MethodChannel camera;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views,
        (call) async {
      if (call.method == 'create') {
        camera = MethodChannel(
            'net.touchcapture.qr.flutterqr/qrview_${call.arguments['id']}');
        messenger.setMockMethodCallHandler(camera, (_) async => null);
      }
      return null;
    });
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: HomePcPage(
        launch: (_, id, __) async => opened.add(id),
        removePeer: (_) async {},
      ),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Scan pairing code'));
    await tester.tap(find.text('Scan pairing code'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(568, 320);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    final view = find.byType(QRView);
    final frame = tester.widget<QRView>(view).overlay!;
    expect(frame.cutOutHeight,
        lessThanOrEqualTo(tester.getSize(view).shortestSide));
    final code = sample == null
        ? 'homepc-v1:atlas.tail123.ts.net'
        : File(sample).readAsStringSync();
    await messenger.handlePlatformMessage(
        camera.name,
        const StandardMethodCodec().encodeMethodCall(
            MethodCall('onRecognizeQR', {'type': 'QR_CODE', 'code': code})),
        (_) {});
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.text('atlas.tail123.ts.net'), findsOneWidget);
    await tester.ensureVisible(find.text('Connect'));
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(opened, ['atlas.tail123.ts.net:8443']);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('scroll, pan and pinch stay separate even if direction changes', () {
    final gesture = TwoFingerMotion();
    final events = <int>[];
    for (var i = 0; i < 20; i++) {
      gesture.reset();
      expect(gesture.update(1.08, 0, 18, events.add), TwoFingerIntent.zoom);
      expect(gesture.update(1, 0, 50, events.add), TwoFingerIntent.zoom);
      gesture.reset();
      expect(gesture.update(1, 15, 1, events.add), TwoFingerIntent.pan);
      gesture.update(1, 0, 20, events.add);
      expect(events, isEmpty);
      gesture.reset();
      gesture.update(1, 0, 4, events.add);
      gesture.update(1, 0, 9, events.add);
      gesture.update(1.20, 0, 12, events.add);
      gesture.update(1, 0, -14, events.add);
      expect(events, [1, 1, -1]);
      events.clear();
    }
  });

  testWidgets(
      'failed or unrelated sessions never save. Manual login saves only a name',
      (tester) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(HomeAccess.channel, (call) async {
      calls.add(call);
      return null;
    });
    final access = HomeAccess();
    await access.begin('test.tail1.ts.net');
    access.manualLogin('fake-password', true);
    await access.onFrame('different.tail1.ts.net:8443');
    access.end();
    await access.onFrame(access.id);
    expect(calls, isEmpty);
    await access.load();
    await access.begin('test.tail1.ts.net');
    access.manualLogin('manual-only', false);
    await access.onFrame(access.id);
    expect(calls.last.arguments, {'host': 'test.tail1.ts.net', 'secret': null});
  });

  testWidgets('local approval after a rejection cannot save a wrong password',
      (tester) async {
    final writes = <dynamic>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(HomeAccess.channel, (call) async {
      if (call.method == 'save') writes.add(call.arguments['secret']);
      return null;
    });
    final access = HomeAccess();
    await access.begin('atlas.tail123.ts.net');
    access.manualLogin('rejected', true);
    access.rejectPassword();
    await access.onFrame(access.id);
    expect(writes, [null]);
    await access.begin('atlas.tail123.ts.net');
    access.manualLogin('rejected', true);
    access.rejectPassword();
    access.manualLogin('replacement', true);
    await access.onFrame(access.id);
    expect(writes, [null, 'replacement']);
  });

  testWidgets('pair, cancel authentication, reconnect and forget the PC',
      (tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, dynamic>? stored;
    bool cancel = true;
    final opened = <String?>[];
    String? removed;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(HomeAccess.channel, (call) async {
      switch (call.method) {
        case 'load':
          return stored;
        case 'save':
          expect(call.arguments['secret'], 'test-only');
          stored = {'host': call.arguments['host'], 'protected': true};
          return null;
        case 'unlock':
          if (cancel) throw PlatformException(code: 'cancelled');
          return 'test-only';
        case 'forget':
          stored = null;
          return null;
        default:
          fail('Unexpected operation');
      }
    });
    await tester.pumpWidget(MaterialApp(
        home: HomePcPage(launch: (_, id, secret) async {
      expect(id, 'atlas.tail123.ts.net:8443');
      opened.add(secret);
      if (secret == null) homeAccess.manualLogin('test-only', true);
      await homeAccess.onFrame(id);
    }, removePeer: (id) async {
      removed = id;
    })));
    await tester.pumpAndSettle();
    Future<void> press(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    expect(find.text('Scan pairing code'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'desk');
    await tester.pumpAndSettle();
    await press('Connect');
    expect(opened, isEmpty);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('Scan pairing code'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'atlas.tail123.ts.net');
    await tester.pumpAndSettle();
    await press('Connect');
    expect(opened, [null]);
    await press('Connect with Face ID');
    expect(opened, [null]);
    cancel = false;
    await press('Connect with Face ID');
    expect(opened, [null, 'test-only']);
    await press('Forget this PC');
    await press('Forget PC');
    expect(removed, 'atlas.tail123.ts.net:8443');
    expect(find.text('Add your PC'), findsOneWidget);
    expect(find.text('Scan pairing code'), findsOneWidget);
    await press('Show setup steps');
    expect(find.text('Connect your PC'), findsOneWidget);
  });
}

// Called by the iOS Simulator harness. Unlike the VM tests this uses the
// real Swift channel. No RustDesk password or network connection is needed.
void registerSimulatorFlow(String payload) {
  testWidgets('pair the Windows sample and forget it via the native iOS vault',
      (tester) async {
    final host = pairingName(payload);
    expect(host, 'atlas.tail123.ts.net');
    await homeAccess.forget();
    String? endpoint;
    String? removed;
    await tester.pumpWidget(MaterialApp(
      home: HomePcPage(
        probe: (_) async => PcLink.online,
        launch: (_, id, secret) async {
          expect(secret, isNull);
          endpoint = id;
          await homeAccess.onFrame(id);
        },
        removePeer: (id) async => removed = id,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), host!);
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(endpoint, 'atlas.tail123.ts.net:8443');
    final readBack = HomeAccess();
    await readBack.load();
    expect(readBack.host, host);
    expect(readBack.protected, isFalse);
    expect(find.text('Online'), findsOneWidget);
    await tester.ensureVisible(find.text('Forget this PC'));
    await tester.tap(find.text('Forget this PC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forget PC'));
    await tester.pumpAndSettle();
    expect(removed, endpoint);
    await readBack.load();
    expect(readBack.host, isNull);
    expect(find.text('Add your PC'), findsOneWidget);
    await checkDock(tester);
  });
}

Future<void> checkDock(WidgetTester tester) async {
  final events = <String>[];
  await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: SafeArea(
              child: HomeDock(
                  precise: false,
                  touch: false,
                  keyboard: () => events.add('keyboard'),
                  mode: () => events.add('touch'),
                  lens: () => events.add('lens'),
                  menu: () => events.add('menu'),
                  disconnect: () => events.add('disconnect'))))));
  await tester.pumpAndSettle();
  for (final key in [
    'Keyboard',
    'Use direct touch',
    'Precision lens',
    'More controls',
    'Hide controls'
  ]) {
    await tester.tap(find.byTooltip(key));
    await tester.pumpAndSettle();
  }
  expect(find.byTooltip('Keyboard'), findsNothing);
  await tester.drag(find.byTooltip('Show controls'), const Offset(-125, -135));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Show controls'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Disconnect'));
  await tester.pumpAndSettle();
  expect(events, ['keyboard', 'touch', 'lens', 'menu', 'disconnect']);
}

void uiTests() {
  testWidgets('floating controls stay reachable after dragging and folding',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await checkDock(tester);
    tester.view.physicalSize = const Size(568, 320);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Keyboard').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Disconnect').hitTestable(), findsOneWidget);
  });
}
