import '../core/network/api_exception.dart';

/// Turns the backend's technical answers about saving drivers, documents,
/// maintenance and assignments into messages a person can act on. Screens never
/// parse server wording.
class FleetErrorMapper {
  FleetErrorMapper._();

  static const _labels = {
    'fullName': 'full name',
    'phone': 'phone number',
    'email': 'email address',
    'licenseNumber': 'licence number',
    'licenseExpiryDate': 'licence expiry date',
    'status': 'status',
    'vehicleId': 'vehicle',
    'driverId': 'driver',
    'type': 'type',
    'title': 'title',
    'documentNumber': 'document number',
    'issueDate': 'issue date',
    'expiryDate': 'expiry date',
    'notes': 'notes',
    'description': 'description',
    'scheduledDate': 'scheduled date',
    'completedDate': 'completion date',
    'cost': 'cost',
    'odometerKm': 'odometer reading',
    'serviceProvider': 'service provider',
    'file': 'file',
  };

  /// Fields the user picks from a list rather than types into.
  static const _choiceFields = {'type', 'status', 'vehicleId', 'driverId'};

  /// For create and update.
  static ApiException forSave(ApiException e) {
    // 422 = a business rule the server explains in plain words already
    // ("... is currently driven by Rahim. End the assignment first.").
    if (e.statusCode == 422) return e;

    switch (e.kind) {
      case ApiErrorKind.conflict:
        final license = e.details['licenseNumber'];
        if (license is String) {
          final message =
              'Licence number $license is already registered to another '
              'driver.';
          return _copy(e, message, {'licenseNumber': message});
        }
        return _copy(
          e,
          'This change conflicts with another update. '
          'Refresh the list and try again.',
          const {},
        );

      case ApiErrorKind.validation:
        if (e.fieldErrors.isEmpty) {
          return _copy(
            e,
            'The details could not be saved. Check the form and try again.',
            const {},
          );
        }
        return _copy(e, 'Please correct the highlighted fields.', {
          for (final entry in e.fieldErrors.entries)
            entry.key: fieldMessage(entry.key, entry.value),
        });

      case ApiErrorKind.notFound:
        return _copy(
          e,
          'This item, or the vehicle or driver it refers to, no longer '
          'exists. It may have been deleted. Refresh and try again.',
          const {},
        );

      default:
        return e;
    }
  }

  /// For attaching a file: the reason is one sentence for the whole upload.
  static ApiException forUpload(ApiException e) {
    if (e.statusCode == 422) return e;
    if (e.kind == ApiErrorKind.validation && e.fieldErrors['file'] != null) {
      return _copy(e, fieldMessage('file', e.fieldErrors['file']!), const {});
    }
    if (e.statusCode == 413) {
      return _copy(e, 'The file is too large. The limit is 5 MB.', const {});
    }
    if (e.kind == ApiErrorKind.notFound) {
      return _copy(
        e,
        'This document no longer exists. It may have been deleted.',
        const {},
      );
    }
    return e;
  }

  /// For delete and "end assignment": a 404 means someone else already did it.
  static ApiException forAction(ApiException e) {
    if (e.statusCode == 422) return e;
    if (e.kind == ApiErrorKind.notFound) {
      return _copy(
        e,
        'This item no longer exists. It may have already been removed.',
        const {},
      );
    }
    return e;
  }

  /// Rewrites one server validation message for [field].
  static String fieldMessage(String field, String serverMessage) {
    final label = _labels[field] ?? 'value';
    final text = serverMessage.toLowerCase();

    if (text.contains('must be a pdf, png or jpeg')) {
      return 'Choose a PDF, PNG or JPEG file.';
    }
    if (field == 'file' && text.contains('must not be empty')) {
      return 'That file is empty. Choose another one.';
    }
    if (text.contains('must not be blank for a document of type other')) {
      return 'Enter a title for this type of document.';
    }
    if (text.contains('must not be before the issue date')) {
      return 'The expiry date cannot be before the issue date.';
    }
    if (text.contains('must not be in the future')) {
      return 'The $label cannot be in the future.';
    }
    if (text.contains('can only be set when the status is completed')) {
      return 'Only enter a completion date for completed work.';
    }
    if (text.contains('must not be blank') ||
        text.contains('must not be null') ||
        text.contains('must not be empty')) {
      return _choiceFields.contains(field)
          ? 'Choose the $label.'
          : 'Enter the $label.';
    }
    final size = RegExp(r'between \d+ and (\d+)').firstMatch(text);
    if (size != null) {
      return 'Use ${size.group(1)} characters or fewer for the $label.';
    }
    if (text.contains('well-formed email')) {
      return 'Enter a valid email address, for example name@company.com.';
    }
    if (text.contains('greater than or equal to 0')) {
      return 'The $label cannot be negative.';
    }
    if (text.contains('numeric value out of bounds')) {
      return 'The $label has too many digits (at most 2 decimal places).';
    }
    return 'The $label is not valid.';
  }

  static ApiException _copy(
    ApiException e,
    String message,
    Map<String, String> fieldErrors,
  ) => ApiException(
    kind: e.kind,
    message: message,
    statusCode: e.statusCode,
    fieldErrors: fieldErrors,
    details: e.details,
  );
}
