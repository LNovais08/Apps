import 'dart:convert';

import 'package:app_flutter/models/pilates_attendance.dart';
import 'package:app_flutter/screens/pilates_attendance_screen.dart';
import 'package:app_flutter/screens/pilates_screen.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late bool offline;
  late bool archived;
  late List<Map<String, dynamic>> people;
  late List<Map<String, dynamic>> lessons;
  late Map<String, dynamic>? submitted;

  setUp(() {
    offline = false;
    archived = false;
    submitted = null;
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    people = [
      for (final entry in [
        ('p1', 'Pessoa Um', 'participant', 'present'),
        ('p2', 'Pessoa Dois', 'participant', 'late'),
        ('p3', 'Pessoa Três', 'participant', 'absent'),
        ('p4', 'Pessoa Quatro', 'patient', 'justified'),
        ('p5', 'Pessoa Cinco', 'patient', null),
      ])
        {
          'id': entry.$1,
          'person_id': entry.$1,
          'reference_name': entry.$2,
          'kind': entry.$3,
          'status': entry.$4,
        },
    ];
    lessons = [
      {
        'id': 'lesson1',
        'class_id': 'g1',
        'class_name': 'Turma Teste',
        'archived': false,
        'lesson_date': date,
        'lesson_time': '09:00',
        'utc_offset_minutes': 0,
        'people': people,
      },
      {
        'id': 'lesson2',
        'class_id': 'g1',
        'class_name': 'Turma Teste',
        'archived': false,
        'lesson_date': date,
        'lesson_time': '15:00',
        'utc_offset_minutes': 0,
        'people': <Map<String, dynamic>>[],
      },
    ];
    ApiClient.instance = ApiClient(
      baseUrl: 'http://localhost:9000',
      client: MockClient((request) async {
        if (offline) throw http.ClientException('offline');
        http.Response json(Object data) => http.Response(
          jsonEncode(data),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
        if (request.url.path == '/pilates/classes') {
          if ((request.url.queryParameters['archived'] == 'true') != archived) {
            return json([]);
          }
          return json([
            {
              'id': 'g1',
              'name': 'Turma Teste',
              'schedule': 'Segunda 09:00',
              'instructor': 'Instrutora Fictícia',
              'capacity': 8,
              'color': 0xFF6A4A9C,
              'archived': archived,
              'participant_count': 2,
              'waiting_count': 1,
            },
          ]);
        }
        if (request.url.path == '/pilates/classes/g1/lessons') {
          if (request.method == 'GET') {
            for (final lesson in lessons) {
              lesson['archived'] = archived;
            }
            return json(lessons);
          }
          submitted = jsonDecode(request.body) as Map<String, dynamic>;
          final selected = submitted!['people'] as List<dynamic>;
          final created = {
            'id': 'lesson-new',
            'class_id': 'g1',
            'class_name': 'Turma Teste',
            'archived': false,
            'lesson_date': submitted!['lesson_date'],
            'lesson_time': submitted!['lesson_time'],
            'utc_offset_minutes': submitted!['utc_offset_minutes'],
            'people': [
              for (final item in selected)
                {
                  'id': 'new-${item['person_id']}',
                  'person_id': item['person_id'],
                  'kind': item['kind'],
                  'reference_name': 'Pessoa Selecionada',
                  'status': null,
                },
            ],
          };
          lessons.add(created);
          return json(created);
        }
        if (request.url.path == '/pilates/classes/g1/enrollments') {
          return json([
            {
              'kind': 'participant',
              'person_id': 'p1',
              'name': 'Pessoa Confirmada',
              'status': 'confirmed',
            },
            {
              'kind': 'participant',
              'person_id': 'wait',
              'name': 'Pessoa Espera',
              'status': 'waiting',
            },
          ]);
        }
        if (request.url.path == '/pilates/participants') {
          return json([
            {
              'id': 'wait',
              'name': 'Pessoa Espera',
              'email': 'teste@example.com',
              'phone': '000',
              'class_name': '',
              'plan': 'Avulso',
              'status': 'active',
              'avatar_color': 0xFF6A4A9C,
              'join_date': '2026-01-01',
            },
          ]);
        }
        if (request.url.path == '/patients') return json([]);
        if (request.method == 'PATCH' &&
            request.url.path.startsWith('/pilates/lessons/')) {
          final id = request.url.pathSegments.last;
          final status =
              (jsonDecode(request.body) as Map<String, dynamic>)['status'];
          people.firstWhere((person) => person['id'] == id)['status'] = status;
          return json(lessons.first);
        }
        return http.Response('{"detail":"Rota inesperada."}', 404);
      }),
    );
  });

  Future<void> selectGroup(WidgetTester tester) async {
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turma Teste').last);
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(390, 844), const Size(900, 900)]) {
    testWidgets('shows real attendance and independent lessons at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const MaterialApp(home: PilatesAttendanceScreen()),
      );
      await tester.pumpAndSettle();
      await selectGroup(tester);
      expect(find.text('Aula 09:00'), findsOneWidget);
      expect(find.text('Aula 15:00'), findsOneWidget);
      await tester.tap(find.text('Aula 09:00'));
      await tester.pumpAndSettle();
      expect(find.text('Presentes: 2 (atrasos: 1)'), findsOneWidget);
      expect(find.text('Ausentes: 2 (justificadas: 1)'), findsOneWidget);
      expect(find.text('Total: 5 • Pendentes: 1'), findsOneWidget);
      expect(find.text('Paciente • Justificada'), findsOneWidget);
      await tester.ensureVisible(find.text('Pessoa Cinco'));
      await tester.pumpAndSettle();
      final card = find
          .ancestor(
            of: find.text('Pessoa Cinco'),
            matching: find.byType(ListTile),
          )
          .first;
      await tester.tap(
        find.descendant(
          of: card,
          matching: find.byTooltip('Marcar frequência'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Atraso').last);
      await tester.pumpAndSettle();
      expect(find.text('Presentes: 3 (atrasos: 2)'), findsOneWidget);
      expect(find.text('Total: 5 • Pendentes: 0'), findsOneWidget);
      expect(people.last['status'], 'late');
      await tester.ensureVisible(find.text('Aula 15:00'));
      await tester.tap(find.text('Aula 15:00'));
      await tester.pumpAndSettle();
      expect(find.text('Nenhuma pessoa na lista desta aula.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('API failure does not display demonstration data', (
    tester,
  ) async {
    offline = true;
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Não foi possível conectar à API'),
      findsOneWidget,
    );
    expect(find.textContaining('Presentes:'), findsNothing);
    expect(find.text('Pessoa Um'), findsNothing);
    offline = false;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
  });

  testWidgets('new current lesson excludes waiting list automatically', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    await selectGroup(tester);
    await tester.tap(find.text('Nova aula'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sem horário'));
    await tester.pumpAndSettle();
    expect(find.text('Pessoa Confirmada'), findsOneWidget);
    expect(find.text('Pessoa Espera'), findsNothing);
    await tester.tap(find.text('Pessoa Confirmada'));
    await tester.tap(find.text('Confirmar lista'));
    await tester.pumpAndSettle();
    expect(submitted!['historical_confirmed'], false);
    expect(submitted!['people'], [
      {'kind': 'participant', 'person_id': 'p1'},
    ]);
  });

  testWidgets('retroactive lesson requires manual selection and confirmation', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    await selectGroup(tester);
    await tester.tap(find.textContaining('Data:'));
    await tester.pumpAndSettle();
    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));
    if (yesterday.month != today.month) {
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('${yesterday.day}').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nova aula'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sem horário'));
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, 'Confirmar lista');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'Pessoa Espera'),
          )
          .value,
      false,
    );
    await tester.tap(find.text('Pessoa Espera'));
    await tester.tap(
      find.text('Confirmo manualmente a lista histórica selecionada'),
    );
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(submitted!['historical_confirmed'], true);
    expect(submitted!['people'], [
      {'kind': 'participant', 'person_id': 'wait'},
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pilates attendance tab uses integrated screen', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PilatesScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Frequência').last);
    await tester.pumpAndSettle();
    expect(find.byType(PilatesAttendanceContent), findsOneWidget);
    expect(find.text('Pilates Solo Iniciante'), findsNothing);
  });

  testWidgets('archived class permits corrections but not pending marks', (
    tester,
  ) async {
    archived = true;
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turma Teste • Arquivada').last);
    await tester.pumpAndSettle();
    expect(find.text('Nova aula'), findsNothing);
    await tester.tap(find.text('Aula 09:00'));
    await tester.pumpAndSettle();
    final first = find
        .ancestor(of: find.text('Pessoa Um'), matching: find.byType(ListTile))
        .first;
    final pending = find
        .ancestor(
          of: find.text('Pessoa Cinco'),
          matching: find.byType(ListTile),
        )
        .first;
    final existingMenu = tester
        .widget<PopupMenuButton<PilatesAttendanceStatus>>(
          find.descendant(
            of: first,
            matching: find.byType(PopupMenuButton<PilatesAttendanceStatus>),
          ),
        );
    final pendingMenu = tester.widget<PopupMenuButton<PilatesAttendanceStatus>>(
      find.descendant(
        of: pending,
        matching: find.byType(PopupMenuButton<PilatesAttendanceStatus>),
      ),
    );
    expect(existingMenu.enabled, true);
    expect(pendingMenu.enabled, false);
  });

  testWidgets(
    'failed update does not change attendance and survives reopening',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: PilatesAttendanceScreen()),
      );
      await tester.pumpAndSettle();
      await selectGroup(tester);
      await tester.tap(find.text('Aula 09:00'));
      await tester.pumpAndSettle();
      final tile = find
          .ancestor(of: find.text('Pessoa Um'), matching: find.byType(ListTile))
          .first;
      offline = true;
      await tester.ensureVisible(find.text('Pessoa Um'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: tile,
          matching: find.byTooltip('Marcar frequência'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ausente').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Não foi possível conectar à API'),
        findsOneWidget,
      );
      expect(people.first['status'], 'present');
      offline = false;
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpWidget(
        const MaterialApp(home: PilatesAttendanceScreen()),
      );
      await tester.pumpAndSettle();
      await selectGroup(tester);
      await tester.tap(find.text('Aula 09:00'));
      await tester.pumpAndSettle();
      expect(find.text('Participante • Presente'), findsOneWidget);
    },
  );
}
