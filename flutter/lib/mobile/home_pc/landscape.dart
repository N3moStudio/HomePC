import 'dart:math' as math;
import 'package:flutter/material.dart';

class HomeLandscape extends CustomPainter {
  const HomeLandscape();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 192);
    final brush = Paint()..isAntiAlias = true;
    const sky = Rect.fromLTWH(0, 0, 360, 192);
    brush.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xff154758),
        Color(0xff78bbad),
        Color(0xffffda95),
        Color(0xff437779)
      ],
      stops: [0, .43, .63, 1],
    ).createShader(sky);
    canvas.drawRect(sky, brush);
    brush.shader = null;
    final rand = math.Random(11);
    for (var n = 0; n < 55; n++) {
      canvas.drawCircle(Offset(rand.nextDouble() * 360, rand.nextDouble() * 68),
          rand.nextDouble() * .85, brush..color = const Color(0xaafffff3));
    }
    const sun = Offset(215, 88);
    brush.shader =
        const RadialGradient(colors: [Color(0xffffd694), Color(0x00ffd086)])
            .createShader(Rect.fromCircle(center: sun, radius: 69));
    canvas.drawCircle(sun, 69, brush);
    brush.shader = null;
    canvas.drawCircle(sun, 23, brush..color = const Color(0xffffedbc));
    void ridge(int color, List<double> points, double base) {
      final shape = Path()..moveTo(0, base);
      for (int i = 0; i < points.length; i += 2) {
        shape.lineTo(points[i], points[i + 1]);
      }
      shape.lineTo(360, base);
      canvas.drawPath(shape..close(), brush..color = Color(color));
    }

    ridge(
        0xff588b87,
        [
          0,
          93,
          52,
          52,
          91,
          77,
          112,
          68,
          140,
          86,
          176,
          103,
          188,
          98,
          203,
          103,
          260,
          82,
          284,
          67,
          330,
          84,
          360,
          65
        ],
        128);
    ridge(
        0xff346976,
        [
          0,
          65,
          43,
          83,
          56,
          78,
          125,
          104,
          157,
          102,
          209,
          121,
          264,
          98,
          300,
          94,
          360,
          60
        ],
        128);
    ridge(
        0xff204f5a,
        [
          0,
          88,
          42,
          97,
          56,
          91,
          75,
          99,
          116,
          110,
          134,
          116,
          161,
          120,
          181,
          124,
          225,
          125,
          268,
          111,
          310,
          105,
          360,
          84
        ],
        129);
    const lake = Rect.fromLTWH(0, 128, 360, 64);
    brush.shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xff7dbeb2), Color(0xff266272)]).createShader(lake);
    canvas.drawRect(lake, brush);
    brush.shader = null;
    for (var i = 0; i < 36; i++) {
      final y = 129 + rand.nextDouble() * 59;
      final x = 215 + (rand.nextDouble() - .5) * (y - 104);
      final len = rand.nextDouble() * 17;
      canvas.drawLine(Offset(x - len, y), Offset(x + len, y),
          brush..color = const Color(0x8effe3ad));
    }
    void tree(double x, double y, double h, int color) {
      final path = Path()..moveTo(x, y - h);
      for (final a in [1, -1]) {
        path.moveTo(x, y - h);
        for (var i = 1; i <= 4; i++) {
          path.lineTo(x + a * h * (.06 + .019 * i), y - h * (.9 - .225 * i));
          path.lineTo(x + a * h * .026 * i, y - h * (1.03 - .225 * i));
        }
        path.lineTo(x, y);
      }
      canvas.drawPath(path, brush..color = Color(color));
    }

    for (int i = 0; i < 100; i++) {
      final x = rand.nextDouble() * 360;
      final d = (x - 187).abs();
      if (d > 55) {
        tree(x, 129 - d * .04, rand.nextDouble() * (d - 48) * .23 + 5,
            0xff204f5a);
      }
    }
    ridge(
        0xff103941,
        [
          0,
          116,
          59,
          136,
          131,
          141,
          171,
          147,
          118,
          154,
          39,
          166,
          0,
          168,
          0,
          194,
          360,
          194,
          360,
          114
        ],
        194);
    for (int i = 0; i < 37; i++) {
      final x = rand.nextDouble() * 105;
      tree(x, 141, rand.nextDouble() * (100 - x) * .6 + 25, 0xff103941);
    }
    const base = 0xff0b3039;
    ridge(
        base,
        [
          0,
          144,
          85,
          164,
          132,
          181,
          180,
          194,
          249,
          171,
          293,
          155,
          323,
          148,
          360,
          139
        ],
        194);
    for (int i = 0; i < 50; i++) {
      final x = 315 + rand.nextDouble() * 45;
      tree(x, 155, rand.nextDouble() * 65 + 30, base);
    }
    canvas.drawRect(const Rect.fromLTWH(272, 137, 40, 26),
        brush..color = const Color(base));
    canvas.drawPath(
        Path()
          ..moveTo(264, 139)
          ..lineTo(281, 122)
          ..lineTo(304, 122)
          ..lineTo(319, 139)
          ..close(),
        brush);
    canvas.drawRect(const Rect.fromLTWH(298, 117, 5, 10), brush);
    for (final x in [278.0, 293.0, 302.0]) {
      canvas.drawRect(
          Rect.fromLTWH(x, 142, 5, 7), brush..color = const Color(0xffffda83));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(HomeLandscape oldDelegate) => false;
}
