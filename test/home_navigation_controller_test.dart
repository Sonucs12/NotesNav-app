import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/home/controllers/home_navigation_controller.dart';

void main() {
  test('navigation changes once and duplicate routes are blocked independently', () {
    final navigation = HomeNavigationController();
    expect(navigation.index, 0);
    expect(navigation.select(2), isTrue);
    expect(navigation.select(2), isFalse);
    expect(navigation.index, 2);
    expect(navigation.tryOpen(HomeRoute.studio), isTrue);
    expect(navigation.tryOpen(HomeRoute.studio), isFalse);
    expect(navigation.tryOpen(HomeRoute.webSearch), isTrue);
    navigation.close(HomeRoute.studio);
    expect(navigation.isOpen(HomeRoute.webSearch), isTrue);
    expect(navigation.tryOpen(HomeRoute.studio), isTrue);
    expect(navigation.tryOpen(HomeRoute.workspace), isTrue);
    expect(navigation.tryOpen(HomeRoute.workspace), isFalse);
    navigation.close(HomeRoute.workspace);
    expect(navigation.tryOpen(HomeRoute.workspace), isTrue);
  });
}
