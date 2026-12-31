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
  }

  final patients = <String, Map<String, dynamic>>{};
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
    if (segments.length == 1) {
      if (request.method == 'GET') {
        return _json(patients.values.toList());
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
      patients.remove(id);
      return http.Response('', 204);
    }
    if (request.method == 'PATCH') patient.addAll(body);
    return _json(patient);
  }
}
