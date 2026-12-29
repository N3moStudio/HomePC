import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'access.dart';
import 'style.dart';
import 'link.dart';
import 'scan.dart';

class HomePcPage extends StatefulWidget {
  final Future<void> Function(BuildContext, String, String?) launch;
  final Future<void> Function(String) removePeer;
  final Future<PcLink> Function(String)? probe;
  const HomePcPage(
      {required this.launch, required this.removePeer, this.probe, super.key});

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
    HapticFeedback.selectionClick();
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
      builder: (ctx) => Theme(
          data: HomeStyle.of(ctx).theme,
          child: AlertDialog(
            title: const Text('Forget Home PC?'),
            content: const Text(
                'This removes the address and any saved password from this iPhone. Your PC settings stay the same.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Forget PC',
                      style: TextStyle(color: Colors.red))),
            ],
          )),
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
    final look = HomeStyle.of(context);
    showModalBottomSheet<void>(
        context: context,
        backgroundColor: look.panel,
        useSafeArea: true,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (ctx) => Theme(
            data: HomeStyle.of(ctx).theme,
            child: SafeArea(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text('Connect your PC',
                                    style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -.7,
                                        color: look.ink))),
                            IconButton(
                                onPressed: () => Navigator.pop(ctx),
                                tooltip: 'Close',
                                icon: const Icon(Icons.close_rounded)),
                          ]),
                          for (final (num, title, description) in const [
                            (
                              '1',
                              'Connect Tailscale',
                              'Sign in on both devices. Choose VPN On Demand for Wi-Fi and cellular on iPhone. On Windows, turn on Run unattended.'
                            ),
                            (
                              '2',
                              'Prepare Windows',
                              'Open Home PC on your computer. Follow the three checks to install RustDesk, limit access to your iPhone and enable the private link. Keep your PC awake.'
                            ),
                            (
                              '3',
                              'Pair once',
                              'Scan the code shown on Windows. Check the PC name, tap Connect and enter your RustDesk password. You can save it with Face ID or Touch ID.'
                            ),
                          ])
                            Padding(
                                padding: const EdgeInsets.only(top: 22),
                                child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      CircleAvatar(
                                          radius: 15,
                                          backgroundColor: look.wash,
                                          child: Text(num,
                                              style: TextStyle(
                                                  fontSize: 15,
                                                  color: look.tint,
                                                  fontWeight:
                                                      FontWeight.bold))),
                                      const SizedBox(width: 14),
                                      Expanded(
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            Text(title,
                                                style: TextStyle(
                                                    fontSize: 17,
                                                    fontWeight: FontWeight.w600,
                                                    color: look.ink)),
                                            const SizedBox(height: 5),
                                            Text(description,
                                                style: TextStyle(
                                                    height: 1.42,
                                                    fontSize: 15,
                                                    color: look.secondary))
                                          ]))
                                    ])),
                          const SizedBox(height: 22),
                          Text(
                              'Online means the private link responded. Windows may still need you to sign in.',
                              style: TextStyle(
                                  color: look.secondary,
                                  fontSize: 14,
                                  height: 1.4)),
                          const SizedBox(height: 10),
                          TextButton(
                              onPressed: () => showLicensePage(
                                  context: ctx,
                                  applicationName: 'Home PC',
                                  applicationLegalese:
                                      'Based on RustDesk • AGPL-3.0'),
                              child: const Text('About & licenses')),
                        ])))));
  }

  @override
  Widget build(BuildContext context) {
    final s = HomeStyle.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
        value: s.overlay,
        child: Theme(
            data: s.theme,
            child: Scaffold(
                backgroundColor: s.page,
                body: SafeArea(child: LayoutBuilder(builder: (context, bounds) {
                  if (!_loaded) {
                    return Center(
                        child: _busy
                            ? CircularProgressIndicator(color: s.tint)
                            : SingleChildScrollView(
                                padding: const EdgeInsets.all(28),
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.lock_outline_rounded,
                                          color: s.tint, size: 34),
                                      const SizedBox(height: 16),
                                      Text(_error!,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              color: s.ink, fontSize: 17)),
                                      const SizedBox(height: 16),
                                      FilledButton(
                                          onPressed: _retry,
                                          child: const Text('Retry'))
                                    ])));
                  }
                  final host = _saved;
                  final empty = _input.text.trim().isEmpty;
                  final scan = host == null && empty;
                  final (icon, action) = switch ((scan, _locked, _touchID)) {
                    (true, _, _) => (
                        Icons.qr_code_scanner_rounded,
                        'Scan pairing code'
                      ),
                    (_, true, true) => (
                        Icons.fingerprint_rounded,
                        'Connect with Touch ID'
                      ),
                    (_, true, false) => (
                        Icons.face_rounded,
                        'Connect with Face ID'
                      ),
                    _ => (Icons.arrow_forward_rounded, 'Connect'),
                  };
                  final compact = bounds.maxHeight < 650;
                  final description =
                      TextStyle(color: s.secondary, fontSize: 16, height: 1.45);
                  return SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Center(
                          child: ConstrainedBox(
                              constraints: BoxConstraints(
                                  maxWidth: 480, minHeight: bounds.maxHeight),
                              child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(24, 6, 24, 10),
                                  child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Row(children: [
                                          Icon(Icons.devices_rounded,
                                              color: s.tint, size: 23),
                                          const SizedBox(width: 9),
                                          Expanded(
                                              child: Text('Home PC',
                                                  style: TextStyle(
                                                      fontSize: 18,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: -.5,
                                                      color: s.ink))),
                                          IconButton(
                                              tooltip: 'Setup help',
                                              onPressed: _help,
                                              style: IconButton.styleFrom(
                                                  backgroundColor: s.panel,
                                                  foregroundColor: s.secondary),
                                              icon: const Icon(
                                                  Icons.question_mark_rounded,
                                                  size: 19))
                                        ]),
                                        Column(children: [
                                          SizedBox(height: compact ? 12 : 28),
                                          if (bounds.maxHeight > 450) ...[
                                            MonitorArt(
                                                width: compact
                                                    ? 142
                                                    : host == null
                                                        ? 198
                                                        : 228),
                                            SizedBox(height: compact ? 22 : 34),
                                          ],
                                          Text(
                                              host?.split('.').first ??
                                                  'Add your PC',
                                              textAlign: TextAlign.center,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                  fontSize: compact ? 30 : 36,
                                                  height: 1.1,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: -1.25,
                                                  color: s.ink)),
                                          const SizedBox(height: 10),
                                          if (host != null) ...[
                                            Text(host,
                                                textAlign: TextAlign.center,
                                                style: description),
                                            if (!_busy && widget.probe != null)
                                              HomeStatus(
                                                  key: ValueKey(host),
                                                  query: () =>
                                                      widget.probe!(host))
                                          ] else
                                            Text(
                                                'Scan the code on Windows or enter your Tailscale PC name.',
                                                textAlign: TextAlign.center,
                                                style: description),
                                          SizedBox(height: compact ? 18 : 30),
                                        ]),
                                        Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              if (host == null) ...[
                                                TextField(
                                                    controller: _input,
                                                    enabled: !_busy,
                                                    autocorrect: false,
                                                    enableSuggestions: false,
                                                    keyboardType:
                                                        TextInputType.url,
                                                    textInputAction:
                                                        TextInputAction.go,
                                                    onSubmitted: (_) => _open(),
                                                    onChanged: (v) {
                                                      if (v.trim().isEmpty !=
                                                              scan ||
                                                          _error != null) {
                                                        setState(() =>
                                                            _error = null);
                                                      }
                                                    },
                                                    style: TextStyle(
                                                        fontSize: 16,
                                                        color: s.ink),
                                                    decoration: InputDecoration(
                                                        contentPadding:
                                                            const EdgeInsets.symmetric(
                                                                horizontal: 17,
                                                                vertical: 18),
                                                        prefixIcon: scan
                                                            ? Icon(Icons.computer_rounded,
                                                                size: 21,
                                                                color:
                                                                    s.secondary)
                                                            : null,
                                                        suffixIcon: scan
                                                            ? null
                                                            : IconButton(
                                                                tooltip:
                                                                    'Scan PC code',
                                                                onPressed: _busy
                                                                    ? null
                                                                    : _scan,
                                                                icon: Icon(Icons.qr_code_scanner_rounded,
                                                                    color: s
                                                                        .tint)),
                                                        hintText:
                                                            'desktop.tail123.ts.net',
                                                        hintStyle: TextStyle(
                                                            fontSize: 15,
                                                            color: s.secondary),
                                                        filled: true,
                                                        fillColor: s.panel,
                                                        enabledBorder: OutlineInputBorder(
                                                            borderRadius: BorderRadius.circular(16),
                                                            borderSide: BorderSide(color: s.line)),
                                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)))),
                                                if (!scan)
                                                  Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 9),
                                                      child: Text(
                                                          'Check the name against your PC before you connect.',
                                                          style: TextStyle(
                                                              color:
                                                                  s.secondary,
                                                              fontSize: 14,
                                                              height: 1.3))),
                                                const SizedBox(height: 12),
                                              ],
                                              if (_error != null)
                                                Semantics(
                                                    liveRegion: true,
                                                    child: Padding(
                                                        padding: const EdgeInsets
                                                            .only(bottom: 14),
                                                        child: Text(_error!,
                                                            textAlign: TextAlign
                                                                .center,
                                                            style: TextStyle(
                                                                color:
                                                                    s.warning,
                                                                height: 1.35,
                                                                fontSize:
                                                                    15)))),
                                              FilledButton(
                                                  style: FilledButton.styleFrom(
                                                      minimumSize:
                                                          const Size(0, 58),
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 16,
                                                          vertical: 16),
                                                      backgroundColor: s.tint,
                                                      foregroundColor: s.onTint,
                                                      shape:
                                                          RoundedRectangleBorder(
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          16))),
                                                  onPressed: _busy
                                                      ? null
                                                      : scan
                                                          ? _scan
                                                          : _open,
                                                  child: Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        if (_busy)
                                                          const SizedBox.square(
                                                              dimension: 18,
                                                              child:
                                                                  CircularProgressIndicator(
                                                                      strokeWidth:
                                                                          2))
                                                        else
                                                          Icon(icon, size: 22),
                                                        const SizedBox(
                                                            width: 10),
                                                        Flexible(
                                                            child: Text(
                                                                _busy
                                                                    ? 'Connecting…'
                                                                    : action,
                                                                textAlign:
                                                                    TextAlign
                                                                        .center,
                                                                style: const TextStyle(
                                                                    fontSize:
                                                                        17,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                    letterSpacing:
                                                                        -.25))),
                                                      ])),
                                              const SizedBox(height: 8),
                                              TextButton(
                                                  onPressed: _busy
                                                      ? null
                                                      : host == null
                                                          ? _help
                                                          : _forget,
                                                  child: Text(
                                                      host == null
                                                          ? 'Show setup steps'
                                                          : 'Forget this PC',
                                                      style: TextStyle(
                                                          fontSize: 15,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                          color: s.secondary))),
                                            ]),
                                      ])))));
                })))));
  }
}
