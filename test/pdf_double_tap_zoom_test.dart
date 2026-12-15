import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/pdf_double_tap_zoom.dart';

void main() {
  test('double tap zooms by 40 percent then restores original scale', () {
    final zoom = PdfDoubleTapZoom();
    expect(zoom.next(current: .8, minimum: .5, maximum: 4), closeTo(1.12, .0001));
    expect(zoom.next(current: 1.12, minimum: .5, maximum: 4), .8);
    expect(zoom.next(current: 1.5, minimum: .5, maximum: 4), closeTo(2.1, .0001));
    zoom.reset();
    expect(zoom.next(current: 3.5, minimum: .5, maximum: 4), 4);
    expect(zoom.next(current: 4, minimum: .5, maximum: 4), 3.5);
  });
}
