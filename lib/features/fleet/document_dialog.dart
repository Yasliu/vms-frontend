import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../models/fleet/vehicle_document.dart';
import 'fleet_services.dart';
import 'widgets/dialog_support.dart';
import 'widgets/toolbar_and_pickers.dart';

/// Adds a document, or edits [document]. When [vehicleId] is given the vehicle
/// is fixed (used on a vehicle's own page). Returns the saved document.
Future<VehicleDocument?> showDocumentDialog(
  BuildContext context, {
  VehicleDocument? document,
  int? vehicleId,
  String? vehicleNumber,
}) => showDialog<VehicleDocument>(
  context: context,
  barrierDismissible: false,
  builder: (_) => DocumentDialog(
    document: document,
    vehicleId: vehicleId,
    vehicleNumber: vehicleNumber,
  ),
);

class DocumentDialog extends StatefulWidget {
  const DocumentDialog({
    super.key,
    this.document,
    this.vehicleId,
    this.vehicleNumber,
  });

  final VehicleDocument? document;
  final int? vehicleId;
  final String? vehicleNumber;

  @override
  State<DocumentDialog> createState() => _DocumentDialogState();
}

class _DocumentDialogState extends State<DocumentDialog> {
  static const _maxTitle = 100;
  static const _maxNumber = 60;
  static const _maxNotes = 500;
  static const _shown = {
    'vehicleId',
    'type',
    'title',
    'documentNumber',
    'issueDate',
    'expiryDate',
    'notes',
  };

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _number;
  late final TextEditingController _notes;
  int? _vehicleId;
  late DocumentType _type;
  DateTime? _issue;
  DateTime? _expiry;
  String? _vehicleError;
  final _errors = FormErrors();
  bool _saving = false;

  bool get _isEdit => widget.document != null;
  bool get _vehicleFixed => widget.vehicleId != null || _isEdit;

  @override
  void initState() {
    super.initState();
    final d = widget.document;
    _title = TextEditingController(text: d?.title);
    _number = TextEditingController(text: d?.documentNumber);
    _notes = TextEditingController(text: d?.notes);
    _vehicleId = d?.vehicleId ?? widget.vehicleId;
    _type = d?.type ?? DocumentType.insurance;
    _issue = d?.issueDate;
    _expiry = d?.expiryDate;
  }

  @override
  void dispose() {
    _title.dispose();
    _number.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _edited(String field) {
    if (_errors.clearField(field)) {
      setState(() {});
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(_errors.clear);
    final formOk = _formKey.currentState!.validate();
    setState(
      () => _vehicleError = _vehicleId == null ? 'Choose the vehicle.' : null,
    );
    if (!formOk || _vehicleId == null) return;

    if (_issue != null && _expiry != null && _expiry!.isBefore(_issue!)) {
      setState(
        () => _errors.apply(
          const ApiException(
            kind: ApiErrorKind.validation,
            message: 'Please correct the highlighted fields.',
            fieldErrors: {
              'expiryDate': 'The expiry date cannot be before the issue date.',
            },
          ),
          _shown,
        ),
      );
      return;
    }

    setState(() => _saving = true);
    final repo = FleetScope.of(context).documents;
    String? orNull(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final input = DocumentInput(
      vehicleId: _vehicleId!,
      type: _type,
      title: orNull(_title),
      documentNumber: orNull(_number),
      issueDate: _issue,
      expiryDate: _expiry,
      notes: orNull(_notes),
    );
    try {
      final saved = _isEdit
          ? await repo.update(widget.document!.id, input)
          : await repo.create(input);
      if (!mounted) return;
      Navigator.pop(context, saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors.apply(e, _shown);
        _vehicleError = _errors.field('vehicleId');
      });
      _formKey.currentState!.validate();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: DialogShell(
        title: _isEdit ? 'Edit document' : 'Add document',
        submitLabel: _isEdit ? 'Save changes' : 'Add document',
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
                widget.vehicleNumber ?? widget.document?.vehicleNumber ?? '',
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
          DropdownButtonFormField<DocumentType>(
            initialValue: _type,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Type *',
              prefixIcon: Icon(Icons.description_outlined),
              errorMaxLines: 3,
            ),
            items: [
              for (final t in DocumentType.values)
                DropdownMenuItem(value: t, child: Text(t.label)),
            ],
            onChanged: (t) => setState(() {
              _type = t ?? _type;
              _errors.clearField('type');
            }),
            validator: (_) => _errors.field('type'),
          ),
          TextFormField(
            controller: _title,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxTitle)],
            onChanged: (_) => _edited('title'),
            decoration: InputDecoration(
              labelText: _type == DocumentType.other ? 'Title *' : 'Title',
              helperText: _type == DocumentType.other
                  ? 'Say what this document is'
                  : 'Optional; the type is used when empty',
              prefixIcon: const Icon(Icons.title),
              errorMaxLines: 3,
            ),
            validator: (v) {
              if (_type == DocumentType.other && (v ?? '').trim().isEmpty) {
                return 'Enter a title for this type of document.';
              }
              return _errors.field('title');
            },
          ),
          TextFormField(
            controller: _number,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxNumber)],
            onChanged: (_) => _edited('documentNumber'),
            decoration: const InputDecoration(
              labelText: 'Document number',
              prefixIcon: Icon(Icons.numbers),
            ),
            validator: (_) => _errors.field('documentNumber'),
          ),
          DateField(
            label: 'Issue date',
            optional: true,
            value: _issue,
            errorText: _errors.field('issueDate'),
            onChanged: (d) => setState(() {
              _issue = d;
              _errors.clearField('issueDate');
            }),
          ),
          DateField(
            label: 'Expiry date',
            optional: true,
            value: _expiry,
            errorText: _errors.field('expiryDate'),
            helperText: 'Leave empty for documents that never expire',
            onChanged: (d) => setState(() {
              _expiry = d;
              _errors.clearField('expiryDate');
            }),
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
