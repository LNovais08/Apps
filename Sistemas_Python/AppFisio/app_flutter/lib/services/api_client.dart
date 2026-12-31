import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:app_flutter/models/patient.dart';
import 'package:app_flutter/models/pilates_attendance.dart';
import 'package:app_flutter/models/pilates_class.dart';
import 'package:app_flutter/models/pilates_enrollment.dart';
import 'package:app_flutter/models/pilates_participant.dart';
import 'package:app_flutter/models/session.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Um por formulário: reenviar após uma falha não duplica o registro.
String newRequestId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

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

  Future<List<Patient>> listPatients({bool archived = false}) async {
    final data = await _request(
      'GET',
      archived ? 'patients?archived=true' : 'patients',
    );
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

  /// O prontuário e o histórico são preservados no servidor.
  Future<void> archivePatient(String id) async {
    await _request('DELETE', _patientPath(id));
  }

  Future<Patient> restorePatient(String id) async =>
      _parsePatient(await _request('POST', '${_patientPath(id)}/restore'));

  Future<List<Session>> listSessions({String? patientId}) async {
    final data = await _request(
      'GET',
      patientId == null
          ? 'sessions'
          : 'sessions?patient_id=${Uri.encodeQueryComponent(patientId)}',
    );
    if (data is! List) throw _unexpectedData;
    return data.map(_parseSession).toList();
  }

  /// Reenviar com o mesmo [requestId] não cria uma segunda sessão.
  Future<Session> createSession(
    Session session, {
    required String requestId,
  }) async => _parseSession(
    await _request(
      'POST',
      'sessions',
      body: {
        ...session.toJson(),
        'patient_id': session.patient.id,
        'client_request_id': requestId,
      },
    ),
  );

  Future<Session> updateSession(Session session) async => _parseSession(
    await _request(
      'PATCH',
      'sessions/${Uri.encodeComponent(session.id)}',
      body: session.toJson(),
    ),
  );

  String _patientPath(String id) => 'patients/${Uri.encodeComponent(id)}';

  Future<List<PilatesParticipant>> listPilatesParticipants() async {
    final data = await _request('GET', 'pilates/participants');
    if (data is! List) throw _unexpectedData;
    return data.map(_parseParticipant).toList();
  }

  Future<PilatesParticipant> getPilatesParticipant(String id) async =>
      _parseParticipant(await _request('GET', _participantPath(id)));

  Future<PilatesParticipant> createPilatesParticipant(
    PilatesParticipant participant, {
    required String requestId,
  }) async => _parseParticipant(
    await _request(
      'POST',
      'pilates/participants',
      body: {...participant.toJson(), 'client_request_id': requestId},
    ),
  );

  Future<PilatesParticipant> updatePilatesParticipant(
    PilatesParticipant participant,
  ) async => _parseParticipant(
    await _request(
      'PATCH',
      _participantPath(participant.id),
      body: participant.toJson(),
    ),
  );

  String _participantPath(String id) =>
      'pilates/participants/${Uri.encodeComponent(id)}';

  Future<List<PilatesClass>> listPilatesClasses({bool archived = false}) async {
    final data = await _request(
      'GET',
      archived ? 'pilates/classes?archived=true' : 'pilates/classes',
    );
    if (data is! List) throw _unexpectedData;
    return data.map(_parsePilatesClass).toList();
  }

  Future<PilatesClass> getPilatesClass(String id) async =>
      _parsePilatesClass(await _request('GET', _classPath(id)));

  Future<PilatesClass> createPilatesClass(
    PilatesClass group, {
    required String requestId,
  }) async => _parsePilatesClass(
    await _request(
      'POST',
      'pilates/classes',
      body: {...group.toJson(), 'client_request_id': requestId},
    ),
  );

  Future<PilatesClass> updatePilatesClass(PilatesClass group) async =>
      _parsePilatesClass(
        await _request('PATCH', _classPath(group.id), body: group.toJson()),
      );

  Future<void> archivePilatesClass(String id) async {
    await _request('DELETE', _classPath(id));
  }

  Future<PilatesClass> restorePilatesClass(String id) async =>
      _parsePilatesClass(await _request('POST', '${_classPath(id)}/restore'));

  Future<List<PilatesClass>> participantPilatesClasses(
    String participantId,
  ) async {
    final data = await _request(
      'GET',
      '${_participantPath(participantId)}/classes',
    );
    if (data is! List) throw _unexpectedData;
    return data.map(_parsePilatesClass).toList();
  }

  Future<List<PilatesEnrollment>> listPilatesEnrollments(String classId) async {
    final data = await _request('GET', '${_classPath(classId)}/enrollments');
    if (data is! List) throw _unexpectedData;
    return data
        .map((item) => _parse(item, PilatesEnrollment.fromJson))
        .toList();
  }

  Future<PilatesEnrollmentStatus> enrollPilatesPerson(
    String classId,
    PilatesPersonKind kind,
    String personId,
  ) async {
    final data = await _request(
      'POST',
      '${_classPath(classId)}/enrollments/${kind.name}/${Uri.encodeComponent(personId)}',
    );
    if (data is Map<String, dynamic> && data['status'] is String) {
      final status = PilatesEnrollmentStatus.values.asNameMap()[data['status']];
      if (status != null) return status;
    }
    throw _unexpectedData;
  }

  Future<void> removePilatesEnrollment(
    String classId,
    PilatesPersonKind kind,
    String personId,
  ) async {
    await _request(
      'DELETE',
      '${_classPath(classId)}/enrollments/${kind.name}/${Uri.encodeComponent(personId)}',
    );
  }

  Future<List<PilatesLesson>> listPilatesLessons(String classId) async {
    final data = await _request('GET', '${_classPath(classId)}/lessons');
    if (data is! List) throw _unexpectedData;
    return data.map((item) => _parse(item, PilatesLesson.fromJson)).toList();
  }

  Future<PilatesLesson> getPilatesLesson(String lessonId) async => _parse(
    await _request('GET', _lessonPath(lessonId)),
    PilatesLesson.fromJson,
  );

  Future<PilatesLesson> createPilatesLesson(
    String classId,
    Map<String, Object?> data,
  ) async => _parse(
    await _request('POST', '${_classPath(classId)}/lessons', body: data),
    PilatesLesson.fromJson,
  );

  Future<PilatesLesson> addPilatesLessonPeople(
    String lessonId,
    Map<String, Object?> data,
  ) async => _parse(
    await _request('POST', '${_lessonPath(lessonId)}/people', body: data),
    PilatesLesson.fromJson,
  );

  Future<PilatesLesson> updatePilatesAttendance(
    String lessonId,
    String attendanceId,
    PilatesAttendanceStatus status,
  ) async => _parse(
    await _request(
      'PATCH',
      '${_lessonPath(lessonId)}/attendance/${Uri.encodeComponent(attendanceId)}',
      body: {'status': status.name},
    ),
    PilatesLesson.fromJson,
  );

  Future<List<PilatesAttendanceHistory>> pilatesAttendanceHistory(
    PilatesPersonKind kind,
    String personId,
  ) async {
    final data = await _request(
      'GET',
      'pilates/attendance/history/${kind.name}/${Uri.encodeComponent(personId)}',
    );
    if (data is! List) throw _unexpectedData;
    return data
        .map((item) => _parse(item, PilatesAttendanceHistory.fromJson))
        .toList();
  }

  Future<List<PilatesAttendanceChange>> pilatesAttendanceChanges(
    String lessonId,
    String attendanceId,
  ) async {
    final data = await _request(
      'GET',
      '${_lessonPath(lessonId)}/attendance/${Uri.encodeComponent(attendanceId)}/changes',
    );
    if (data is! List) throw _unexpectedData;
    return data
        .map((item) => _parse(item, PilatesAttendanceChange.fromJson))
        .toList();
  }

  String _lessonPath(String id) => 'pilates/lessons/${Uri.encodeComponent(id)}';

  String _classPath(String id) => 'pilates/classes/${Uri.encodeComponent(id)}';

  static const _unexpectedData = ApiException(
    'A API retornou dados em formato inesperado.',
  );

  Patient _parsePatient(Object? data) => _parse(data, Patient.fromJson);

  Session _parseSession(Object? data) => _parse(data, Session.fromJson);

  PilatesParticipant _parseParticipant(Object? data) =>
      _parse(data, PilatesParticipant.fromJson);

  PilatesClass _parsePilatesClass(Object? data) =>
      _parse(data, PilatesClass.fromJson);

  T _parse<T>(Object? data, T Function(Map<String, dynamic>) fromJson) {
    if (data is Map<String, dynamic>) {
      try {
        return fromJson(data);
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
