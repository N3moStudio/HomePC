import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'access.dart';
import 'landscape.dart';
import 'scan.dart';

const _ink = Color(0xff0b3039);
const _muted = Color(0xff476464);
const _green = Color(0xff06675e);
const _paper = Color(0xfff5f7f4);
const _serve =
    'tailscale serve --bg --tls-terminated-tcp=8443 tcp://127.0.0.1:21118';

class HomePcPage extends StatefulWidget {
  final Future<void> Function(BuildContext, String, String?) launch;
  final Future<void> Function(String) removePeer;
  const HomePcPage({required this.launch, required this.removePeer, super.key});

  @override
  State<HomePcPage> createState() => _HomePcPageState();
}

class _HomePcPageState extends State<HomePcPage> with WidgetsBindingObserver {
  final _input = TextEditingController();
  bool _busy = true;
  bool _loaded = false;
  bool _left = false;
  String? _error;
  String? _saved;
  bool _locked = false;
  bool _touchID = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _left = true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await homeAccess.load();
      if (!mounted) return;
      _loaded = true;
      _saved = homeAccess.host;
      _locked = homeAccess.protected;
      _touchID = homeAccess.touchID;
      if (_saved != null) _input.clear();
      _error ??= homeAccess.message;
      homeAccess.message = null;
    } on PlatformException {
      _loaded = false;
      _error =
          'Could not read your saved PC. Unlock your iPhone and try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _retry() {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    _load();
  }

  Future<void> _scan() async {
    if (_busy || ModalRoute.of(context)?.isCurrent != true) return;
    FocusScope.of(context).unfocus();
    final name = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const ScanHomePc()));
    if (!mounted || name == null || _busy || _saved != null) return;
    _input.text = name;
    setState(() => _error = null);
  }

  Future<void> _open() async {
    if (_busy) return;
    final host = _saved ?? pcName(_input.text);
    if (host == null) {
      setState(
          () => _error = 'Enter the full PC name, like desk.tail123.ts.net.');
      return;
    }
    FocusScope.of(context).unfocus();
    _left = false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final password = await homeAccess.begin(host);
      if (!mounted || _left) return;
      await widget.launch(context, homeAccess.id, password);
    } on PlatformException catch (e) {
      if (e.code != 'cancelled') {
        _error =
            'Could not unlock this PC. Forget it and pair again to reset sign-in.';
      }
    } finally {
      homeAccess.end();
      if (mounted) await _load();
    }
  }

  Future<void> _forget() async {
    if (_busy || _saved == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Forget Home PC?'),
        content: const Text(
            'This removes the address and any saved password from this iPhone. Your PC settings stay the same.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child:
                  const Text('Forget PC', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = homeAccess.id;
      await homeAccess.forget();
      await widget.removePeer(id);
    } on PlatformException {
      _error = 'Could not remove this PC. Please try again.';
    } finally {
      if (mounted) await _load();
    }
  }

  void _help() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _paper,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 6, 24, 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Connect your PC',
              style: TextStyle(
                  fontSize: 26, color: _ink, fontWeight: FontWeight.w700)),
          for (final step in const [
            (
              '1   Join Tailscale',
              'Sign in on both devices. On iPhone, turn on VPN On Demand for Wi-Fi and cellular. On Windows, enable Run unattended.'
            ),
            (
              '2   Prepare RustDesk',
              'Install on Windows and set a unique permanent password. In Security, allow only 127.0.0.1 in IP whitelisting. Enable Direct IP access on port 21118. Block external access to that port.'
            ),
            (
              '3   Set up private access',
              'Allow only your iPhone to reach this PC on TCP 8443 in Tailscale. Enable MagicDNS and HTTPS. The PC’s full DNS name appears in public certificate logs. Run this in PowerShell on the PC.'
            ),
          ]) ...[
            const SizedBox(height: 20),
            Text(step.$1,
                style: const TextStyle(
                    fontSize: 17, color: _ink, fontWeight: FontWeight.bold)),
            const SizedBox(height: 5),
            Text(step.$2,
                style:
                    const TextStyle(fontSize: 15, height: 1.38, color: _muted)),
          ],
          const SizedBox(height: 12),
          const SelectableText(_serve,
              style: TextStyle(
                  fontFamily: 'monospace', fontSize: 14, color: _ink)),
          TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(const ClipboardData(text: _serve));
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Command copied')));
                }
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy command'),
              style: TextButton.styleFrom(foregroundColor: _green)),
          const Text(
              'Open Home PC on Windows and click Refresh. Scan its code or type the full name ending in .ts.net without the port. Keep Windows awake and online.',
              style: TextStyle(fontSize: 15, height: 1.38, color: _muted)),
          const SizedBox(height: 18),
          TextButton(
              onPressed: () => showLicensePage(
                  context: ctx,
                  applicationName: 'Home PC',
                  applicationLegalese: 'Based on RustDesk • AGPL-3.0'),
              child: const Text('About & licenses',
                  style: TextStyle(color: _green))),
        ]),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return Scaffold(
        backgroundColor: _paper,
        body: SafeArea(
          child: Center(
            child: _busy
                ? const CircularProgressIndicator(color: _green)
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(28),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.lock_outline, color: _green, size: 36),
                      const SizedBox(height: 16),
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: _ink, fontSize: 17)),
                      const SizedBox(height: 18),
                      FilledButton(
                          style:
                              FilledButton.styleFrom(backgroundColor: _green),
                          onPressed: _retry,
                          child: const Text('Retry')),
                    ]),
                  ),
          ),
        ),
      );
    }
    final saved = _saved != null;
    final scan = !saved && _input.text.trim().isEmpty;
    final (icon, action) = switch ((scan, _locked, _touchID)) {
      (true, _, _) => (Icons.qr_code_scanner_rounded, 'Scan pairing code'),
      (_, true, true) => (Icons.fingerprint_rounded, 'Connect with Touch ID'),
      (_, true, false) => (Icons.face_rounded, 'Connect with Face ID'),
      _ => (Icons.arrow_forward_rounded, 'Connect'),
    };
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _paper,
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    const Icon(Icons.devices_rounded, size: 26, color: _green),
                    const SizedBox(width: 10),
                    const Expanded(
                        child: Text('Home PC',
                            style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.7,
                                color: _ink))),
                    IconButton(
                        tooltip: 'Setup help',
                        onPressed: _help,
                        icon: const Icon(Icons.help_outline_rounded,
                            color: _green, size: 25)),
                  ]),
                  const SizedBox(height: 22),
                  DecoratedBox(
                    decoration: BoxDecoration(
                        color: _ink, borderRadius: BorderRadius.circular(26)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const ClipRRect(
                              borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(26)),
                              child: AspectRatio(
                                  aspectRatio: 360 / 192,
                                  child:
                                      CustomPaint(painter: HomeLandscape()))),
                          Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(22, 10, 22, 24),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        saved
                                            ? 'MY COMPUTER'
                                            : 'FIRST CONNECTION',
                                        style: const TextStyle(
                                            color: Color(0xff97ddc3),
                                            fontSize: 11.5,
                                            letterSpacing: 1.7,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 6),
                                    Text(
                                        saved
                                            ? _saved!.split('.').first
                                            : 'Add your PC',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 30,
                                            height: 1.14,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -1)),
                                    const SizedBox(height: 8),
                                    Text(
                                        _saved ??
                                            'Scan the code in Home PC on Windows or type the Tailscale name below.',
                                        style: const TextStyle(
                                            fontSize: 15.5,
                                            color: Color(0xffcbdfdd),
                                            height: 1.36)),
                                  ])),
                        ]),
                  ),
                  const SizedBox(height: 26),
                  if (!saved) ...[
                    const Text('Tailscale PC name',
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                            color: _ink)),
                    const SizedBox(height: 9),
                    TextField(
                        controller: _input,
                        enabled: !_busy,
                        autocorrect: false,
                        enableSuggestions: false,
                        maxLines: 5,
                        minLines: 1,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.go,
                        onSubmitted: (_) => _open(),
                        onChanged: (value) {
                          if (value.trim().isEmpty != scan || _error != null) {
                            setState(() => _error = null);
                          }
                        },
                        cursorColor: _green,
                        style: const TextStyle(color: _ink, fontSize: 16),
                        decoration: InputDecoration(
                            suffixIcon: scan
                                ? null
                                : IconButton(
                                    tooltip: 'Scan PC code',
                                    onPressed: _busy ? null : _scan,
                                    icon: const Icon(
                                        Icons.qr_code_scanner_rounded,
                                        color: _green)),
                            hintText: 'desktop.tail123.ts.net',
                            hintStyle:
                                const TextStyle(color: Color(0xff708785)),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(15)),
                            enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(15),
                                borderSide:
                                    const BorderSide(color: Color(0xffbdceca))),
                            focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(15),
                                borderSide:
                                    const BorderSide(color: _green, width: 2)),
                            filled: true,
                            fillColor: Colors.white)),
                    if (!scan) ...[
                      const SizedBox(height: 8),
                      const Text(
                          'Check the name against your PC before you connect.',
                          style: TextStyle(color: _muted, fontSize: 14)),
                    ],
                    const SizedBox(height: 15),
                  ],
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(_error!,
                            style: const TextStyle(
                                fontSize: 14, color: Color(0xff9a371f)),
                            semanticsLabel: _error)),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: _green,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 58),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16))),
                    onPressed: _busy ? null : (scan ? _scan : _open),
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 19,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(icon),
                    label: Text(_busy ? 'Please wait…' : action,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 13),
                  Center(
                      child: TextButton(
                          style: TextButton.styleFrom(foregroundColor: _green),
                          onPressed: _busy
                              ? null
                              : saved
                                  ? _forget
                                  : _help,
                          child: Text(
                              saved ? 'Forget this PC' : 'Show setup steps',
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w600)))),
                ]),
          ),
        ))),
      ),
    );
  }
}
