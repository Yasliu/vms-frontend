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
  });

  Future<Assignment> assign({
    required int vehicleId,
    required int driverId,
    String? notes,
  });

  /// Ends an active assignment. The record stays as history.
  Future<Assignment> end(int id);
}
