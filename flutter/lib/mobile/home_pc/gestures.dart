import 'dart:ui' show Offset;

enum TwoFingerIntent { undecided, wheel, zoom, pan }

class TwoFingerMotion {
  TwoFingerIntent _intent = TwoFingerIntent.undecided;
  double _dy = 0;
  double _dx = 0;

  void reset() {
    _dx = _dy = 0;
    _intent = TwoFingerIntent.undecided;
  }

  // Commit to a single action until lift, so a pinch never scrolls a document.
  TwoFingerIntent update(
      double scale, double dx, double dy, void Function(int) wheel) {
    _dy += dy;
    _dx += dx;
    if (_intent == TwoFingerIntent.undecided) {
      if ((scale - 1).abs() >= 0.045) {
        _intent = TwoFingerIntent.zoom;
      } else if (_dy.abs() >= 9 && _dy.abs() >= _dx.abs()) {
        _intent = TwoFingerIntent.wheel;
      } else if (_dx.abs() >= 9) {
        _intent = TwoFingerIntent.pan;
      }
    }
    if (_intent == TwoFingerIntent.wheel) {
      final ticks = (_dy / 12).truncate().clamp(-4, 4);
      _dy = _dy.remainder(12);
      if (ticks != 0) wheel(ticks);
    }
    return _intent;
  }
}

/// Measure logical points per second, not points per event. A slow stroke is
/// for fine positioning. A fast stroke can cross the desktop without a lift.
class PointerMotion {
  Duration? _last;
  void reset() => _last = null;
  Offset move(Offset delta, Duration? stamp, {required bool precise}) {
    final last = _last;
    _last = stamp;
    if (precise) return delta * .30;
    final micros =
        last == null || stamp == null ? 0 : (stamp - last).inMicroseconds;
    final seconds = micros <= 0 || micros > 100000 ? 1 / 60 : micros / 1000000;
    final speed = delta.distance / seconds;
    final t = ((speed - 75) / 725).clamp(0.0, 1.0);
    return delta * (.65 + .80 * t * t * (3 - 2 * t));
  }
}
