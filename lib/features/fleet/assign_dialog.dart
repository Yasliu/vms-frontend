import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_tokens.dart';
import '../../models/fleet/assignment.dart';
import '../../models/fleet/driver.dart';
import '../../models/vehicle.dart';
import 'fleet_services.dart';
import 'widgets/dialog_support.dart';

/// Puts a driver in a vehicle. Only vehicles and drivers that can be assigned
/// are offered. When [vehicle] is given it is fixed. Returns the new assignment.
Future<Assignment?> showAssignDialog(
  BuildContext context, {
  Vehicle? vehicle,
}) => showDialog<Assignment>(
  context: context,
  barrierDismissible: false,
  builder: (_) => AssignDialog(vehicle: vehicle),
);

/// Gives the vehicle of [current] a different driver. The current assignment
/// ends and the new one starts in a single step on the server.
Future<Assignment?> showChangeDriverDialog(
  BuildContext context, {
  required Assignment current,
}) => showDialog<Assignment>(
  context: context,
  barrierDismissible: false,
  builder: (_) => AssignDialog(changeFrom: current),
);

class AssignDialog extends StatefulWidget {
  const AssignDialog({super.key, this.vehicle, this.changeFrom});

  final Vehicle? vehicle;

  /// When set, the dialog changes this assignment's driver instead of making
  /// a new assignment.
  final Assignment? changeFrom;

  @override
  State<AssignDialog> createState() => _AssignDialogState();
}

class _AssignDialogState extends State<AssignDialog> {
  static const _maxNotes = 300;

  final _notes = TextEditingController();
  final _errors = FormErrors();
  late final FleetServices _fleet;
  List<Vehicle> _vehicles = const [];
  List<Driver> _drivers = const [];
  int? _vehicleId;
  int? _driverId;
  String? _vehicleError;
  String? _driverError;
  bool _loading = true;
  String? _loadError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _fleet = FleetScope.of(context);
    _vehicleId = widget.changeFrom?.vehicleId ?? widget.vehicle?.id;
    _loadChoices();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _loadChoices() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        widget.vehicle == null && widget.changeFrom == null
            ? _fleet.vehicles.fetchAvailable()
            : Future.value(const <Vehicle>[]),
        _fleet.drivers.fetchAvailable(),
      ]);
      if (!mounted) return;
      setState(() {
        _vehicles = results[0] as List<Vehicle>;
        _drivers = results[1] as List<Driver>;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.message;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _errors.clear();
      _vehicleError = _vehicleId == null ? 'Choose a vehicle.' : null;
      _driverError = _driverId == null ? 'Choose a driver.' : null;
    });
    if (_vehicleId == null || _driverId == null) return;

    setState(() => _saving = true);
    try {
      final notes = _notes.text.trim().isEmpty ? null : _notes.text.trim();
      final saved = widget.changeFrom == null
          ? await _fleet.assignments.assign(
              vehicleId: _vehicleId!,
              driverId: _driverId!,
              notes: notes,
            )
          : await _fleet.assignments.change(
              vehicleId: _vehicleId!,
              driverId: _driverId!,
              notes: notes,
            );
      if (!mounted) return;
      Navigator.pop(context, saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors.apply(e, const {'vehicleId', 'driverId', 'notes'});
        _vehicleError = _errors.field('vehicleId');
        _driverError = _errors.field('driverId');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final changing = widget.changeFrom != null;
    final fixedVehicle = changing || widget.vehicle != null;
    final nothingToAssign =
        !_loading &&
        _loadError == null &&
        ((!fixedVehicle && _vehicles.isEmpty) || _drivers.isEmpty);

    return DialogShell(
      title: changing ? 'Change driver' : 'Assign driver',
      submitLabel: changing ? 'Change driver' : 'Assign',
      saving: _saving,
      canSubmit: !_loading && _loadError == null && !nothingToAssign,
      onSubmit: _save,
      banner: _loadError != null
          ? 'Could not load the available vehicles and drivers. $_loadError'
          : _errors.banner,
      children: [
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_loadError != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _loadChoices,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          )
        else ...[
          if (changing)
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Vehicle',
                prefixIcon: Icon(Icons.directions_car_outlined),
                helperText: 'The current driver stops driving it',
              ),
              child: Text(
                '${widget.changeFrom!.vehicleNumber} · currently driven by '
                '${widget.changeFrom!.driverName}',
              ),
            )
          else if (widget.vehicle != null)
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Vehicle',
                prefixIcon: Icon(Icons.directions_car_outlined),
              ),
              child: Text(
                '${widget.vehicle!.vehicleNumber} · ${widget.vehicle!.displayName}',
              ),
            )
          else
            DropdownButtonFormField<int>(
              initialValue: _vehicleId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Vehicle *',
                prefixIcon: const Icon(Icons.directions_car_outlined),
                errorText: _vehicleError,
                errorMaxLines: 3,
              ),
              hint: Text(
                _vehicles.isEmpty
                    ? 'No available vehicles'
                    : 'Select a vehicle',
              ),
              items: [
                for (final v in _vehicles)
                  DropdownMenuItem(
                    value: v.id,
                    child: Text(
                      '${v.vehicleNumber} · ${v.displayName}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (id) => setState(() {
                _vehicleId = id;
                _vehicleError = null;
              }),
            ),
          DropdownButtonFormField<int>(
            initialValue: _driverId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: changing ? 'New driver *' : 'Driver *',
              prefixIcon: const Icon(Icons.person_outline),
              errorText: _driverError,
              errorMaxLines: 3,
            ),
            hint: Text(
              _drivers.isEmpty
                  ? 'No available drivers'
                  : (changing ? 'Select the new driver' : 'Select a driver'),
            ),
            items: [
              for (final d in _drivers)
                DropdownMenuItem(
                  value: d.id,
                  child: Text(
                    '${d.fullName} · ${d.licenseNumber}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) => setState(() {
              _driverId = id;
              _driverError = null;
            }),
          ),
          TextField(
            controller: _notes,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxNotes)],
            decoration: const InputDecoration(
              labelText: 'Notes',
              hintText: 'Shift, route or reason',
              prefixIcon: Icon(Icons.notes),
            ),
          ),
          if (nothingToAssign)
            Text(
              !fixedVehicle && _vehicles.isEmpty && _drivers.isEmpty
                  ? 'There are no available vehicles or drivers. Vehicles must be '
                        'active and without a driver; drivers must be active, with '
                        'a valid licence and no vehicle.'
                  : !fixedVehicle && _vehicles.isEmpty
                  ? 'There are no available vehicles. Vehicles must be active and '
                        'without a driver.'
                  : 'There are no available drivers. Drivers must be active, with '
                        'a valid licence and no vehicle.',
              style: muted,
            ),
        ],
      ],
    );
  }
}
