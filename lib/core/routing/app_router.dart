import 'package:material_ui/material_ui.dart';

import '../../features/auth/auth_guard.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/sign_up_screen.dart';
import '../../features/fleet/dashboard_screen.dart';
import '../../features/fleet/drivers_screen.dart';
import '../../features/fleet/expiries_screen.dart';
import '../../features/fleet/fleet_screens.dart';
import '../../features/fleet/route_args.dart';
import '../../features/fleet/vehicle_detail_screen.dart';
import '../../features/shell/app_shell.dart';
import '../../features/vehicles/vehicle_form_screen.dart';
import '../../features/vehicles/vehicle_list_screen.dart';
import '../../models/vehicle.dart';
import 'app_routes.dart';
import 'page_transitions.dart';

class AppRouter {
  AppRouter._();

  /// Top-level routes: login and the application shell.
  static Route<dynamic> onGenerateRootRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.shell:
        return fadeScaleRoute(const AuthGuard(child: AppShell()), settings);
      case AppRoutes.register:
        return fadeScaleRoute(const SignUpScreen(), settings);
      case AppRoutes.login:
      default:
        return fadeScaleRoute(const LoginScreen(), settings);
    }
  }

  /// Routes shown inside the shell's content area.
  static Route<dynamic> onGenerateInnerRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.vehicleNew:
        return slideRoute(const VehicleFormScreen(), settings);
      case AppRoutes.vehicleEdit:
        final vehicle = settings.arguments as Vehicle?;
        return slideRoute(VehicleFormScreen(vehicle: vehicle), settings);
      case AppRoutes.vehicleDetail:
        final argument = settings.arguments;
        final id = argument is Vehicle ? argument.id : argument as int;
        return slideRoute(VehicleDetailScreen(vehicleId: id), settings);
      case AppRoutes.drivers:
        return slideRoute(
          DriversScreen(args: settings.arguments as DriversArgs?),
          settings,
        );
      case AppRoutes.assignments:
        return slideRoute(const AssignmentsScreen(), settings);
      case AppRoutes.maintenance:
        return slideRoute(
          MaintenanceScreen(args: settings.arguments as MaintenanceArgs?),
          settings,
        );
      case AppRoutes.documents:
        return slideRoute(
          DocumentsScreen(args: settings.arguments as DocumentsArgs?),
          settings,
        );
      case AppRoutes.expiries:
        return slideRoute(const ExpiriesScreen(), settings);
      case AppRoutes.vehicles:
        return slideRoute(const VehicleListScreen(), settings);
      case AppRoutes.dashboard:
      default:
        return slideRoute(const DashboardScreen(), settings);
    }
  }
}
