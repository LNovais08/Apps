import 'package:app_flutter/models/patient.dart';
import 'package:app_flutter/screens/home_screen.dart';
import 'package:app_flutter/screens/login_screen.dart';
import 'package:app_flutter/screens/patients_screen.dart';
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

  Future<void> openScreen(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: PatientsScreen(onSessionCreated: (_) {})),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDetails(WidgetTester tester) async {
    await tester.tap(find.text('Ana Silva'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver Detalhes do Paciente'));
    await tester.pumpAndSettle();
  }

  testWidgets('empty list shows the empty state', (tester) async {
    ApiClient.instance = FakePatientApi(seeded: false).client;

    await openScreen(tester);

    expect(find.text('Nenhum paciente cadastrado'), findsOneWidget);
  });

  testWidgets('unavailable API shows an error that can be retried', (
    tester,
  ) async {
    api.offline = true;
    await openScreen(tester);

    expect(
      find.textContaining('Não foi possível conectar à API'),
      findsOneWidget,
    );
    expect(find.text('Ana Silva'), findsNothing);

    api.offline = false;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();

    expect(find.text('Ana Silva'), findsOneWidget);
  });

  testWidgets('failed save keeps the form and retry does not duplicate', (
    tester,
  ) async {
    await openScreen(tester);
    await tester.tap(find.byTooltip('Novo paciente'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Joana Teste');

    api.failWithStatus = 500;
    final save = find.text('Salvar paciente');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('Falha simulada.'), findsOneWidget);
    expect(find.text('Joana Teste'), findsOneWidget);

    api.failWithStatus = null;
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final attempts = api.requests.where((item) => item.method == 'POST');
    expect(attempts, hasLength(2));
    expect(attempts.first.body, attempts.last.body);
    expect(find.text('Paciente cadastrado com sucesso.'), findsOneWidget);
    expect(find.text('Joana Teste'), findsOneWidget);
  });

  testWidgets('editing sends only the changed field', (tester) async {
    await openScreen(tester);
    await openDetails(tester);
    await tester.tap(find.byTooltip('Editar paciente'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Ana Alterada');
    await tester.tap(find.text('Salvar alterações'));
    await tester.pumpAndSettle();

    final patch = api.requests.singleWhere((item) => item.method == 'PATCH');
    expect(patch.body, '{"name":"Ana Alterada"}');
  });

  testWidgets('failed delete keeps the patient', (tester) async {
    await openScreen(tester);
    await openDetails(tester);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir paciente'));
    await tester.pumpAndSettle();

    api.failWithStatus = 500;
    await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
    await tester.pumpAndSettle();

    expect(find.text('Falha simulada.'), findsOneWidget);
    expect(find.text('Editar anamnese'), findsOneWidget);
    expect(api.patients, contains('1'));
  });

  testWidgets('expired session returns to the login screen', (tester) async {
    api.failWithStatus = 401;

    await openScreen(tester);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(PatientsScreen), findsNothing);
  });

  testWidgets('logout asks for confirmation and returns to login', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    // A fonte de teste é mais larga que a real e estoura a tela inicial em 390.
    tester.view.physicalSize = const Size(800, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Sair'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Sair'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sair'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('accented names survive the API round trip', () async {
    api.patients['1']!['name'] = 'João Conceição';

    final patients = await api.client.listPatients();

    expect(
      patients.map((Patient item) => item.name),
      contains('João Conceição'),
    );
  });
}
