import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../models/fleet/maintenance_record.dart';
import 'fleet_services.dart';
import 'widgets/dialog_support.dart';
import 'widgets/toolbar_and_pickers.dart';

/// Adds a maintenance record, or edits [record]. When [vehicleId] is given the
/// vehicle is fixed. Returns the saved record.
Future<MaintenanceRecord?> showMaintenanceDialog(
  BuildContext context, {
  MaintenanceRecord? record,
  int? vehicleId,
  String? vehicleNumber,
}) => showDialog<MaintenanceRecord>(
  context: context,
  barrierDismissible: false,
  builder: (_) => MaintenanceDialog(
    record: record,
    vehicleId: vehicleId,
    vehicleNumber: vehicleNumber,
  ),
);

class MaintenanceDialog extends StatefulWidget {
  const MaintenanceDialog({
    super.key,
    this.record,
    this.vehicleId,
    this.vehicleNumber,
  });

  final MaintenanceRecord? record;
  final int? vehicleId;
  final String? vehicleNumber;

  @override
  State<MaintenanceDialog> createState() => _MaintenanceDialogState();
}

class _MaintenanceDialogState extends State<MaintenanceDialog> {
  static const _maxDescription = 300;
  static const _maxProvider = 100;
  static const _maxNotes = 500;
  static const _shown = {
    'vehicleId',
    'type',
    'description',
    'status',
    'scheduledDate',
    'completedDate',
    'cost',
    'odometerKm',
    'serviceProvider',
    'notes',
  };

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _description;
  late final TextEditingController _cost;
  late final TextEditingController _odometer;
  late final TextEditingController _provider;
  late final TextEditingController _notes;
  int? _vehicleId;
  late MaintenanceType _type;
  late MaintenanceStatus _status;
  DateTime? _scheduled;
  DateTime? _completed;
  String? _vehicleError;
  String? _scheduledError;
  final _errors = FormErrors();
  bool _saving = false;

  bool get _isEdit => widget.record != null;
  bool get _vehicleFixed => widget.vehicleId != null || _isEdit;

  @override
  void initState() {
    super.initState();
    final r = widget.record;
    _description = TextEditingController(text: r?.description);
    _cost = TextEditingController(text: r?.cost?.toStringAsFixed(2));
    _odometer = TextEditingController(text: r?.odometerKm?.toString());
    _provider = TextEditingController(text: r?.serviceProvider);
    _notes = TextEditingController(text: r?.notes);
    _vehicleId = r?.vehicleId ?? widget.vehicleId;
    _type = r?.type ?? MaintenanceType.routineService;
    _status = r?.status ?? MaintenanceStatus.scheduled;
    _scheduled = r?.scheduledDate;
    _completed = r?.completedDate;
  }

