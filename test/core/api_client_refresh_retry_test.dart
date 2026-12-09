import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk_ai_cfo_platform/core/network/api_client.dart';

/// Scripted adapter: answers each request from a queue and records headers.
class _ScriptedAdapter implements HttpClientAdapter {
  final List<(int, Object?)> responses;
  final List<RequestOptions> requests = [];

  _ScriptedAdapter(this.responses);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final (status, body) = responses.removeAt(0);
    return ResponseBody.fromString(
      jsonEncode(body ?? <String, dynamic>{}),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ApiClient client;
  late HttpClientAdapter originalAdapter;
  var unauthorizedCalls = 0;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    client = ApiClient();
    originalAdapter = client.dio.httpClientAdapter;
    unauthorizedCalls = 0;
    client.onUnauthorized = () => unauthorizedCalls++;
    await client.saveAccessToken('old-access');
    await client.saveRefreshToken('refresh-1');
  });

  tearDown(() async {
    client.dio.httpClientAdapter = originalAdapter;
    client.onUnauthorized = null;
    await client.clearAccessToken();
    await client.clearRefreshToken();
  });

  test(
    'a non-401 failure of the retried request is surfaced, not the stale 401',
    () async {
      final adapter = _ScriptedAdapter([
        (401, {'detail': 'expired'}), // original request
        (200, {'access_token': 'new-access'}), // /auth/refresh
        (500, {'detail': 'boom'}), // retried request
      ]);
      client.dio.httpClientAdapter = adapter;

      await expectLater(
        client.dio.post<dynamic>('/cash/operations', data: {'a': 1}),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            500,
          ),
        ),
      );

      expect(adapter.requests.map((r) => r.path), [
        '/cash/operations',
        '/auth/refresh',
        '/cash/operations',
      ]);
      expect(
        adapter.requests.last.headers['Authorization'],
        'Bearer new-access',
      );
      // A server error after a successful refresh must keep the session.
      expect(unauthorizedCalls, 0);
    },
  );

  test('a successful retry after refresh resolves the original call', () async {
    final adapter = _ScriptedAdapter([
      (401, {'detail': 'expired'}),
      (200, {'access_token': 'new-access'}),
      (200, {'ok': true}),
    ]);
    client.dio.httpClientAdapter = adapter;

    final response = await client.dio.post<dynamic>('/cash/operations');

    expect(response.statusCode, 200);
    expect((response.data as Map)['ok'], isTrue);
    expect(unauthorizedCalls, 0);
  });
}
