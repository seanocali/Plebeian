import 'package:material_ui/material_ui.dart';
import 'package:plebeian/navigation/profile_navigation_scope.dart';

Widget withProfileNavigationScope({required Widget child}) {
  return ProfileNavigationScope(
    navigatorKey: GlobalKey<NavigatorState>(),
    routeObserver: RouteObserver<PageRoute<dynamic>>(),
    mainScaffoldMessengerKey: GlobalKey<ScaffoldMessengerState>(),
    child: child,
  );
}
