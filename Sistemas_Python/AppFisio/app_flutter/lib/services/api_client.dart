import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUri = _normalizeBaseUri(baseUrl ?? _defaultBaseUrl);

  static final ApiClient instance = ApiClient();

  final http.Client _client;
  final Uri _baseUri;

  static String get _defaultBaseUrl {
    const configuredUrl = String.fromEnvironment('API_BASE_URL');
    if (configuredUrl.isNotEmpty) return configuredUrl;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  static Uri _normalizeBaseUri(String value) {
    final uri = Uri.parse(value);
    if (!uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError.value(value, 'baseUrl', 'Informe uma URL absoluta.');
    }
    return uri.path.endsWith('/') ? uri : uri.replace(path: '${uri.path}/');
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) {
    return _post('auth/login', {'email': email, 'password': password});
  }

  Future<Map<String, dynamic>> loginWithGoogle({
    required String idToken,
    String? crefito,
  }) {
    return _post('auth/google', {'id_token': idToken, 'crefito': ?crefito});
  }

  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String crefito,
    required String password,
  }) {
    return _post('auth/register', {
      'name': name,
      'email': email,
      'crefito': crefito,
      'password': password,
    });
  }

  Future<void> requestPasswordReset(String email) async {
    await _post('auth/password-reset', {'email': email});
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, Object?> body,
  ) async {
    late final http.Response response;
    try {
      response = await _client
          .post(
            _baseUri.resolve(path),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw ApiException(
        'A API não respondeu a tempo (${_baseUri.host}:${_baseUri.port}).',
      );
    } on http.ClientException {
      throw ApiException(
        'Não foi possível conectar à API em ${_baseUri.host}:${_baseUri.port}. '
        'Verifique se o servidor está ativo e se o endereço pode ser acessado '
        'por este dispositivo.',
      );
    }

    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw ApiException(
        'A API retornou uma resposta inválida (HTTP ${response.statusCode}).',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(_errorMessage(decoded, response.statusCode));
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ApiException('A API retornou dados em formato inesperado.');
    }
    return decoded;
  }

  String _errorMessage(Object? response, int statusCode) {
    if (response is Map<String, dynamic>) {
      final detail = response['detail'];
      if (detail is String && detail.isNotEmpty) return detail;
      if (detail is List) {
        final messages = detail
            .whereType<Map<String, dynamic>>()
            .map((item) => item['msg'])
            .whereType<String>()
            .toList();
        if (messages.isNotEmpty) return messages.join('\n');
      }
    }
    return 'A API retornou um erro (HTTP $statusCode).';
  }
}
