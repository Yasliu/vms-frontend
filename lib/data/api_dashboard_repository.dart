import '../core/network/api_client.dart';
import '../core/network/json_reader.dart';
import '../models/fleet/dashboard.dart';
import '../models/fleet/expiry_item.dart';
import '../models/fleet/expiry_status.dart';
import 'api_maintenance_repository.dart';
import 'dashboard_repository.dart';
import 'fleet_api_support.dart';

/// `GET /api/v1/dashboard` and `GET /api/v1/expiries`
class ApiDashboardRepository implements DashboardRepository {
  ApiDashboardRepository(this._api);

  final ApiClient _api;

  @override
  Future<Dashboard> dashboard() async {
    final j = JsonObject.of(await _api.get('/api/v1/dashboard'));
    final vehicles = j.object('vehicles');
    final drivers = j.object('drivers');
    final documents = j.object('documents');
    final licenses = j.object('licenses');
    final maintenance = j.object('maintenance');
    return Dashboard(
      vehicles: DashboardVehicles(
        total: vehicles.integer('total'),
        active: vehicles.integer('active'),
        inactive: vehicles.integer('inactive'),
        underMaintenance: vehicles.integer('underMaintenance'),
        assigned: vehicles.integer('assigned'),
        available: vehicles.integer('available'),
      ),
      drivers: DashboardDrivers(
        total: drivers.integer('total'),
        active: drivers.integer('active'),
        onLeave: drivers.integer('onLeave'),
        inactive: drivers.integer('inactive'),
        assigned: drivers.integer('assigned'),
        available: drivers.integer('available'),
      ),
      documents: DashboardDocuments(
        total: documents.integer('total'),
        expired: documents.integer('expired'),
        expiringSoon: documents.integer('expiringSoon'),
      ),
      licenses: DashboardLicenses(
        expired: licenses.integer('expired'),
        expiringSoon: licenses.integer('expiringSoon'),
      ),
      maintenance: DashboardMaintenance(
        scheduled: maintenance.integer('scheduled'),
        inProgress: maintenance.integer('inProgress'),
        overdue: maintenance.integer('overdue'),
        completedLast30Days: maintenance.integer('completedLast30Days'),
        costLast30Days: maintenance.decimal('costLast30Days'),
      ),
      expiryWarningDays: j.integer('expiryWarningDays'),
      vehiclesByType: j.integerMap('vehiclesByType'),
      upcomingExpiries: [
        for (final o in j.objects('upcomingExpiries')) _expiryFrom(o),
      ],
      upcomingMaintenance: [
        for (final o in j.objects('upcomingMaintenance'))
          ApiMaintenanceRepository.parse(o),
      ],
    );
  }

  @override
  Future<List<ExpiryItem>> expiries({int? days, ExpiryStatus? status}) async {
    final json = await _api.get(
      '/api/v1/expiries',
      query: queryOf({
        'days': days,
        'status': status == null ? null : apiName(status),
      }),
    );
    if (json is! List) throw JsonObject.unreadable();
    return [for (final e in json) _expiryFrom(JsonObject.of(e))];
  }

  static ExpiryItem _expiryFrom(JsonObject j) => ExpiryItem(
    kind: switch (j.string('kind')) {
      'VEHICLE_DOCUMENT' => ExpiryKind.vehicleDocument,
      'DRIVER_LICENSE' => ExpiryKind.driverLicense,
      _ => throw JsonObject.unreadable(),
    },
    itemId: j.integer('itemId'),
    title: j.string('title'),
    subject: j.string('subject'),
    subjectId: j.integer('subjectId'),
    expiryDate: j.date('expiryDate'),
    daysRemaining: j.integer('daysRemaining'),
    status: j.enumeration('status', ExpiryStatus.values),
  );
}
