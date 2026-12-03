import 'package:flutter_test/flutter_test.dart';
import 'package:vms_frontend/core/format/dates.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/core/network/json_reader.dart';
import 'package:vms_frontend/models/fleet/driver.dart';
import 'package:vms_frontend/models/fleet/maintenance_record.dart';
import 'package:vms_frontend/models/fleet/vehicle_document.dart';

void main() {
  group('dates', () {
    test('apiDate pads month and day', () {
      expect(apiDate(DateTime(2026, 3, 7)), '2026-03-07');
    });

    test('parses a valid calendar date and rejects impossible ones', () {
      expect(tryParseApiDate('2026-12-02'), DateTime(2026, 12, 2));
      expect(
        tryParseApiDate('2026-02-31'),
        isNull,
        reason: 'would roll over to March',
      );
      expect(tryParseApiDate('2026-13-01'), isNull);
      expect(tryParseApiDate('02/12/2026'), isNull);
      expect(tryParseApiDate(''), isNull);
    });

    test('display formats are stable', () {
      expect(displayDate(DateTime(2026, 12, 2)), '02 Dec 2026');
      expect(displayDate(DateTime(2027, 1, 15)), '15 Jan 2027');
    });

    test('days remaining reads naturally in every case', () {
      expect(describeDaysRemaining(-3), 'Expired 3 days ago');
      expect(describeDaysRemaining(-1), 'Expired 1 day ago');
      expect(describeDaysRemaining(0), 'Expires today');
      expect(describeDaysRemaining(1), 'Expires in 1 day');
      expect(describeDaysRemaining(9), 'Expires in 9 days');
    });
  });

  group('api enum names', () {
    test('camelCase becomes UPPER_SNAKE', () {
      expect(apiName(MaintenanceStatus.inProgress), 'IN_PROGRESS');
      expect(apiName(DriverStatus.onLeave), 'ON_LEAVE');
      expect(apiName(DocumentType.fitnessCertificate), 'FITNESS_CERTIFICATE');
      expect(apiName(MaintenanceType.tireChange), 'TIRE_CHANGE');
      expect(apiName(DocumentType.taxToken), 'TAX_TOKEN');
      expect(apiName(DriverStatus.active), 'ACTIVE');
    });

    test(
      'every enum value maps to a distinct name the reader can find again',
      () {
        for (final values in <List<Enum>>[
          DriverStatus.values,
          DocumentType.values,
          MaintenanceType.values,
          MaintenanceStatus.values,
        ]) {
          final names = values.map(apiName).toSet();
          expect(names, hasLength(values.length));
        }
      },
    );
  });

  group('JsonObject', () {
    JsonObject obj(Map<String, Object?> m) => JsonObject(m);

    ApiException unreadable(void Function() read) {
      try {
        read();
      } on ApiException catch (e) {
        return e;
      }
      fail('Expected an ApiException');
    }

    test('reads typed values', () {
      final j = obj({
        'name': 'x',
        'n': 4,
        'price': 12.5,
        'whole': 3,
        'flag': true,
        'day': '2026-06-01',
        'at': '2026-06-01T10:00:00Z',
        'status': 'ON_LEAVE',
        'counts': {'Truck': 2},
      });

      expect(j.string('name'), 'x');
      expect(j.integer('n'), 4);
      expect(j.decimal('price'), 12.5);
      expect(
        j.decimal('whole'),
        3.0,
        reason: 'a JSON integer is a valid decimal',
      );
      expect(j.boolean('flag'), isTrue);
      expect(j.date('day'), DateTime(2026, 6, 1));
      expect(j.instant('at').toUtc(), DateTime.utc(2026, 6, 1, 10));
      expect(
        j.enumeration('status', DriverStatus.values),
        DriverStatus.onLeave,
      );
      expect(j.integerMap('counts'), {'Truck': 2});
    });

    test('null is fine for optional reads', () {
      final j = obj({'a': null});

      expect(j.stringOrNull('a'), isNull);
      expect(j.integerOrNull('a'), isNull);
      expect(j.decimalOrNull('a'), isNull);
      expect(j.dateOrNull('a'), isNull);
      expect(j.instantOrNull('a'), isNull);
      expect(j.stringOrNull('missing'), isNull);
    });

    test('wrong types, missing keys and unknown enum values become a readable error', () {
      final j = obj({
        's': 5,
        'i': 'x',
        'd': '2026-02-31',
        'e': 'FLYING',
        'b': 'yes',
      });

      for (final read in <void Function()>[
        () => j.string('s'),
        () => j.integer('i'),
        () => j.string('missing'),
        () => j.date('d'),
        () => j.enumeration('e', DriverStatus.values),
        () => j.boolean('b'),
        () => j.objects('s'),
        () => j.integerMap('s'),
      ]) {
        final e = unreadable(read);
        expect(e.kind, ApiErrorKind.unexpected);
        expect(e.message, contains('could not understand'));
      }
    });

    test(
      'a non-object where an object is required is an error, not a crash',
      () {
        expect(() => JsonObject.of([1, 2]), throwsA(isA<ApiException>()));
        expect(() => JsonObject.of(null), throwsA(isA<ApiException>()));
      },
    );
  });
}
