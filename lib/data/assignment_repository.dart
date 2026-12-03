import '../models/fleet/assignment.dart';
import '../models/fleet/page_result.dart';

abstract class AssignmentRepository {
  Future<PageResult<Assignment>> list({
    bool? active,
    int? vehicleId,
    int? driverId,
    String? query,
    int page = 0,
    int size = 20,
    String? sort,
  });

  Future<Assignment> assign({
    required int vehicleId,
    required int driverId,
    String? notes,
  });

  /// Gives a vehicle that already has a driver a different one in one step:
  /// the current assignment ends (and stays in the history) and a new one
  /// starts. Refused changes leave the current driver as they were.
  Future<Assignment> change({
    required int vehicleId,
    required int driverId,
    String? notes,
  });

  /// Ends an active assignment. The record stays as history.
  Future<Assignment> end(int id);
}
