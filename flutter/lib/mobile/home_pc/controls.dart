import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'style.dart';

/// Only the pill intercepts taps. Its position is stored relative to the safe
/// area so rotating the phone never leaves a control offscreen.
class HomeDock extends StatefulWidget {
  const HomeDock(
      {super.key,
      required this.precise,
      required this.touch,
      required this.keyboard,
      required this.mode,
      required this.lens,
      required this.menu,
      required this.disconnect});
  final bool precise, touch;
  final VoidCallback? keyboard, mode, lens;
  final VoidCallback menu, disconnect;
  @override
  State<HomeDock> createState() => _HomeDockState();
}

class _HomeDockState extends State<HomeDock> {
  Offset _anchor = const Offset(.5, 1);
  bool _folded = false;

  Widget _button(String label, IconData icon, VoidCallback action,
      {bool active = false, bool danger = false}) {
    final style = HomeStyle.of(context);
    return SizedBox.square(
        dimension: 44,
        child: IconButton(
            tooltip: label,
            padding: EdgeInsets.zero,
            iconSize: 22,
            style: IconButton.styleFrom(
                backgroundColor: active ? style.wash : Colors.transparent,
                foregroundColor: danger
                    ? style.warning
                    : active
                        ? style.tint
                        : style.ink,
                shape: const CircleBorder()),
            icon: Icon(icon),
            onPressed: () {
              HapticFeedback.selectionClick();
              action();
            }));
  }

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    return LayoutBuilder(builder: (context, area) {
      final buttons = [
        if (widget.keyboard != null)
          _button('Keyboard', Icons.keyboard_outlined, widget.keyboard!),
        if (widget.lens != null)
          _button('Precision lens', Icons.zoom_in_rounded, widget.lens!,
              active: widget.precise),
        if (widget.mode != null)
          _button(
              widget.touch ? 'Use trackpad' : 'Use direct touch',
              widget.touch ? Icons.touch_app_outlined : Icons.mouse_outlined,
              widget.mode!),
        _button('More controls', Icons.more_horiz_rounded, widget.menu),
        _button(
            'Disconnect', Icons.power_settings_new_rounded, widget.disconnect,
            danger: true),
      ];
      const inset = 6.0;
      final columns =
          math.max(1, ((area.maxWidth - 2 * inset - 8) / 44).floor());
      final count = _folded ? 1 : buttons.length + 1;
      final width = math.min(count, columns) * 44.0 + 8;
      final height = (count / columns).ceil() * 44.0 + 8;
      final travelX = math.max(0.0, area.maxWidth - width - 2 * inset);
      final travelY = math.max(0.0, area.maxHeight - height - 2 * inset);
      return Stack(children: [
        Positioned(
            left: inset + travelX * _anchor.dx,
            top: inset + travelY * _anchor.dy,
            width: width,
            child: Material(
                elevation: 7,
                shadowColor: const Color(0x66000f12),
                color: style.panel,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                    side: BorderSide(color: style.line),
                    borderRadius: BorderRadius.circular(27)),
                child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Wrap(children: [
                      GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanUpdate: (d) => setState(() {
                                _anchor = Offset(
                                    travelX == 0
                                        ? _anchor.dx
                                        : (_anchor.dx + d.delta.dx / travelX)
                                            .clamp(0.0, 1.0),
                                    travelY == 0
                                        ? _anchor.dy
                                        : (_anchor.dy + d.delta.dy / travelY)
                                            .clamp(0.0, 1.0));
                              }),
                          child: _button(
                              _folded ? 'Show controls' : 'Hide controls',
                              _folded
                                  ? Icons.tune_rounded
                                  : Icons.drag_indicator_rounded,
                              () => setState(() => _folded = !_folded))),
                      if (!_folded) ...buttons,
                    ]))))
      ]);
    });
  }
}

/// Reuses the current video frame. Coordinates are display-relative pixels,
/// independent of phone pixel ratio, panning, and desktop scaling.
class HomeLens extends CustomPainter {
  const HomeLens(this.frame, this.pixel, this.screen, this.scale);
  final ui.Image frame;
  final Offset pixel, screen;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 100 ||
        scale <= 0 ||
        !pixel.isFinite ||
        pixel.dx < 0 ||
        pixel.dy < 0 ||
        pixel.dx >= frame.width ||
        pixel.dy >= frame.height) return;
    final radius = math.min(72.0, size.shortestSide * .20);
    final inset = radius + 14;
    final center =
        Offset(screen.dx > size.width / 2 ? inset : size.width - inset, inset);
    final bounds = Rect.fromCircle(center: center, radius: radius);
    final circle = Path()..addOval(bounds);
    canvas.drawShadow(circle, Colors.black87, 6, false);
    canvas.drawPath(circle, Paint()..color = const Color(0xff172422));
    canvas.save();
    canvas.clipPath(circle);
    canvas.translate(center.dx, center.dy);
    final zoom = math.max(2.0, scale * 2.8);
    canvas.scale(zoom);
    canvas.drawImage(frame, -pixel, Paint()..filterQuality = FilterQuality.low);
    canvas.restore();
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final outline in [true, false]) {
      pen.color = outline ? const Color(0xcc042c29) : const Color(0xff92ffe1);
      pen.strokeWidth = outline ? 4 : 2;
      canvas.drawOval(bounds, pen);
      for (final delta in const [
        Offset(0, 1),
        Offset(0, -1),
        Offset(1, 0),
        Offset(-1, 0)
      ]) {
        canvas.drawLine(center + delta * 5, center + delta * 13, pen);
      }
    }
  }

  @override
  bool shouldRepaint(HomeLens oldDelegate) =>
      oldDelegate.frame != frame ||
      oldDelegate.pixel != pixel ||
      oldDelegate.screen != screen ||
      oldDelegate.scale != scale;
}
