import 'dart:convert';

import 'package:app_flutter/screens/home_screen.dart';
import 'package:app_flutter/screens/pilates_participants_screen.dart';
import 'package:app_flutter/screens/pilates_attendance_screen.dart';
import 'package:app_flutter/screens/pilates_screen.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final records = <Map<String, dynamic>>[];
  final groups = <Map<String, dynamic>>[];
  final linkedIds = <String>{};
  var offline = false;
  var rejectSave = false;
  final requests = <http.Request>[];

  setUp(() {
    records.clear();
    groups.clear();
    linkedIds.clear();
    requests.clear();
    offline = false;
    rejectSave = false;
    ApiClient.instance = ApiClient(
      baseUrl: 'http://localhost:9000',
      client: MockClient((request) async {
        requests.add(request);
        if (offline) throw http.ClientException('offline');
        if (request.method == 'GET' &&
            request.url.path.startsWith('/pilates/attendance/history/')) {
          return http.Response('[]', 200);
        }
        if (request.method == 'GET' &&
            (request.url.path == '/patients' ||
                request.url.path == '/sessions')) {
          return http.Response('[]', 200);
        }
        if (request.method == 'GET' && request.url.path == '/pilates/classes') {
          return http.Response(
            jsonEncode(groups.where((g) => g['archived'] == false).toList()),
            200,
          );
        }
        if (request.method == 'GET' && request.url.path.endsWith('/classes')) {
          return http.Response(
            jsonEncode(
              groups.where((g) => linkedIds.contains(g['id'])).toList(),
            ),
            200,
          );
        }
        if (request.method == 'POST' &&
            request.url.path.contains('/classes/')) {
          linkedIds.add(request.url.pathSegments[2]);
          return http.Response('{"status":"confirmed"}', 200);
        }
        if (rejectSave && request.method != 'GET') {
          return http.Response('{"detail":"Falha simulada."}', 500);
        }
        if (request.method == 'GET') {
          return http.Response(jsonEncode(records), 200);
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (request.method == 'POST') {
          records.add({
            ...body..remove('client_request_id'),
            'id': '1',
            'join_date': '2026-01-01',
          });
          return http.Response(jsonEncode(records.single), 201);
        }
        records.single.addAll(body);
        return http.Response(jsonEncode(records.single), 200);
      }),
    );
  });

  Future<void> openScreen(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: PilatesParticipantsScreen()),
    );
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(390, 844), const Size(1100, 900)]) {
    testWidgets('Pilates opens participant management directly at $size', (
      tester,
    ) async {
      records.add({
        'id': '1',
        'name': 'Pessoa Teste',
        'email': 'teste@example.com',
        'phone': '000',
        'class_name': 'Turma Teste',
        'plan': 'Avulso',
        'status': 'active',
        'avatar_color': 0xFF6A4A9C,
        'join_date': '2026-01-01',
      });
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilates').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Participantes').last);
      await tester.pumpAndSettle();

      expect(find.text('Participantes do Pilates'), findsOneWidget);
      expect(find.text('Pessoa Teste'), findsOneWidget);
      expect(find.text('Todos os Participantes'), findsNothing);
      expect(
        find.text('Ver Gerenciamento Completo de Participantes'),
        findsNothing,
      );
      expect(find.byType(FloatingActionButton), findsOneWidget);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Novo Participante'), findsOneWidget);
      Navigator.of(tester.element(find.byType(BottomSheet).last)).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Participantes do Pilates'), findsNothing);
      expect(find.text('Nenhuma turma cadastrada.'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.byTooltip('Nova turma'), findsOneWidget);
      await tester.tap(find.byTooltip('Nova turma'));
      await tester.pumpAndSettle();
      expect(find.text('Criar turma'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final screen in <String, Widget>{
      'participantes': const PilatesParticipantsScreen(),
      'frequência': const PilatesAttendanceScreen(),
    }.entries) {
      testWidgets('${screen.key} returns to the previous page at $size', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => screen.value)),
                  child: const Text('Abrir tela'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir tela'));
        await tester.pumpAndSettle();
        expect(find.byType(BackButton), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.text('Abrir tela'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('class action appears at full size when returning to classes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: PilatesScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Participantes').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pump();

    final action = find.byTooltip('Nova turma');
    final transition = find
        .ancestor(of: action, matching: find.byType(ScaleTransition))
        .first;
    expect(tester.widget<ScaleTransition>(transition).scale.value, 1);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('Criar turma'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty and offline participant lists are distinguished', (
    tester,
  ) async {
    offline = true;
    await openScreen(tester, const Size(390, 844));
    expect(find.byType(BackButton), findsNothing);
    expect(
      find.textContaining('Não foi possível conectar à API'),
      findsOneWidget,
    );
    expect(find.text('Nenhum participante encontrado'), findsNothing);
    offline = false;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhum participante encontrado'), findsOneWidget);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Novo Participante'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('create retry and editing persist through the API', (
    tester,
  ) async {
    await openScreen(tester, const Size(1000, 1000));
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(BottomSheet).last,
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), 'Pessoa Teste');
    await tester.enterText(fields.at(1), 'pessoa@example.com');
    await tester.enterText(fields.at(2), '(00) 00000-0000');
    await tester.enterText(fields.at(3), 'Turma Exemplo');
    final save = find.text('Adicionar Participante');
    await tester.ensureVisible(save);
    rejectSave = true;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Falha simulada.'), findsOneWidget);
    rejectSave = false;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Pessoa Teste'), findsOneWidget);
    final posts = requests.where((r) => r.method == 'POST').toList();
    expect(posts, hasLength(2));
    expect(posts.first.body, posts.last.body);
    await tester.tap(find.text('Pessoa Teste'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhuma frequência encontrada.'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.edit));
    await tester.pump();
    final saveAction = find.widgetWithText(
      FloatingActionButton,
      'Salvar Alterações',
    );
    final transition = find
        .ancestor(of: saveAction, matching: find.byType(ScaleTransition))
        .first;
    expect(tester.widget<ScaleTransition>(transition).scale.value, 1);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Pessoa Alterada');
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();
    expect(find.text('Pessoa Alterada'), findsOneWidget);
    expect(records.single['class_name'], 'Turma Exemplo');
    await tester.tap(find.byIcon(Icons.arrow_back).first);
    await tester.pumpAndSettle();
    expect(find.text('Pessoa Alterada'), findsOneWidget);
  });

  testWidgets('participant explicitly links classes and sees archived links', (
    tester,
  ) async {
    records.add({
      'id': '1',
      'name': 'Pessoa Teste',
      'email': 'teste@example.com',
      'phone': '000',
      'class_name': 'Texto antigo',
      'plan': 'Avulso',
      'status': 'active',
      'avatar_color': 0xFF6A4A9C,
      'join_date': '2026-01-01',
    });
    groups.add({
      'id': 'g1',
      'name': 'Turma Teste',
      'schedule': 'Segunda 10h',
      'instructor': 'Pessoa Instrutora',
      'capacity': 5,
      'color': 0xFF6A4A9C,
      'archived': false,
      'participant_count': 0,
      'waiting_count': 0,
    });
    await openScreen(tester, const Size(1000, 1000));
    await tester.tap(find.text('Pessoa Teste'));
    await tester.pumpAndSettle();
    expect(find.text('Texto antigo'), findsOneWidget);
    expect(find.text('Nenhuma turma vinculada.'), findsOneWidget);
    final link = find.text('Vincular turma');
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turma Teste • Segunda 10h'));
    await tester.pumpAndSettle();
    expect(linkedIds, contains('g1'));
    expect(find.text('Turma Teste'), findsOneWidget);
    groups.single['archived'] = true;
    await tester.tap(find.byIcon(Icons.arrow_back).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pessoa Teste'));
    await tester.pumpAndSettle();
    expect(find.text('Segunda 10h • Arquivada'), findsOneWidget);
    expect(find.text('Texto antigo'), findsOneWidget);
  });
}
