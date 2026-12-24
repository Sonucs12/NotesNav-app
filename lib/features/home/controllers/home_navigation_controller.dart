/// Centralizes tab selection and prevents duplicate pushes of the same route.
/// The widget still owns BuildContext and performs the actual Navigator calls.
enum HomeRoute { globalSearch, webSearch, notices, tools, studio, focus, workspace }

class HomeNavigationController {
  int _index = 0;
  int get index => _index;
  final _open = <HomeRoute>{};

  bool select(int index) {
    if (_index == index) return false;
    _index = index;
    return true;
  }

  bool isOpen(HomeRoute route) => _open.contains(route);
  bool tryOpen(HomeRoute route) => _open.add(route);
  void close(HomeRoute route) => _open.remove(route);
}
