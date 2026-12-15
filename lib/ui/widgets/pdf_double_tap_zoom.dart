/// Two-step zoom toggle: enlarge by 40%, then restore the previous zoom.
class PdfDoubleTapZoom {
  double? _original;

  double next({required double current, required double minimum, required double maximum}) {
    final original = _original;
    if (original != null) {
      _original = null;
      return original.clamp(minimum, maximum).toDouble();
    }
    final target = (current * 1.4).clamp(minimum, maximum).toDouble();
    _original = current;
    return target;
  }

  void reset() => _original = null;
}
