import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/files/file_access.dart';
import '../../core/format/sizes.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_tokens.dart';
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

  /// Called as soon as the document exists on the server, even if the dialog
  /// is then cancelled (a failed file upload leaves a saved document behind).
  VoidCallback? onPersisted,
}) => showDialog<VehicleDocument>(
  context: context,
  barrierDismissible: false,
  builder: (_) => DocumentDialog(
    document: document,
    vehicleId: vehicleId,
    vehicleNumber: vehicleNumber,
    onPersisted: onPersisted,
  ),
);

class DocumentDialog extends StatefulWidget {
  const DocumentDialog({
    super.key,
    this.document,
    this.vehicleId,
    this.vehicleNumber,
    this.onPersisted,
  });

  final VehicleDocument? document;
  final int? vehicleId;
  final String? vehicleNumber;
  final VoidCallback? onPersisted;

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

  // The document file: a newly chosen one, and whether the existing one is
  // to be removed when saving. [_created] is set once the document exists, so
  // a retry after a failed upload edits it instead of creating a second one.
  PickedFile? _picked;
  bool _removeFile = false;
  String? _fileError;
  VehicleDocument? _created;

  VehicleDocument? get _current => _created ?? widget.document;
  bool get _isEdit => _current != null;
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
    final hadFile = _current?.hasFile == true;
    VehicleDocument saved;
    try {
      saved = _isEdit
          ? await repo.update(_current!.id, input)
          : await repo.create(input);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors.apply(e, _shown);
        _vehicleError = _errors.field('vehicleId');
      });
      _formKey.currentState!.validate();
      return;
    }
    _created = saved;
    widget.onPersisted?.call();

    try {
      final picked = _picked;
      if (picked != null) {
        saved = await repo.uploadFile(
          saved.id,
          filename: picked.name,
          bytes: picked.bytes,
        );
        _picked = null;
      } else if (_removeFile && hadFile) {
        await repo.deleteFile(saved.id);
        _removeFile = false;
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _fileError = e.message;
        _errors.banner =
            'The document was saved, but its file was not: ${e.message} '
            'Press Save changes to try the file again.';
      });
      return;
    }
    if (!mounted) return;
    Navigator.pop(context, saved);
  }

  Future<void> _chooseFile() async {
    final picked = await FleetScope.of(context).files.pick();
    if (picked == null || !mounted) return;
    final name = picked.name.toLowerCase();
    final allowed = ['.pdf', '.png', '.jpg', '.jpeg'].any(name.endsWith);
    setState(() {
      _removeFile = false;
      if (!allowed) {
        _picked = null;
        _fileError = 'Choose a PDF, PNG or JPEG file.';
      } else if (picked.bytes.isEmpty) {
        _picked = null;
        _fileError = 'That file is empty. Choose another one.';
      } else if (picked.bytes.length > maxDocumentFileBytes) {
        _picked = null;
        _fileError =
            '${picked.name} is ${describeBytes(picked.bytes.length)}. '
            'The limit is ${describeBytes(maxDocumentFileBytes)}.';
      } else {
        _picked = picked;
        _fileError = null;
      }
    });
  }

  Widget _attachmentField() {
    final existing = _current;
    final hasExisting = existing?.hasFile == true && !_removeFile;
    final String text;
    if (_picked != null) {
      text =
          '${_picked!.name} · ${describeBytes(_picked!.bytes.length)} '
          '(uploaded when you save)';
    } else if (hasExisting) {
      text = '${existing!.fileName} · ${describeBytes(existing.fileSize ?? 0)}';
    } else if (_removeFile) {
      text = 'The file will be removed when you save';
    } else {
      text = 'No file attached';
    }
    final hasAny = _picked != null || hasExisting;

    return InputDecorator(
      decoration: InputDecoration(
        labelText: 'Document file',
        helperText: 'PDF, PNG or JPEG, up to 5 MB',
        errorText: _fileError,
        errorMaxLines: 4,
        prefixIcon: const Icon(Icons.attach_file),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          Text(text),
          TextButton(
            onPressed: _saving ? null : _chooseFile,
            child: Text(hasAny ? 'Replace file' : 'Choose file'),
          ),
          if (_picked != null)
            TextButton(
              onPressed: _saving
                  ? null
                  : () => setState(() {
                      _picked = null;
                      _fileError = null;
                    }),
              child: const Text('Remove chosen file'),
            )
          else if (hasExisting)
            TextButton(
              onPressed: _saving
                  ? null
                  : () => setState(() => _removeFile = true),
              child: const Text('Remove file'),
            )
          else if (_removeFile)
            TextButton(
              onPressed: _saving
                  ? null
                  : () => setState(() => _removeFile = false),
              child: const Text('Undo'),
            ),
        ],
      ),
    );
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
          _attachmentField(),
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
