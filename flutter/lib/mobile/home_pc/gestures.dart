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
