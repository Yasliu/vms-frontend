import 'package:flutter_test/flutter_test.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/data/fleet_error_mapper.dart';

ApiException error(
  ApiErrorKind kind, {
  int status = 400,
  String message = 'raw server text',
  Map<String, String> fieldErrors = const {},
  Map<String, Object?> details = const {},
}) => ApiException(
  kind: kind,
  statusCode: status,
  message: message,
  fieldErrors: fieldErrors,
  details: details,
);

void main() {
  group('fieldMessage', () {
    final cases = <(String field, String server, String expected)>[
      ('fullName', 'must not be blank', 'Enter the full name.'),
      ('licenseNumber', 'must not be blank', 'Enter the licence number.'),
      ('vehicleId', 'must not be null', 'Choose the vehicle.'),
      ('type', 'must not be null', 'Choose the type.'),
      ('scheduledDate', 'must not be null', 'Enter the scheduled date.'),
      (
        'description',
        'size must be between 0 and 300',
        'Use 300 characters or fewer for the description.',
      ),
      (
        'email',
        'must be a well-formed email address',
        'Enter a valid email address, for example name@company.com.',
      ),
      (
        'cost',
        'must be greater than or equal to 0',
        'The cost cannot be negative.',
      ),
      (
        'odometerKm',
        'must be greater than or equal to 0',
        'The odometer reading cannot be negative.',
      ),
      (
        'cost',
        'numeric value out of bounds (<10 digits>.<2 digits> expected)',
        'The cost has too many digits (at most 2 decimal places).',
      ),
      (
        'expiryDate',
        'must not be before the issue date',
        'The expiry date cannot be before the issue date.',
      ),
      (
        'completedDate',
        'must not be in the future',
        'The completion date cannot be in the future.',
      ),
      (
        'completedDate',
        'can only be set when the status is COMPLETED',
        'Only enter a completion date for completed work.',
      ),
      (
        'title',
        'must not be blank for a document of type OTHER',
        'Enter a title for this type of document.',
      ),
      ('mystery', 'something new', 'The value is not valid.'),
      ('phone', 'something new', 'The phone number is not valid.'),
    ];
    for (final (field, server, expected) in cases) {
      test('$field: "$server"', () {
        expect(FleetErrorMapper.fieldMessage(field, server), expected);
      });
    }

    test('the document-title message wins over the generic "blank" one', () {
      expect(
        FleetErrorMapper.fieldMessage(
          'title',
          'must not be blank for a document of type OTHER',
        ),
        isNot('Enter the title.'),
      );
    });
  });

  group('forSave', () {
    test('a duplicate licence number is attached to that field', () {
      final mapped = FleetErrorMapper.forSave(
        error(
          ApiErrorKind.conflict,
          status: 409,
          details: {'licenseNumber': 'DL 100'},
        ),
      );

      expect(mapped.fieldErrors.keys, ['licenseNumber']);
      expect(
        mapped.message,
        'Licence number DL 100 is already registered to another driver.',
      );
    });

    test('a conflict that is not a duplicate stays a banner', () {
      final mapped = FleetErrorMapper.forSave(
        error(ApiErrorKind.conflict, status: 409),
      );

      expect(mapped.fieldErrors, isEmpty);
      expect(mapped.message, contains('Refresh the list'));
    });

    test('field validation errors are rewritten one by one', () {
      final mapped = FleetErrorMapper.forSave(
        error(
          ApiErrorKind.validation,
          fieldErrors: {
            'fullName': 'must not be blank',
            'email': 'must be a well-formed email address',
          },
        ),
      );

      expect(mapped.message, 'Please correct the highlighted fields.');
      expect(mapped.fieldErrors['fullName'], 'Enter the full name.');
      expect(mapped.fieldErrors.values.join(), isNot(contains('must')));
    });

    test('validation without field details still gets a usable message', () {
      final mapped = FleetErrorMapper.forSave(error(ApiErrorKind.validation));

      expect(mapped.message, contains('Check the form'));
      expect(mapped.message, isNot(contains('raw server text')));
    });

    test('a business-rule 422 keeps the server\'s own plain-language message', () {
      const text =
          'DHAKA 1 is currently driven by Rahim Uddin. End the assignment first.';
      final mapped = FleetErrorMapper.forSave(
        error(ApiErrorKind.validation, status: 422, message: text),
      );

      expect(
        mapped.message,
        text,
        reason: 'the generic "check the form" text would hide the real reason',
      );
      expect(mapped.fieldErrors, isEmpty);
    });

    test('not found explains that the item or what it refers to is gone', () {
      final mapped = FleetErrorMapper.forSave(
        error(ApiErrorKind.notFound, status: 404),
      );

      expect(mapped.message, contains('no longer exists'));
      expect(mapped.message, isNot(contains('raw server text')));
    });

    test('network errors pass through untouched', () {
      final original = error(ApiErrorKind.network);

      expect(identical(FleetErrorMapper.forSave(original), original), isTrue);
    });
  });

  group('forAction (delete / end assignment)', () {
    test('a 404 means it was already removed', () {
      final mapped = FleetErrorMapper.forAction(
        error(ApiErrorKind.notFound, status: 404),
      );

      expect(mapped.message, contains('already been removed'));
    });

    test('a 422 keeps the server explanation', () {
      const text =
          'Rahim Uddin is currently driving DHAKA 1. End the assignment before deleting the driver.';

      expect(
        FleetErrorMapper.forAction(
          error(ApiErrorKind.validation, status: 422, message: text),
        ).message,
        text,
      );
    });

    test('anything else passes through', () {
      final original = error(ApiErrorKind.server, status: 500);

      expect(identical(FleetErrorMapper.forAction(original), original), isTrue);
    });
  });
}
