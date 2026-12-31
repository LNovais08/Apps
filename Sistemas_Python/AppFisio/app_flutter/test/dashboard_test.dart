import 'package:app_flutter/screens/home_screen.dart';
import 'package:app_flutter/screens/login_screen.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_patient_api.dart';

void main() {
  late FakePatientApi api;

  setUp(() {
    api = FakePatientApi();
    ApiClient.instance = api.client;
  });

  Future<void> openDashboard(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> session(
    String id,
    String patientId,
    DateTime start,
    String status,
  ) => {
    'id': id,
    'patient_id': patientId,
    'start_time': start.toIso8601String(),
    'end_time': start.add(const Duration(minutes: 50)).toIso8601String(),
    'type': 'treatment',
    'status': status,
    'room': 'Sala fictícia',
    'notes': null,
  };

  testWidgets('dashboard calculates counts and current-month rate', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 0);
    api.patients['2']!['archived'] = true;
    api.sessions
      ..clear()
      ..addAll({
        '1': session('1', '1', now.add(const Duration(hours: 1)), 'scheduled'),
        '2': session('2', '1', today, 'scheduled'),
        '3': session('3', '1', today, 'completed'),
        '4': session('4', '1', today, 'cancelled'),
        '5': session('5', '2', today, 'noShow'),
        '6': session(
          '6',
          '1',
          DateTime(now.year, now.month - 1, 1),
          'completed',
        ),
        '7': session(
          '7',
          '2',
          DateTime(now.year, now.month + 1, 15),
          'cancelled',
        ),
      });

    await openDashboard(tester, const Size(390, 844));

    final tomorrow = now.add(const Duration(hours: 1));
    final expectedToday = tomorrow.day == now.day ? 2 : 1;
    expect(find.text('$expectedToday sessões agendadas hoje'), findsOneWidget);
    expect(find.text('Ana Silva'), findsWidgets);
    expect(find.text('Carlos Santos'), findsNothing);
    expect(find.text('33.3%'), findsOneWidget);
    expect(find.text('1 de 3 sessões encerradas'), findsOneWidget);
    for (final entry in {
      'Ativos': '1',
      'Arquivados': '1',
      'Agendadas hoje': '$expectedToday',
      'Concluídas (total)': '2',
    }.entries) {
      final card = find
          .ancestor(of: find.text(entry.key), matching: find.byType(Container))
          .first;
      expect(
        find.descendant(of: card, matching: find.text(entry.value)),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty and offline states never show invented results', (
    tester,
  ) async {
    api = FakePatientApi(seeded: false);
    ApiClient.instance = api.client;
    await openDashboard(tester, const Size(800, 900));
    expect(find.text('Sem dados'), findsOneWidget);
    expect(find.text('Nenhum atendimento agendado.'), findsOneWidget);
    expect(find.text('Nenhum paciente ativo cadastrado.'), findsOneWidget);

    api.offline = true;
    await tester.tap(find.text('Pacientes').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Início').last);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Não foi possível conectar à API'),
      findsOneWidget,
    );
    expect(find.text('Sem dados'), findsNothing);
    expect(find.text('0 sessões agendadas hoje'), findsNothing);
    api.offline = false;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Sem dados'), findsOneWidget);
  });

  for (final size in [
    const Size(320, 700),
    const Size(390, 844),
    const Size(800, 900),
  ]) {
    testWidgets('dashboard summary stays in two columns at $size', (
      tester,
    ) async {
      await openDashboard(tester, size);
      await tester.ensureVisible(find.text('Resumo'));
      await tester.pumpAndSettle();

      final today = tester.getTopLeft(find.text('Agendadas hoje'));
      final active = tester.getTopLeft(find.text('Ativos'));
      final archived = tester.getTopLeft(find.text('Arquivados'));
      final completed = tester.getTopLeft(find.text('Concluídas (total)'));
      expect(active.dx, greaterThan(today.dx));
      expect(active.dy, closeTo(today.dy, 1));
      expect(archived.dx, today.dx);
      expect(archived.dy, greaterThan(today.dy));
      expect(completed.dx, active.dx);
      expect(completed.dy, closeTo(archived.dy, 1));

      await tester.ensureVisible(find.text('Taxa de conclusão no mês'));
      await tester.pumpAndSettle();
      expect(find.text('Sem dados'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('dashboard redirects expired sessions to login', (tester) async {
    api.failWithStatus = 401;
    await openDashboard(tester, const Size(800, 900));
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
