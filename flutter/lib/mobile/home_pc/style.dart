import 'dart:async';
import 'link.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'landscape.dart';

class HomeStyle {
  const HomeStyle(this.dark);
  factory HomeStyle.of(BuildContext context) =>
      HomeStyle(MediaQuery.platformBrightnessOf(context) == Brightness.dark);

  final bool dark;
  Color get page => Color(dark ? 0xff0d181a : 0xfff6f8f7);
  Color get panel => Color(dark ? 0xff182628 : 0xffffffff);
  Color get ink => Color(dark ? 0xffeff7f4 : 0xff102725);
  Color get secondary => Color(dark ? 0xffadc2bd : 0xff526864);
  Color get line => Color(dark ? 0xff324642 : 0xffdce6e2);
  Color get tint => Color(dark ? 0xff85e4be : 0xff006453);
  Color get onTint => Color(dark ? 0xff092b23 : 0xffffffff);
  Color get wash => Color(dark ? 0xff1a3a33 : 0xffe0f2eb);
  Color get warning => Color(dark ? 0xffffb89b : 0xff973a24);
  SystemUiOverlayStyle get overlay =>
      dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

  ThemeData get theme => buildTheme();

  ThemeData buildTheme({bool material3 = true}) => ThemeData(
        useMaterial3: material3,
        platform: TargetPlatform.iOS,
        colorScheme: ColorScheme.fromSeed(
                seedColor: tint,
                brightness: dark ? Brightness.dark : Brightness.light)
            .copyWith(
                primary: tint,
                onPrimary: onTint,
                surface: panel,
                onSurface: ink),
        scaffoldBackgroundColor: page,
        textSelectionTheme: TextSelectionThemeData(
            cursorColor: tint, selectionColor: tint.withOpacity(.22)),
        iconTheme: IconThemeData(color: ink),
        textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
                foregroundColor: tint,
                minimumSize: const Size(46, 46),
                textStyle: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600))),
      );
}

class MonitorArt extends StatelessWidget {
  final double width;
  const MonitorArt({super.key, required this.width});

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    final rim = Color(style.dark ? 0xff5d7676 : 0xff193336);
    return ExcludeSemantics(
        child: SizedBox(
            width: width,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DecoratedBox(
                  decoration: BoxDecoration(
                      color: rim,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                            color: const Color(0xff09382c)
                                .withOpacity(style.dark ? .36 : .16),
                            offset: const Offset(0, 9),
                            blurRadius: 24)
                      ]),
                  child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: ClipRRect(
                          borderRadius: BorderRadius.all(Radius.circular(10)),
                          child: AspectRatio(
                              aspectRatio: 360 / 192,
                              child: CustomPaint(painter: HomeLandscape()))))),
              Container(width: width * .145, height: width * .06, color: rim),
              Container(
                  width: width * .32,
                  height: 4,
                  decoration: BoxDecoration(
                      color: rim, borderRadius: BorderRadius.circular(3))),
            ])));
  }
}

class HomeStatus extends StatefulWidget {
  const HomeStatus({super.key, required this.query});
  final Future<PcLink> Function() query;

  @override
  State<HomeStatus> createState() => _HomeStatusState();
}

class _HomeStatusState extends State<HomeStatus> with WidgetsBindingObserver {
  Timer? _timer;
  PcLink? _status;
  int _request = 0;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _check();
    } else {
      _request++;
      _timer?.cancel();
      _checking = false;
    }
  }

  Future<void> _check() async {
    if (_checking || !mounted) return;
    _timer?.cancel();
    final stamp = ++_request;
    setState(() => _checking = true);
    PcLink result;
    try {
      result = await widget.query();
    } catch (_) {
      result = PcLink.offline;
    }
    if (!mounted || stamp != _request) return;
    setState(() {
      _status = result;
      _checking = false;
    });
    _timer =
        Timer(Duration(seconds: result == PcLink.online ? 45 : 15), _check);
  }

  @override
  Widget build(BuildContext context) {
    final s = HomeStyle.of(context);
    final label = switch (_status) {
      null => 'Checking connection',
      PcLink.online => 'Online',
      PcLink.offline => 'Offline or VPN disconnected',
      PcLink.unverified => 'Check PC certificate',
    };
    final color = _status == PcLink.online
        ? s.tint
        : _status == PcLink.unverified
            ? s.warning
            : s.secondary;
    return Center(
        child: Semantics(
            liveRegion: true,
            child: TextButton(
                onPressed: _checking ? null : _check,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.circle, size: 9, color: color),
                  const SizedBox(width: 7),
                  Flexible(
                      child: Text(_checking ? 'Checking connection' : label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: color,
                              fontSize: 14,
                              fontWeight: FontWeight.w600))),
                  const SizedBox(width: 7),
                  Icon(Icons.refresh_rounded, color: s.secondary, size: 17)
                ]))));
  }
}
