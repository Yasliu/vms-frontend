import 'dart:async';

import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/data/vehicle_repository.dart';
import 'package:vms_frontend/models/fleet/page_result.dart';
import 'package:vms_frontend/models/vehicle.dart';

Vehicle sampleVehicle({
  int id = 1,
  String number = 'AB 12345',
  String company = 'Acme Logistics',
  String type = 'Truck',
  String brand = 'Volvo',
  String model = 'FH16',
  VehicleStatus status = VehicleStatus.active,
}) => Vehicle(
  id: id,
  vehicleNumber: number,
  company: company,
  type: type,
  brand: brand,
  model: model,
  status: status,
);

const networkDown = ApiException(
  kind: ApiErrorKind.network,
  message: 'Cannot reach the server. Check your connection and try again.',
);

/// In-memory stand-in for the backend that can be told to fail or to wait.
class FakeVehicleRepository implements VehicleRepository {
  FakeVehicleRepository([List<Vehicle> seed = const []])
    : vehicles = List.of(seed);

  final List<Vehicle> vehicles;
  int _nextId = 100;

  /// While set, [fetchAll] waits for it to complete.
  Completer<void>? fetchGate;
  ApiException? fetchError;
  ApiException? createError;
  ApiException? updateError;
  ApiException? deleteError;

  /// While set, [delete] waits for it to complete (a request "in flight").
  Completer<void>? deleteGate;
  int deleteCalls = 0;

  /// Simulates a request that times out on the client but is still applied by
  /// the server afterwards.
  bool applyDeleteDespiteError = false;
  int fetchCalls = 0;
  final List<VehicleInput> created = [];

  @override
  Future<List<Vehicle>> fetchAll() async {
    fetchCalls++;
    if (fetchGate != null) await fetchGate!.future;
    if (fetchError != null) throw fetchError!;
    return List.of(vehicles);
  }

  /// Every call to [list], so tests can check what was asked of the server.
  final List<Map<String, Object?>> listQueries = [];
  int listCalls = 0;

  /// Vehicle ids that "have a driver" for the `assigned` filter.
  final Set<int> assignedIds = {};

  /// Behaves like the server: filters, sorts and pages. Honours [fetchGate]
  /// and [fetchError] just like [fetchAll].
  @override
  Future<PageResult<Vehicle>> list({
    String? query,
    VehicleStatus? status,
    String? type,
    String? company,
    bool? assigned,
    String? sort,
    int page = 0,
    int size = 20,
  }) async {
    listCalls++;
    listQueries.add({
      'query': query,
      'status': status,
      'type': type,
      'company': company,
      'assigned': assigned,
      'sort': sort,
      'page': page,
      'size': size,
    });
    if (fetchGate != null) await fetchGate!.future;
    if (fetchError != null) throw fetchError!;
    final q = (query ?? '').trim().toLowerCase();
    final rows = vehicles.where((v) {
      if (status != null && v.status != status) return false;
      if (type != null && v.type.toLowerCase() != type.toLowerCase()) {
        return false;
      }
      if (company != null && v.company.toLowerCase() != company.toLowerCase()) {
        return false;
      }
      if (assigned != null && assignedIds.contains(v.id) != assigned) {
        return false;
      }
      if (q.isEmpty) return true;
      return v.vehicleNumber.toLowerCase().contains(q) ||
          v.company.toLowerCase().contains(q) ||
          v.type.toLowerCase().contains(q) ||
          v.displayName.toLowerCase().contains(q);
    }).toList();

    final parts = (sort ?? 'id,asc').split(',');
    final desc = parts.length > 1 && parts[1] == 'desc';
    int by(Vehicle a, Vehicle b) => switch (parts.first) {
      'vehicleNumber' => a.vehicleNumber.compareTo(b.vehicleNumber),
      'company' => a.company.toLowerCase().compareTo(b.company.toLowerCase()),
      'type' => a.type.toLowerCase().compareTo(b.type.toLowerCase()),
      'status' => a.status.index.compareTo(b.status.index),
      _ => a.id.compareTo(b.id),
    };
    rows.sort((a, b) => desc ? by(b, a) : by(a, b));

    final from = page * size;
    final items = from >= rows.length
        ? <Vehicle>[]
        : rows.sublist(from, (from + size).clamp(0, rows.length));
    return PageResult<Vehicle>(
      items: items,
      page: page,
      size: size,
      totalElements: rows.length,
      totalPages: rows.isEmpty ? 0 : (rows.length + size - 1) ~/ size,
    );
  }

  /// Overrides what [fetchAvailable] returns (default: every ACTIVE vehicle).
  List<Vehicle>? availableOverride;

  @override
  Future<List<Vehicle>> fetchAvailable() async =>
      availableOverride ??
      vehicles.where((v) => v.status == VehicleStatus.active).toList();

  @override
  Future<Vehicle> create(VehicleInput input) async {
    if (createError != null) throw createError!;
    created.add(input);
    final vehicle = _from(_nextId++, input);
    vehicles.add(vehicle);
    return vehicle;
  }

  @override
  Future<Vehicle> update(int id, VehicleInput input) async {
    if (updateError != null) throw updateError!;
    final vehicle = _from(id, input);
    final index = vehicles.indexWhere((v) => v.id == id);
    vehicles[index] = vehicle;
    return vehicle;
  }

  @override
  Future<void> delete(int id) async {
    deleteCalls++;
    if (deleteGate != null) await deleteGate!.future;
    if (deleteError != null) {
      if (applyDeleteDespiteError) vehicles.removeWhere((v) => v.id == id);
      throw deleteError!;
    }
    vehicles.removeWhere((v) => v.id == id);
  }

  // Like the real server: trim, collapse spacing, upper-case the number.
  static String _normalize(String number) =>
      number.trim().replaceAll(RegExp(r'\s+'), ' ').toUpperCase();

  Vehicle _from(int id, VehicleInput i) => Vehicle(
    id: id,
    vehicleNumber: _normalize(i.vehicleNumber),
    company: i.company,
    type: i.type,
    brand: i.brand,
    model: i.model,
    status: i.status,
  );
}
