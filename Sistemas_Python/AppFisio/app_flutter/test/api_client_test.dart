import 'dart:convert';

import 'package:app_flutter/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('login sends credentials to the configured API path', () async {
    final client = ApiClient(
      baseUrl: 'http://localhost:9000/api',
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/auth/login');
        expect(jsonDecode(request.body), {
          'email': 'fisio@example.com',
          'password': 'secret123',
        });
        return http.Response(
          jsonEncode({
            'id': 1,
            'name': 'Maria Silva',
            'email': 'fisio@example.com',
            'crefito': 'CREFITO 3/123456-F',
          }),
          200,
        );
      }),
    );

    final user = await client.login(
      email: 'fisio@example.com',
      password: 'secret123',
    );

    expect(user['name'], 'Maria Silva');
  });

  test('Google login sends the ID token and optional CREFITO', () async {
    final client = ApiClient(
      baseUrl: 'http://localhost:9000',
      client: MockClient((request) async {
        expect(request.url.path, '/auth/google');
        expect(jsonDecode(request.body), {
          'id_token': 'google-id-token',
          'crefito': 'CREFITO 3/123456-F',
        });
        return http.Response(
          jsonEncode({
            'requires_crefito': false,
            'user': {
              'id': 1,
              'name': 'Maria Silva',
              'email': 'maria@example.com',
              'crefito': 'CREFITO 3/123456-F',
            },
          }),
          200,
        );
      }),
    );

    final response = await client.loginWithGoogle(
      idToken: 'google-id-token',
      crefito: 'CREFITO 3/123456-F',
    );

    expect(response['requires_crefito'], false);
  });

  test('Google login can check if a new account needs CREFITO', () async {
    final client = ApiClient(
      baseUrl: 'http://localhost:9000',
      client: MockClient((request) async {
        expect(jsonDecode(request.body), {'id_token': 'google-id-token'});
        return http.Response(
          jsonEncode({'requires_crefito': true, 'user': null}),
          200,
        );
      }),
    );

    final response = await client.loginWithGoogle(idToken: 'google-id-token');

    expect(response['requires_crefito'], true);
  });

  test('API errors are surfaced to the caller', () async {
    final client = ApiClient(
      baseUrl: 'http://localhost:9000',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'detail': 'E-mail ou senha invalidos.'}),
          401,
        ),
      ),
    );

    await expectLater(
      client.login(email: 'fisio@example.com', password: 'wrong-password'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'E-mail ou senha invalidos.',
        ),
      ),
    );
  });

  test('connection failures include the API host and port', () async {
    final client = ApiClient(
      baseUrl: 'http://localhost:9000',
      client: MockClient((_) async {
        throw http.ClientException('Connection refused');
      }),
    );

    await expectLater(
      client.login(email: 'fisio@example.com', password: 'secret123'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          contains('localhost:9000'),
        ),
      ),
    );
  });
}
