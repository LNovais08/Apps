import 'dart:convert';

import 'package:app_flutter/screens/pilates_class_enrollments_screen.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('back button returns to the previous screen', (tester) async {
    ApiClient.instance = ApiClient(
      baseUrl: 'http://localhost:9000',
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      const PilatesClassEnrollmentsScreen(classId: 'g1'),
                ),
              ),
              child: const Text('Abrir turma'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir turma'));
    await tester.pumpAndSettle();
    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Abrir turma'), findsOneWidget);
  });

  for (final size in [
    const Size(291, 612),
    const Size(390, 844),
    const Size(900, 900),
  ]) {
    testWidgets('enrolls and promotes from waitlist at $size', (tester) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final enrollments = <Map<String, String>>[];
      ApiClient.instance = ApiClient(
        baseUrl: 'http://localhost:9000',
        client: MockClient((request) async {
          final path = request.url.path;
          http.Response json(Object value) => http.Response(
            jsonEncode(value),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
          if (path == '/pilates/classes/g1') {
            return json({
              'id': 'g1',
              'name': 'Turma Teste',
              'schedule': 'Seg • 08:00',
              'instructor': 'Instrutora',
              'capacity': 1,
              'color': 0xFF6A4A9C,
              'archived': false,
              'participant_count': enrollments
                  .where((e) => e['status'] == 'confirmed')
                  .length,
              'waiting_count': enrollments
                  .where((e) => e['status'] == 'waiting')
                  .length,
            });
          }
          if (path == '/pilates/classes/g1/enrollments') {
            return json(enrollments);
          }
          if (path == '/pilates/participants') {
            return json([
              {
                'id': 'p1',
                'name': 'Pessoa Pilates',
                'email': 'pilates@example.com',
                'phone': '000',
                'class_name': '',
                'plan': 'Avulso',
                'status': 'active',
                'avatar_color': 0xFF6A4A9C,
                'join_date': '2026-01-01',
              },
            ]);
          }
          if (path == '/patients') {
            return json([
              {
                'id': 't1',
                'name': 'Paciente Teste',
                'specialty': 'Fisioterapia',
                'avatar_color': 0xFF6A4A9C,
              },
            ]);
          }
          if (path.startsWith('/pilates/classes/g1/enrollments/')) {
            final parts = request.url.pathSegments;
            final kind = parts[4];
            final id = parts[5];
            if (request.method == 'POST') {
              final status = enrollments.isEmpty ? 'confirmed' : 'waiting';
              enrollments.add({
                'kind': kind,
                'person_id': id,
                'name': kind == 'patient' ? 'Paciente Teste' : 'Pessoa Pilates',
                'status': status,
              });
              return json({'status': status});
            }
            if (request.method == 'DELETE') {
              enrollments.removeWhere(
                (item) => item['kind'] == kind && item['person_id'] == id,
              );
              if (enrollments.isNotEmpty) {
                enrollments.first['status'] = 'confirmed';
              }
              return http.Response('', 204);
            }
          }
          return http.Response('{"detail":"Rota inesperada"}', 404);
        }),
      );
      await tester.pumpWidget(
        const MaterialApp(home: PilatesClassEnrollmentsScreen(classId: 'g1')),
      );
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp('Vagas disponíveis: 1 de 1')),
        findsOneWidget,
      );
      expect(find.text('Nenhuma pessoa na lista de espera.'), findsOneWidget);

      await tester.tap(find.text('Inscrever'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paciente Teste'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp('Vagas disponíveis: 0 de 1')),
        findsOneWidget,
      );
      expect(find.text('Indisponível'), findsOneWidget);

      await tester.tap(find.text('Inscrever'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pessoa Pilates'));
      await tester.pumpAndSettle();
      expect(enrollments.last['status'], 'waiting');
      expect(find.text('Pessoa adicionada à lista de espera.'), findsOneWidget);

      await tester.tap(find.byTooltip('Remover inscrição').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remover'));
      await tester.pumpAndSettle();
      expect(enrollments.single['status'], 'confirmed');
      expect(find.text('Paciente Teste'), findsNothing);
      expect(find.text('Pessoa Pilates'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  testWidgets('archived class is read only and reports API errors', (
    tester,
  ) async {
    var offline = true;
    ApiClient.instance = ApiClient(
      baseUrl: 'http://localhost:9000',
      client: MockClient((request) async {
        if (offline) throw http.ClientException('offline');
        final Object body = request.url.path.endsWith('/enrollments')
            ? [
                {
                  'kind': 'patient',
                  'person_id': 't1',
                  'name': 'Paciente Teste',
                  'status': 'confirmed',
                },
              ]
            : {
                'id': 'g1',
                'name': 'Turma Teste',
                'schedule': 'Seg • 08:00',
                'instructor': 'Instrutora',
                'capacity': 1,
                'color': 0xFF6A4A9C,
                'archived': true,
                'participant_count': 1,
                'waiting_count': 0,
              };
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await tester.pumpWidget(
      const MaterialApp(home: PilatesClassEnrollmentsScreen(classId: 'g1')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(find.text('Inscrever'), findsNothing);
    expect(find.text('Vagas disponíveis'), findsNothing);

    offline = false;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Arquivada'), findsOneWidget);
    expect(find.text('Paciente Teste'), findsOneWidget);
    expect(find.text('Inscrever'), findsNothing);
    expect(find.byTooltip('Remover inscrição'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
