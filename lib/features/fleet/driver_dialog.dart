import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../models/fleet/driver.dart';
import 'fleet_services.dart';
import 'widgets/dialog_support.dart';

/// Adds a driver, or edits [driver]. Returns the saved driver, or null if cancelled.
Future<Driver?> showDriverDialog(BuildContext context, {Driver? driver}) =>
    showDialog<Driver>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DriverDialog(driver: driver),
    );

class DriverDialog extends StatefulWidget {
  const DriverDialog({super.key, this.driver});

  final Driver? driver;

  @override
  State<DriverDialog> createState() => _DriverDialogState();
}

class _DriverDialogState extends State<DriverDialog> {
  // Same limits as the backend's request validation.
  static const _maxName = 120;
  static const _maxPhone = 30;
  static const _maxEmail = 254;
  static const _maxLicense = 40;
  static const _shown = {
    'fullName',
    'phone',
    'email',
    'licenseNumber',
    'licenseExpiryDate',
    'status',
  };

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _license;
  DateTime? _expiry;
  late DriverStatus _status;
  String? _expiryError;
  final _errors = FormErrors();
  bool _saving = false;

  bool get _isEdit => widget.driver != null;

  @override
  void initState() {
    super.initState();
    final d = widget.driver;
    _name = TextEditingController(text: d?.fullName);
    _phone = TextEditingController(text: d?.phone);
    _email = TextEditingController(text: d?.email);
    _license = TextEditingController(text: d?.licenseNumber);
    _expiry = d?.licenseExpiryDate;
    _status = d?.status ?? DriverStatus.active;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _license.dispose();
    super.dispose();
  }

  void _edited(String field) {
    if (_errors.clearField(field)) {
      setState(() {});
    }
  }

  String? _required(String field, String? value, String label, int max) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Enter the $label.';
    if (text.length > max) {
      return 'Use $max characters or fewer for the $label.';
    }
    return _errors.field(field);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(_errors.clear);
    final formOk = _formKey.currentState!.validate();
    setState(
      () => _expiryError = _expiry == null
          ? 'Choose the licence expiry date.'
          : null,
    );
    if (!formOk || _expiry == null) return;

    setState(() => _saving = true);
    final repo = FleetScope.of(context).drivers;
    final input = DriverInput(
      fullName: _name.text.trim(),
      phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      email: _email.text.trim().isEmpty ? null : _email.text.trim(),
      licenseNumber: _license.text.trim(),
      licenseExpiryDate: _expiry!,
      status: _status,
    );
    try {
      final saved = _isEdit
          ? await repo.update(widget.driver!.id, input)
          : await repo.create(input);
      if (!mounted) return;
      Navigator.pop(context, saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors.apply(e, _shown);
        _expiryError = _errors.field('licenseExpiryDate');
      });
      _formKey.currentState!.validate();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: DialogShell(
        title: _isEdit ? 'Edit driver' : 'Add driver',
        submitLabel: _isEdit ? 'Save changes' : 'Add driver',
        saving: _saving,
        onSubmit: _save,
        banner: _errors.banner,
        children: [
          TextFormField(
            controller: _name,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxName)],
            onChanged: (_) => _edited('fullName'),
            decoration: const InputDecoration(
              labelText: 'Full name *',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (v) => _required('fullName', v, 'full name', _maxName),
          ),
          TextFormField(
            controller: _license,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxLicense)],
            onChanged: (_) => _edited('licenseNumber'),
            decoration: const InputDecoration(
              labelText: 'Licence number *',
              helperText: 'Must be unique',
              prefixIcon: Icon(Icons.badge_outlined),
              errorMaxLines: 3,
            ),
            validator: (v) =>
                _required('licenseNumber', v, 'licence number', _maxLicense),
          ),
          DateField(
            label: 'Licence expiry date',
            value: _expiry,
            errorText: _expiryError,
            helperText: 'A driver whose licence has expired cannot be assigned a vehicle',
            onChanged: (d) => setState(() {
              _expiry = d;
              _expiryError = null;
              _errors.clearField('licenseExpiryDate');
            }),
          ),
          TextFormField(
            controller: _phone,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            keyboardType: TextInputType.phone,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxPhone)],
            onChanged: (_) => _edited('phone'),
            decoration: const InputDecoration(
              labelText: 'Phone',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
            validator: (_) => _errors.field('phone'),
          ),
          TextFormField(
            controller: _email,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            keyboardType: TextInputType.emailAddress,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxEmail)],
            onChanged: (_) => _edited('email'),
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.mail_outline),
              errorMaxLines: 3,
            ),
            validator: (v) {
              final text = (v ?? '').trim();
              if (text.isNotEmpty &&
                  (!text.contains('@') || !text.contains('.'))) {
                return 'Enter a valid email address, for example name@company.com.';
              }
              return _errors.field('email');
            },
          ),
          DropdownButtonFormField<DriverStatus>(
            initialValue: _status,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Status *',
              prefixIcon: Icon(Icons.toggle_on_outlined),
              errorMaxLines: 3,
            ),
            items: [
              for (final s in DriverStatus.values)
                DropdownMenuItem(value: s, child: Text(s.label)),
            ],
            onChanged: (s) => setState(() {
              _status = s ?? _status;
              _errors.clearField('status');
            }),
            validator: (_) => _errors.field('status'),
          ),
        ],
      ),
    );
  }
}
