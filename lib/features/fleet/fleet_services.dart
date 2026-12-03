import 'package:material_ui/material_ui.dart';

import '../../core/files/file_access.dart';
import '../../data/assignment_repository.dart';
import '../../data/dashboard_repository.dart';
import '../../data/document_repository.dart';
import '../../data/driver_repository.dart';
import '../../data/maintenance_repository.dart';
import '../../data/vehicle_repository.dart';

/// The repositories behind the fleet screens (drivers, documents, maintenance,
/// assignments, dashboard). Screens read them from [FleetScope]; they never
/// build their own.
class FleetServices {
  const FleetServices({
    required this.drivers,
    required this.documents,
    required this.maintenance,
    required this.assignments,
    required this.dashboard,
    required this.vehicles,
    required this.files,
  });

  final DriverRepository drivers;
  final DocumentRepository documents;
  final MaintenanceRepository maintenance;
  final AssignmentRepository assignments;
  final DashboardRepository dashboard;
  final VehicleRepository vehicles;

  /// Choosing, viewing and saving document files.
  final FileAccess files;
}

class FleetScope extends InheritedWidget {
  const FleetScope({super.key, required this.services, required super.child});

  final FleetServices services;

  static FleetServices of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<FleetScope>();
    assert(scope != null, 'No FleetScope found above this widget.');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(FleetScope oldWidget) =>
      services != oldWidget.services;
}
