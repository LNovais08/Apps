import 'dart:convert';

import 'package:app_flutter/screens/home_screen.dart';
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
  late String? rejectedPerson;
  late List<String> updatedPeople;

  setUp(() {
    offline = false;
    archived = false;
    submitted = null;
    rejectedPerson = null;
    updatedPeople = [];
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
        if (request.url.path == '/patients' ||
            request.url.path == '/sessions') {
          return json([]);
        }
        if (request.method == 'GET' &&
            request.url.path == '/pilates/lessons/lesson1') {
          return json(lessons.first);
        }
        if (request.method == 'GET' &&
            request.url.path ==
                '/pilates/attendance/history/participant/wait') {
          return json([
            {
              'id': 'historic',
              'kind': 'participant',
              'person_id': 'wait',
              'reference_name': 'Pessoa Espera',
              'status': 'late',
              'lesson_id': 'old',
              'class_name': 'Turma Histórica',
              'lesson_date': '2026-01-01',
              'lesson_time': '10:00',
            },
          ]);
        }
        if (request.method == 'GET' &&
            request.url.path ==
                '/pilates/lessons/lesson1/attendance/p1/changes') {
          return json([
            {'status': 'present', 'recorded_at': '2026-01-01T10:00:00Z'},
          ]);
        }
        if (request.method == 'PATCH' &&
            request.url.path.startsWith('/pilates/lessons/')) {
          final id = request.url.pathSegments.last;
          if (id == rejectedPerson) {
            return http.Response('{"detail":"Falha simulada."}', 503);
          }
          final status =
              (jsonDecode(request.body) as Map<String, dynamic>)['status'];
          people.firstWhere((person) => person['id'] == id)['status'] = status;
          updatedPeople.add(id);
          return json(lessons.first);
        }
        return http.Response('{"detail":"Rota inesperada."}', 404);
      }),
    );
  });

  Future<void> selectGroup(WidgetTester tester) async {
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Turma Teste • Segunda 09:00').last);
    await tester.pumpAndSettle();
  }

  Future<void> selectLesson(WidgetTester tester, String label) async {
    final selector = find.byType(DropdownButtonFormField<String>).last;
    await tester.ensureVisible(selector);
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Finder card(String id) => find.byKey(ValueKey('attendance-$id'));

  void expectStat(String name, String value) {
    expect(
      find.descendant(
        of: find.byKey(ValueKey('attendance-$name')),
        matching: find.text(value),
      ),
      findsOneWidget,
    );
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
      expect(
        find.text('Selecione uma aula para ver a frequência.'),
        findsOneWidget,
      );
      await selectLesson(tester, 'Aula 09:00 • lesson1');
      expectStat('total', '5');
      expectStat('present', '2');
      expectStat('absent', '2');
      expectStat('justified', '1');
      expect(find.textContaining('Pendentes: 1'), findsOneWidget);
      expect(find.text('Justificada • Paciente'), findsOneWidget);
      await tester.ensureVisible(find.text('Pessoa Cinco'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: card('p5'), matching: find.byTooltip('Atraso')),
      );
      await tester.pumpAndSettle();
      expectStat('present', '3');
      expect(find.textContaining('Pendentes: 0'), findsOneWidget);
      expect(people.last['status'], 'late');
      await selectLesson(tester, 'Aula 15:00 • lesson2');
      expect(find.text('Nenhuma pessoa na lista desta aula.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [
    const Size(320, 700),
    const Size(390, 844),
    const Size(900, 900),
  ]) {
    testWidgets('attendance controls remain separated at $size', (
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

      final history = tester.getRect(
        find.widgetWithText(OutlinedButton, 'Histórico por pessoa'),
      );
      final selector = tester.getRect(
        find.byType(DropdownButtonFormField<String>).first,
      );
      final date = tester.getRect(find.byTooltip('Dia anterior'));
      final create = tester.getRect(
        find.widgetWithText(OutlinedButton, 'Nova aula'),
      );
      expect(selector.top - history.bottom, greaterThanOrEqualTo(8));
      expect(date.top - selector.bottom, greaterThanOrEqualTo(8));
      expect(create.top, greaterThan(date.bottom));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'same-time lessons stay distinct and date navigation is explicit',
    (tester) async {
      lessons[1]['lesson_time'] = '09:00';
      await tester.pumpWidget(
        const MaterialApp(home: PilatesAttendanceScreen()),
      );
      await tester.pumpAndSettle();
      await selectGroup(tester);
      await selectLesson(tester, 'Aula 09:00 • lesson2');
      expect(find.text('Nenhuma pessoa na lista desta aula.'), findsOneWidget);
      await selectLesson(tester, 'Aula 09:00 • lesson1');
      expectStat('total', '5');
      await tester.ensureVisible(find.byTooltip('Próximo dia'));
      await tester.tap(find.byTooltip('Próximo dia'));
      await tester.pumpAndSettle();
      expect(find.text('Nenhuma aula nesta data.'), findsOneWidget);
      expect(find.byKey(const ValueKey('attendance-total')), findsNothing);
      await tester.tap(find.byTooltip('Dia anterior'));
      await tester.pumpAndSettle();
      expect(
        find.text('Selecione uma aula para ver a frequência.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('one lesson is selected automatically', (tester) async {
    lessons.removeLast();
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    await selectGroup(tester);
    expect(find.text('Aula 09:00'), findsOneWidget);
    expectStat('total', '5');
  });

  testWidgets('person and change histories are loaded from the API', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Histórico por pessoa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pessoa Espera • Participante'));
    await tester.pumpAndSettle();
    expect(find.text('Turma Histórica'), findsOneWidget);
    expect(find.text('2026-01-01 • 10:00 • Atraso'), findsOneWidget);
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();
    await selectGroup(tester);
    await selectLesson(tester, 'Aula 09:00 • lesson1');
    final history = find.descendant(
      of: card('p1'),
      matching: find.byTooltip('Histórico de alterações'),
    );
    await tester.ensureVisible(history);
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(find.text('Alterações: Pessoa Um'), findsOneWidget);
    expect(find.text('Presente'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'changing date resets selection between days with multiple lessons',
    (tester) async {
      final now = DateTime.now();
      final tomorrow = DateTime(now.year, now.month, now.day + 1);
      final date =
          '${tomorrow.year.toString().padLeft(4, '0')}-'
          '${tomorrow.month.toString().padLeft(2, '0')}-'
          '${tomorrow.day.toString().padLeft(2, '0')}';
      lessons.addAll([
        {...lessons.first, 'id': 'lesson3', 'lesson_date': date},
        {...lessons.last, 'id': 'lesson4', 'lesson_date': date},
      ]);
      await tester.pumpWidget(
        const MaterialApp(home: PilatesAttendanceScreen()),
      );
      await tester.pumpAndSettle();
      await selectGroup(tester);
      await selectLesson(tester, 'Aula 09:00 • lesson1');
      await tester.ensureVisible(find.byTooltip('Próximo dia'));
      await tester.tap(find.byTooltip('Próximo dia'));
      await tester.pumpAndSettle();
      expect(
        find.text('Selecione uma aula para ver a frequência.'),
        findsOneWidget,
      );
      await selectLesson(tester, 'Aula 15:00 • lesson4');
      expect(find.text('Nenhuma pessoa na lista desta aula.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('all four statuses persist in a narrow layout', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    people.first['reference_name'] = 'Pessoa Fictícia com Nome Comprido';
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    await selectGroup(tester);
    await selectLesson(tester, 'Aula 09:00 • lesson1');
    for (final (label, status) in [
      ('Ausente', 'absent'),
      ('Atraso', 'late'),
      ('Justificada', 'justified'),
      ('Presente', 'present'),
    ]) {
      final button = find.descendant(
        of: card('p1'),
        matching: find.byTooltip(label),
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(people.first['status'], status);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    await selectGroup(tester);
    await selectLesson(tester, 'Aula 09:00 • lesson1');
    expect(find.text('Presente • Participante'), findsOneWidget);
  });

  testWidgets('bulk marking requires confirmation and saves every change', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    await selectGroup(tester);
    await selectLesson(tester, 'Aula 09:00 • lesson1');
    final bulk = find.text('Marcar todos como presentes');
    await tester.ensureVisible(bulk);
    await tester.tap(bulk);
    await tester.pumpAndSettle();
    expect(find.textContaining('inclusive faltas, atrasos'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(updatedPeople, isEmpty);
    await tester.tap(bulk);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await tester.pumpAndSettle();
    expect(updatedPeople, ['p2', 'p3', 'p4', 'p5']);
    expect(people.every((person) => person['status'] == 'present'), isTrue);
    expectStat('present', '5');
    expectStat('absent', '0');
    expect(find.textContaining('Pendentes: 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bulk marking reports partial API failure', (tester) async {
    rejectedPerson = 'p3';
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    await selectGroup(tester);
    await selectLesson(tester, 'Aula 09:00 • lesson1');
    final bulk = find.text('Marcar todos como presentes');
    await tester.ensureVisible(bulk);
    await tester.tap(bulk);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 de 4 marcações confirmadas'), findsOneWidget);
    expect(updatedPeople, ['p2']);
    expect(people[1]['status'], 'present');
    expect(people[2]['status'], 'absent');
    expectStat('present', '2');
    expectStat('absent', '2');
  });

  testWidgets('session button does not cover Pilates navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilates').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Frequência').last);
    await tester.pumpAndSettle();

    final button = tester.getRect(find.byType(FloatingActionButton));
    final navigation = tester.getRect(find.text('Contribuições').last);
    expect(button.overlaps(navigation), isFalse);
    expect(button.bottom, lessThan(navigation.top));
    await tester.tap(find.text('Contribuições').last);
    await tester.pumpAndSettle();
    expect(find.text('Em Atraso'), findsWidgets);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Nova Sessão'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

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
    expect(find.byKey(const ValueKey('attendance-present')), findsNothing);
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
    expect(find.text('Aula sem horário • lesson-new'), findsOneWidget);
    expect(find.text('Pessoa Selecionada'), findsOneWidget);
  });

  testWidgets('retroactive lesson requires manual selection and confirmation', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();
    await selectGroup(tester);
    await tester.tap(find.byIcon(Icons.calendar_today_outlined));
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
    await tester.tap(find.textContaining('Turma Teste • Segunda 09:00').last);
    await tester.pumpAndSettle();
    expect(find.text('Nova aula'), findsNothing);
    await selectLesson(tester, 'Aula 09:00 • lesson1');
    final existingButton = tester.widget<OutlinedButton>(
      find.descendant(
        of: find.descendant(
          of: card('p1'),
          matching: find.byTooltip('Ausente'),
        ),
        matching: find.byType(OutlinedButton),
      ),
    );
    final pendingButton = tester.widget<OutlinedButton>(
      find.descendant(
        of: find.descendant(
          of: card('p5'),
          matching: find.byTooltip('Ausente'),
        ),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(existingButton.onPressed, isNotNull);
    expect(pendingButton.onPressed, isNull);
    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'Marcar todos como presentes'),
          )
          .onPressed,
      isNull,
    );
    final correction = find.descendant(
      of: card('p1'),
      matching: find.byTooltip('Ausente'),
    );
    await tester.ensureVisible(correction);
    await tester.tap(correction);
    await tester.pumpAndSettle();
    expect(people.first['status'], 'absent');
  });

  testWidgets(
    'failed update does not change attendance and survives reopening',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: PilatesAttendanceScreen()),
      );
      await tester.pumpAndSettle();
      await selectGroup(tester);
      await selectLesson(tester, 'Aula 09:00 • lesson1');
      offline = true;
      await tester.ensureVisible(find.text('Pessoa Um'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: card('p1'), matching: find.byTooltip('Ausente')),
      );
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
      await selectLesson(tester, 'Aula 09:00 • lesson1');
      expect(find.text('Presente • Participante'), findsOneWidget);
    },
  );
}
