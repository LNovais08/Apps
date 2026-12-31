import 'dart:async';
import 'dart:convert';

import 'package:app_flutter/models/patient.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class SessionExpiredException extends ApiException {
  const SessionExpiredException()
    : super('Sessão expirada. Entre novamente.', statusCode: 401);
}

class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUri = _normalizeBaseUri(baseUrl ?? _defaultBaseUrl);

  /// Substituído nos testes por um cliente com API simulada.
  static ApiClient instance = ApiClient();

  final http.Client _client;
  final Uri _baseUri;

  // Mantido apenas em memória: fechar o app exige um novo login.
  String? _sessionToken;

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

  /// O token é descartado mesmo se a API não puder revogá-lo.
  Future<void> logout() async {
    if (_sessionToken == null) return;
    try {
      await _request('POST', 'auth/logout');
    } on ApiException catch (error) {
      if (error.statusCode != 401) rethrow;
    } finally {
      _sessionToken = null;
    }
  }

  Future<void> requestPasswordReset(String email) async {
    await _post('auth/password-reset', {'email': email});
  }

  Future<List<Patient>> listPatients() async {
    final data = await _request('GET', 'patients');
    if (data is! List) throw _unexpectedData;
    return data.map(_parsePatient).toList();
  }

  Future<Patient> getPatient(String id) async =>
      _parsePatient(await _request('GET', _patientPath(id)));

  /// Reenviar com o mesmo [requestId] não cria um segundo paciente.
  Future<Patient> createPatient(
    Patient patient, {
    required String requestId,
  }) async => _parsePatient(
    await _request(
      'POST',
      'patients',
      body: {...patient.toJson(), 'client_request_id': requestId},
    ),
  );

  Future<Patient> updatePatient(
    String id,
    Map<String, Object?> changes,
  ) async =>
      _parsePatient(await _request('PATCH', _patientPath(id), body: changes));

  Future<void> deletePatient(String id) async {
    try {
      await _request('DELETE', _patientPath(id));
    } on ApiException catch (error) {
      // Já excluído, por exemplo quando a resposta anterior se perdeu.
      if (error.statusCode != 404) rethrow;
    }
  }

  String _patientPath(String id) => 'patients/${Uri.encodeComponent(id)}';

  static const _unexpectedData = ApiException(
    'A API retornou dados em formato inesperado.',
  );

  Patient _parsePatient(Object? data) {
    if (data is Map<String, dynamic>) {
      try {
        return Patient.fromJson(data);
      } on FormatException {
        throw _unexpectedData;
      }
    }
    throw _unexpectedData;
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, Object?> body,
  ) async {
    final data = await _request('POST', path, body: body);
    if (data is! Map<String, dynamic>) throw _unexpectedData;
    return data;
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) async {
    final isAuthRoute = path.startsWith('auth/');
    final request = http.Request(method, _baseUri.resolve(path));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final token = _sessionToken;
    if ((!isAuthRoute || path == 'auth/logout') && token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    late final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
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

    if (!isAuthRoute && response.statusCode == 401) {
      _sessionToken = null;
      throw const SessionExpiredException();
    }
    if (response.statusCode == 204) return null;

    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw ApiException(
        'A API retornou uma resposta inválida (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _errorMessage(decoded, response.statusCode),
        statusCode: response.statusCode,
      );
    }
    if (isAuthRoute) {
      _sessionToken = response.headers['x-session-token'] ?? _sessionToken;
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
            .map((message) => message.replaceFirst('Value error, ', ''))
            .toList();
        if (messages.isNotEmpty) return messages.join('\n');
      }
    }
    return 'A API retornou um erro (HTTP $statusCode).';
  }
}
