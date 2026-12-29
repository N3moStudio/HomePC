import 'dart:async';
import 'dart:math' show min;
import 'package:flutter/material.dart';
import 'package:qr_code_scanner/qr_code_scanner.dart';
import 'access.dart';

String? pairingName(String? data) {
  const prefix = 'homepc-v1:';
  if (data == null || !data.startsWith(prefix)) return null;
  return pcName(data.substring(prefix.length));
}

class ScanHomePc extends StatefulWidget {
  const ScanHomePc({super.key});

  @override
  State<ScanHomePc> createState() => _ScanHomePcState();
}

class _ScanHomePcState extends State<ScanHomePc> {
  final _cameraKey = GlobalKey();
  QRViewController? _controller;
  StreamSubscription<Barcode>? _codes;
  bool _done = false;
  String? _message;

  void _started(QRViewController controller) {
    _controller = controller;
    _codes = controller.scannedDataStream.listen((data) {
      if (!mounted || _done || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final name = pairingName(data.code);
      if (name == null) {
        if (_message == null) {
          setState(
              () => _message = 'Use the code shown by Home PC on Windows.');
        }
        return;
      }
      _done = true;
      Navigator.pop(context, name);
    });
  }

  @override
  void dispose() {
    _codes?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Widget _camera(BuildContext context, BoxConstraints bounds) {
    // iOS uses this square as the camera's scan region as well as the guide.
    final side = min(250.0, bounds.biggest.shortestSide * .9);
    return QRView(
      key: _cameraKey,
      onQRViewCreated: _started,
      formatsAllowed: const [BarcodeFormat.qrcode],
      onPermissionSet: (_, allowed) {
        if (!allowed && mounted) {
          setState(() =>
              _message = 'Camera access is off. Go back to enter the PC name.');
        }
      },
      overlay: QrScannerOverlayShape(
          cutOutSize: side,
          borderLength: min(40.0, side / 2),
          borderColor: const Color(0xff97ddc3),
          borderRadius: 16,
          borderWidth: 6),
    );
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return Scaffold(
      backgroundColor: const Color(0xff0b3039),
      appBar: AppBar(
        backgroundColor: const Color(0xff0b3039),
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        title: const Text('Scan your PC code',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18)),
      ),
      body: SafeArea(
        child: Flex(
          direction: landscape ? Axis.horizontal : Axis.vertical,
          children: [
            Expanded(
                flex: landscape ? 3 : 4,
                child: LayoutBuilder(builder: _camera)),
            Expanded(
              flex: 2,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                      _message ??
                          'Point your camera at the code in Home PC on Windows.',
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(color: Colors.white, fontSize: 16)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