  @override
  void dispose() {
    _description.dispose();
    _cost.dispose();
    _odometer.dispose();
    _provider.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _edited(String field) {
    if (_errors.clearField(field)) {
      setState(() {});
    }
  }

  /// Completed and cancelled records cannot change status, so only offer their own.
  List<MaintenanceStatus> get _statusChoices {
    final current = widget.record?.status;
    return current != null && current.isFinal
        ? [current]
        : MaintenanceStatus.values;
  }

  double? _parseCost(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  String? _costError(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return _errors.field('cost');
    final cost = _parseCost(text);
    if (cost == null) return 'Enter the cost as a number, for example 120.50.';
    if (cost < 0) return 'The cost cannot be negative.';
    final decimals = text.replaceAll(',', '.').split('.');
    if (decimals.length > 1 && decimals[1].length > 2) {
      return 'Use at most 2 decimal places for the cost.';
    }
    if (decimals[0].length > 10) return 'The cost is too large.';
    return _errors.field('cost');
  }

  String? _odometerError(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return _errors.field('odometerKm');
    final km = int.tryParse(text);
    if (km == null) return 'Enter the odometer reading as a whole number.';
    if (km < 0) return 'The odometer reading cannot be negative.';
    return _errors.field('odometerKm');
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(_errors.clear);
    final formOk = _formKey.currentState!.validate();
    setState(() {
      _vehicleError = _vehicleId == null ? 'Choose the vehicle.' : null;
      _scheduledError = _scheduled == null
          ? 'Choose the scheduled date.'
          : null;
    });
    if (!formOk || _vehicleId == null || _scheduled == null) return;

    setState(() => _saving = true);
    final repo = FleetScope.of(context).maintenance;
    String? orNull(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final input = MaintenanceInput(
      vehicleId: _vehicleId!,
      type: _type,
      description: _description.text.trim(),
      status: _status,
      scheduledDate: _scheduled!,
      // Only completed work has a completion date; the server rejects it otherwise.
      completedDate: _status == MaintenanceStatus.completed ? _completed : null,
      cost: _cost.text.trim().isEmpty ? null : _parseCost(_cost.text),
      odometerKm: _odometer.text.trim().isEmpty
          ? null
          : int.tryParse(_odometer.text.trim()),
      serviceProvider: orNull(_provider),
      notes: orNull(_notes),
    );
    try {
      final saved = _isEdit
          ? await repo.update(widget.record!.id, input)
          : await repo.create(input);
      if (!mounted) return;
      Navigator.pop(context, saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors.apply(e, _shown);
        _vehicleError = _errors.field('vehicleId');
        _scheduledError = _errors.field('scheduledDate');
      });
      _formKey.currentState!.validate();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: DialogShell(
        title: _isEdit ? 'Edit maintenance' : 'Add maintenance',
        submitLabel: _isEdit ? 'Save changes' : 'Add maintenance',
        saving: _saving,
        onSubmit: _save,
        banner: _errors.banner,
        children: [
          if (_vehicleFixed)
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Vehicle',
                prefixIcon: Icon(Icons.directions_car_outlined),
              ),
              child: Text(
                widget.vehicleNumber ?? widget.record?.vehicleNumber ?? '',
              ),
            )
          else
            VehiclePicker(
              selectedId: _vehicleId,
              errorText: _vehicleError,
              onChanged: (id) => setState(() {
                _vehicleId = id;
                _vehicleError = null;
              }),
            ),
          DropdownButtonFormField<MaintenanceType>(
            initialValue: _type,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Type *',
              prefixIcon: Icon(Icons.build_outlined),
              errorMaxLines: 3,
            ),
            items: [
              for (final t in MaintenanceType.values)
                DropdownMenuItem(value: t, child: Text(t.label)),
            ],
            onChanged: (t) => setState(() {
              _type = t ?? _type;
              _errors.clearField('type');
            }),
            validator: (_) => _errors.field('type'),
          ),
          TextFormField(
            controller: _description,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [
              LengthLimitingTextInputFormatter(_maxDescription),
            ],
            onChanged: (_) => _edited('description'),
            decoration: const InputDecoration(
              labelText: 'Description *',
              hintText: 'Replace brake pads',
              prefixIcon: Icon(Icons.subject),
              errorMaxLines: 3,
            ),
            validator: (v) {
              final text = (v ?? '').trim();
              if (text.isEmpty) return 'Enter the description.';
              if (text.length > _maxDescription) {
                return 'Use $_maxDescription characters or fewer for the description.';
              }
              return _errors.field('description');
            },
          ),
          DropdownButtonFormField<MaintenanceStatus>(
            initialValue: _status,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Status *',
              helperText: widget.record?.status.isFinal == true
                  ? 'Finished work cannot be reopened'
                  : 'Work in progress puts the vehicle under maintenance',
              prefixIcon: const Icon(Icons.flag_outlined),
              errorMaxLines: 3,
            ),
            items: [
              for (final s in _statusChoices)
                DropdownMenuItem(value: s, child: Text(s.label)),
            ],
            onChanged: (s) => setState(() {
              _status = s ?? _status;
              _errors.clearField('status');
            }),
            validator: (_) => _errors.field('status'),
          ),
          DateField(
            label: 'Scheduled date',
            value: _scheduled,
            errorText: _scheduledError,
            onChanged: (d) => setState(() {
              _scheduled = d;
              _scheduledError = null;
              _errors.clearField('scheduledDate');
            }),
          ),
          if (_status == MaintenanceStatus.completed)
            DateField(
              label: 'Completion date',
              optional: true,
              value: _completed,
              errorText: _errors.field('completedDate'),
              helperText: 'Defaults to today when left empty',
              onChanged: (d) => setState(() {
                _completed = d;
                _errors.clearField('completedDate');
              }),
            ),
          TextFormField(
            controller: _cost,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => _edited('cost'),
            decoration: const InputDecoration(
              labelText: 'Cost',
              hintText: '0.00',
              prefixIcon: Icon(Icons.payments_outlined),
              errorMaxLines: 3,
            ),
            validator: _costError,
          ),
          TextFormField(
            controller: _odometer,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            keyboardType: TextInputType.number,
            onChanged: (_) => _edited('odometerKm'),
            decoration: const InputDecoration(
              labelText: 'Odometer (km)',
              prefixIcon: Icon(Icons.speed_outlined),
              errorMaxLines: 3,
            ),
            validator: _odometerError,
          ),
          TextFormField(
            controller: _provider,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxProvider)],
            onChanged: (_) => _edited('serviceProvider'),
            decoration: const InputDecoration(
              labelText: 'Service provider',
              prefixIcon: Icon(Icons.store_mall_directory_outlined),
            ),
            validator: (_) => _errors.field('serviceProvider'),
          ),
          TextFormField(
            controller: _notes,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            maxLines: 3,
            minLines: 2,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxNotes)],
            onChanged: (_) => _edited('notes'),
            decoration: const InputDecoration(
              labelText: 'Notes',
              prefixIcon: Icon(Icons.notes),
            ),
            validator: (_) => _errors.field('notes'),
          ),
        ],
      ),
    );
  }
}
