import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_frontend/core/network/api_client.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/data/api_auth_repository.dart';

const tokenJson = {
  'accessToken': 'a.b.c',
  'tokenType': 'Bearer',
  'expiresIn': 1800,
  'email': 'admin@stark-vms.local',
};

http.Response json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  late List<http.Request> requests;

  /// A client whose normal timeout is tiny, so "slow" servers are easy to make.
  ApiClient client(Future<http.Response> Function(http.Request) handler) {
    requests = [];
    return ApiClient(
      baseUrl: 'http://api.test',
      timeout: const Duration(milliseconds: 60),
      httpClient: MockClient((r) {
        requests.add(r);
        return handler(r);
      }),
    );
  }

  Future<http.Response> slow(Object body) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return json(body);
  }

  group('the timeout can be raised for one call', () {
    test('a slow server times out with the normal limit', () async {
      final api = client((_) => slow({'ok': true}));

      await expectLater(
        api.get('/x', authenticated: false),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.timeout,
          ),
        ),
      );
    });

    test('the same server answers when that call allows more time', () async {
      final api = client((_) => slow({'ok': true}));

      final result = await api.get(
        '/x',
        authenticated: false,
        timeout: const Duration(seconds: 5),
      );

      expect(result, {'ok': true});
    });

    test('POST takes the override too', () async {
      final api = client((_) => slow({'ok': true}));

      expect(
        await api.post(
          '/x',
          {'a': 1},
          authenticated: false,
          timeout: const Duration(seconds: 5),
        ),
        {'ok': true},
      );
    });
  });

  group('signing in on a server that is still waking up', () {
    test('login waits far longer than a normal request', () async {
      final repo = ApiAuthRepository(client((_) => slow(tokenJson)));

      final session = await repo.login(
        'admin@stark-vms.local',
        'a-long-enough-password',
      );

      expect(session.accessToken, 'a.b.c');
      expect(requests.single.url.path, '/api/v1/auth/login');
    });

    test('sign-up waits as long as sign-in does', () async {
      final repo = ApiAuthRepository(client((_) => slow(tokenJson)));

      final session = await repo.register(
        'new@example.com',
        'a-long-enough-password',
        'code-1234567890',
      );

      expect(session.email, 'admin@stark-vms.local');
    });

    test('other calls keep the normal limit', () async {
      final api = client((_) => slow({'content': []}));

      await expectLater(
        api.get('/api/v1/vehicles'),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('waking the server', () {
    test('asks for the health endpoint without any credentials', () async {
      final repo = ApiAuthRepository(
        client((_) async => json({'status': 'UP'})),
      );

      await repo.wakeServer();

      final r = requests.single;
      expect(r.method, 'GET');
      expect(r.url.path, '/actuator/health');
      expect(r.headers.containsKey('Authorization'), isFalse);
      expect(r.body, isEmpty);
    });

    test('never throws, whatever happens', () async {
      final failures = <Future<http.Response> Function(http.Request)>[
        (_) async => throw http.ClientException('blocked by CORS'),
        (_) async => json({'status': 503}, 503),
        (_) async => json({'status': 404}, 404),
        (_) async => json({'status': 401}, 401),
        (_) => slow({'status': 'UP'}),
      ];
      for (final failure in failures) {
        await ApiAuthRepository(client(failure)).wakeServer();
      }
    });
  });
}
