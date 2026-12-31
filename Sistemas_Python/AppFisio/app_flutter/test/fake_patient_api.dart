import 'dart:convert';

import 'package:app_flutter/services/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// API de pacientes em memória, somente com dados fictícios.
class FakePatientApi {
  FakePatientApi({bool seeded = true}) {
    if (!seeded) return;
    _add('1', 'Ana Silva', 'Fisioterapia Ortopédica', 0xFF6A4A9C);
    _add('2', 'Carlos Santos', 'Fisioterapia Neurológica', 0xFF4A9C6A);
    final now = DateTime.now();
    // Uma sessão futura da Ana e uma de hoje do Carlos, para a agenda.
    _addSession('1', '1', now.add(const Duration(days: 3)));
    _addSession('2', '2', DateTime(now.year, now.month, now.day, 9));
  }

  final patients = <String, Map<String, dynamic>>{};
  final sessions = <String, Map<String, dynamic>>{};
  final classes = <String, Map<String, dynamic>>{};
  final requests = <http.Request>[];

  /// Quando definido, as requisições falham como se a API recusasse.
  int? failWithStatus;
  bool offline = false;
  int _nextId = 100;

  late final client = ApiClient(
    baseUrl: 'http://localhost:9000',
    client: MockClient(_handle),
  );

  void _add(String id, String name, String specialty, int color) {
    patients[id] = {
      'id': id,
      'name': name,
      'specialty': specialty,
      'phone': '(00) 00000-0000',
      'email': 'paciente$id@example.com',
      'birth_date': '1990-01-31',
      'address': null,
      'notes': null,
      'avatar_color': color,
    };
  }

  void _addSession(String id, String patientId, DateTime start) {
    sessions[id] = {
      'id': id,
      'patient_id': patientId,
      'start_time': start.toIso8601String(),
      'end_time': start.add(const Duration(minutes: 50)).toIso8601String(),
      'type': 'treatment',
      'status': 'scheduled',
      'room': 'Sala 1',
      'notes': null,
    };
  }

  http.Response _json(Object? body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    if (offline) throw http.ClientException('Connection refused');
    if (failWithStatus case final status?) {
      return _json({'detail': 'Falha simulada.'}, status);
    }

    final segments = request.url.pathSegments;
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    if (segments.length >= 2 &&
        segments[0] == 'pilates' &&
        segments[1] == 'classes') {
      if (segments.length == 2 && request.method == 'GET') {
        final archived = request.url.queryParameters['archived'] == 'true';
        return _json(
          classes.values.where((item) => item['archived'] == archived).toList(),
        );
      }
      if (segments.length == 2 && request.method == 'POST') {
        final id = '${_nextId++}';
        classes[id] = {
          ...body,
          'id': id,
          'archived': false,
          'participant_count': 0,
          'waiting_count': 0,
        }..remove('client_request_id');
        return _json(classes[id], 201);
      }
      final group = classes[segments[2]];
      if (group == null) return _json({'detail': 'Turma não encontrada.'}, 404);
      if (request.method == 'PATCH') group.addAll(body);
      if (request.method == 'DELETE') {
        group['archived'] = true;
        return http.Response('', 204);
      }
      if (segments.length == 4 && segments[3] == 'restore') {
        group['archived'] = false;
      }
      return _json(group);
    }
    if (segments.first == 'sessions') return _handleSessions(request, body);
    if (segments.length == 1) {
      if (request.method == 'GET') {
        final archived = request.url.queryParameters['archived'] == 'true';
        return _json(
          patients.values
              .where((item) => (item['archived'] == true) == archived)
              .toList(),
        );
      }
      final id = '${_nextId++}';
      patients[id] = {...body, 'id': id}..remove('client_request_id');
      return _json(patients[id], 201);
    }

    final id = segments[1];
    final patient = patients[id];
    if (patient == null) {
      return _json({'detail': 'Paciente não encontrado.'}, 404);
    }
    if (request.method == 'DELETE') {
      patient['archived'] = true;
      return http.Response('', 204);
    }
    if (segments.length == 3 && segments[2] == 'restore') {
      patient['archived'] = false;
    }
    if (request.method == 'PATCH') patient.addAll(body);
    return _json(patient);
  }

  http.Response _handleSessions(
    http.Request request,
    Map<String, dynamic> body,
  ) {
    Map<String, dynamic> embed(Map<String, dynamic> session) => {
      ...session,
      'patient': patients[session['patient_id']],
    };

    if (request.method == 'GET') {
      final patientId = request.url.queryParameters['patient_id'];
      final found =
          sessions.values
              .where(
                (item) => patientId == null || item['patient_id'] == patientId,
              )
              .toList()
            ..sort(
              (a, b) =>
                  DateTime.parse(a['start_time'] as String)
                      .compareTo(DateTime.parse(b['start_time'] as String)),
            );
      return _json(found.map(embed).toList());
    }
    if (request.method == 'POST') {
      final id = '${_nextId++}';
      sessions[id] = {...body, 'id': id}..remove('client_request_id');
      return _json(embed(sessions[id]!), 201);
    }
    final session = sessions[request.url.pathSegments[1]];
    if (session == null) {
      return _json({'detail': 'Sessão não encontrada.'}, 404);
    }
    session.addAll(body);
    return _json(embed(session));
  }
}
