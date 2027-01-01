import 'package:app_flutter/screens/agenda_screen.dart';
import 'package:app_flutter/screens/home_screen.dart';
import 'package:app_flutter/screens/new_session_screen.dart';
import 'package:app_flutter/screens/patient_detail_screen.dart';
import 'package:app_flutter/screens/pilates_screen.dart' show PilatesScreen;
import 'package:app_flutter/screens/patients_screen.dart';
import 'package:app_flutter/models/patient.dart';
import 'package:app_flutter/models/session.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/utils/patient_record_document.dart';
import 'package:app_flutter/widgets/session_card.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_patient_api.dart';

void setTestScreenSize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUp(() => ApiClient.instance = FakePatientApi().client);

  test(
    'patient record PDF includes patient details and clinical notes',
    () async {
      const patient = Patient(
        id: 'pdf-test',
        name: 'Joana Exemplo',
        specialty: 'Fisioterapia Ortopédica',
        avatarColor: Color(0xFF6A4A9C),
        phone: '(11) 99999-0000',
        notes: 'Dor lombar recorrente.',
      );

      final text = buildPatientRecordText(patient);
      final pdf = await buildPatientRecordPdf(patient, PdfPageFormat.a4);

      expect(text, contains('Nome: Joana Exemplo'));
      expect(text, contains('Telefone: (11) 99999-0000'));
      expect(text, contains('Dor lombar recorrente.'));
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    },
  );

  testWidgets('a new patient can be added with validated optional contact', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(390, 844));

    await tester.pumpWidget(
      MaterialApp(home: PatientsScreen(onSessionCreated: (_) {})),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Novo paciente'));
    await tester.pumpAndSettle();

    final saveButton = find.text('Salvar paciente');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(find.text('Informe o nome'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Joana Teste');
    await tester.enterText(fields.at(2), 'email-invalido');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(find.text('E-mail inválido'), findsOneWidget);

    await tester.enterText(fields.at(2), 'joana@example.com');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('Joana Teste'), findsOneWidget);
    // Nenhum paciente fictício tem sessão concluída.
    expect(find.text('Sem sessões'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an existing patient can be edited', (tester) async {
    setTestScreenSize(tester, const Size(390, 844));

    await tester.pumpWidget(
      MaterialApp(home: PatientsScreen(onSessionCreated: (_) {})),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Silva'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Editar paciente'));
    await tester.pumpAndSettle();

    expect(find.text('Editar paciente'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).first,
      'Ana Silva Atualizada',
    );
    final saveButton = find.text('Salvar alterações');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('Ana Silva Atualizada'), findsOneWidget);
    expect(find.text('Ana Silva'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('patient details can edit and update the patient list', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(900, 900));

    await tester.pumpWidget(
      MaterialApp(home: PatientsScreen(onSessionCreated: (_) {})),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Silva'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver Detalhes do Paciente'));
    await tester.pumpAndSettle();

    expect(find.byType(PatientDetailScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Editar paciente'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'Ana Editada no Prontuário',
    );
    await tester.tap(find.text('Salvar alterações'));
    await tester.pumpAndSettle();

    expect(find.text('Ana Editada no Prontuário'), findsOneWidget);
    final editAnamnesisButton = find.text('Editar anamnese');
    await tester.ensureVisible(editAnamnesisButton);
    await tester.tap(editAnamnesisButton);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'Paciente relata dor lombar recorrente.',
    );
    await tester.tap(find.text('Salvar anamnese'));
    await tester.pumpAndSettle();

    expect(find.text('Paciente relata dor lombar recorrente.'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back).first);
    await tester.pumpAndSettle();
    expect(find.text('Ana Editada no Prontuário'), findsOneWidget);
    expect(find.text('Ana Silva'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(390, 844), const Size(900, 900)]) {
    testWidgets(
      'patient header keeps name and specialty beside avatar at $size',
      (tester) async {
        setTestScreenSize(tester, size);
        final api = FakePatientApi();
        api.sessions.clear();
        const name = 'Paciente Fictício com Nome Bastante Comprido de Teste';
        const specialty = 'Fisioterapia Ortopédica e Reabilitação';
        api.patients['1']!['name'] = name;
        api.patients['1']!['specialty'] = specialty;
        ApiClient.instance = api.client;
        final patient = Patient.fromJson(api.patients['1']!);

        await tester.pumpWidget(
          MaterialApp(
            home: PatientDetailScreen(
              patient: patient,
              onPatientUpdated: (_) {},
              onPatientArchived: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        final header = find.byType(FlexibleSpaceBar);
        final avatar = tester.getRect(
          find.descendant(of: header, matching: find.byType(CircleAvatar)),
        );
        final nameRect = tester.getRect(
          find.descendant(of: header, matching: find.text(name)),
        );
        final specialtyRect = tester.getRect(
          find.descendant(of: header, matching: find.text(specialty)),
        );
        expect(nameRect.left, greaterThan(avatar.right));
        expect(specialtyRect.left, nameRect.left);
        expect(nameRect.top, greaterThanOrEqualTo(avatar.top - 1));
        expect(specialtyRect.bottom, lessThanOrEqualTo(avatar.bottom + 1));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('upcoming patient sessions open their details', (tester) async {
    setTestScreenSize(tester, const Size(900, 900));

    await tester.pumpWidget(
      MaterialApp(home: PatientsScreen(onSessionCreated: (_) {})),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Silva'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver Detalhes do Paciente'));
    await tester.pumpAndSettle();

    final upcomingSession = find.byType(SessionCard);
    await tester.ensureVisible(upcomingSession);
    await tester.tap(upcomingSession);
    await tester.pumpAndSettle();

    expect(find.text('Detalhes da Sessão'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Agendada'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Sala 1'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(OutlinedButton, 'Editar'));
    await tester.pumpAndSettle();
    expect(find.text('Editar Sessão'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Sala 4');
    final saveChanges = find.text('Salvar Alterações');
    await tester.scrollUntilVisible(
      saveChanges,
      300,
      scrollable: find
          .descendant(
            of: find.byType(NewSessionScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(saveChanges);
    await tester.pumpAndSettle();

    await tester.ensureVisible(upcomingSession);
    await tester.tap(upcomingSession);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Sala 4'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(ElevatedButton, 'Duplicar'));
    await tester.pumpAndSettle();
    expect(find.text('Nova Sessão'), findsOneWidget);
    expect(find.text('Ana Silva'), findsOneWidget);
    expect(find.text('Tratamento'), findsOneWidget);
    final saveSession = find.text('Salvar Sessão');
    await tester.scrollUntilVisible(
      saveSession,
      300,
      scrollable: find
          .descendant(
            of: find.byType(NewSessionScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(saveSession);
    await tester.pumpAndSettle();

    expect(find.byType(SessionCard), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('archiving a patient requires confirmation', (tester) async {
    setTestScreenSize(tester, const Size(900, 900));

    await tester.pumpWidget(
      MaterialApp(home: PatientsScreen(onSessionCreated: (_) {})),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Silva'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver Detalhes do Paciente'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arquivar paciente'));
    await tester.pumpAndSettle();
    expect(find.text('Arquivar paciente?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(PatientDetailScreen), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arquivar paciente'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Arquivar'));
    await tester.pumpAndSettle();

    expect(find.byType(PatientDetailScreen), findsNothing);
    expect(find.text('Ana Silva'), findsNothing);
    expect(find.text('Carlos Santos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sharing a patient record includes profile and anamnesis', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(900, 900));
    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? sharedRecord;
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      expect(call.method, 'share');
      final arguments = call.arguments as Map<Object?, Object?>;
      sharedRecord = arguments['text'] as String?;
      return 'success';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(shareChannel, null));

    await tester.pumpWidget(
      MaterialApp(home: PatientsScreen(onSessionCreated: (_) {})),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Silva'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver Detalhes do Paciente'));
    await tester.pumpAndSettle();

    final editAnamnesisButton = find.text('Editar anamnese');
    await tester.ensureVisible(editAnamnesisButton);
    await tester.tap(editAnamnesisButton);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'Dor lombar recorrente.',
    );
    await tester.tap(find.text('Salvar anamnese'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compartilhar prontuário'));
    await tester.pumpAndSettle();

    expect(sharedRecord, contains('Nome: Ana Silva'));
    expect(sharedRecord, contains('Especialidade: Fisioterapia Ortopédica'));
    expect(sharedRecord, contains('Dor lombar recorrente.'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('starting a session creates an in-progress session', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(390, 844));
    Session? createdSession;

    await tester.pumpWidget(
      MaterialApp(
        home: PatientsScreen(
          onSessionCreated: (session) => createdSession = session,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Silva'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Iniciar Sessão'));
    await tester.pumpAndSettle();

    expect(find.byType(NewSessionScreen), findsOneWidget);
    expect(find.text('Ana Silva'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(ElevatedButton, 'Iniciar Sessão'),
      findsOneWidget,
    );
    await tester.ensureVisible(
      find.widgetWithText(ElevatedButton, 'Iniciar Sessão'),
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Iniciar Sessão'));
    await tester.pumpAndSettle();

    expect(createdSession, isNotNull);
    expect(createdSession!.patient.name, 'Ana Silva');
    expect(createdSession!.status, SessionStatus.inProgress);
    expect(tester.takeException(), isNull);
  });

  testWidgets('patient details show the timer for an in-progress session', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(900, 900));

    await tester.pumpWidget(
      MaterialApp(home: PatientsScreen(onSessionCreated: (_) {})),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Silva'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Iniciar Sessão'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Iniciar Sessão'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ana Silva'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver Detalhes do Paciente'));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar Sessão'), findsNothing);
    expect(find.text('Nova Sessão'), findsOneWidget);
    expect(
      find.widgetWithText(FloatingActionButton, 'Nova Sessão'),
      findsOneWidget,
    );
    final inProgress = find.byType(SessionCard).first;
    await tester.ensureVisible(inProgress);
    await tester.tap(inProgress);
    await tester.pumpAndSettle();

    expect(find.text('Detalhes da Sessão'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Em andamento'),
      ),
      findsOneWidget,
    );
    expect(find.text('Tempo decorrido'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(320, 700),
    const Size(474, 900),
    const Size(900, 900),
  ]) {
    testWidgets(
      'class content stays aligned with and without results at $size',
      (tester) async {
        setTestScreenSize(tester, size);
        final api = FakePatientApi();
        ApiClient.instance = api.client;
        await tester.pumpWidget(const MaterialApp(home: PilatesScreen()));
        await tester.pumpAndSettle();

        final filter = find.byType(SegmentedButton<bool>);
        final title = find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data == 'Turmas' &&
              widget.style?.fontWeight == FontWeight.w700,
        );
        final left = size.width >= 600 ? 296.0 : 16.0;
        expect(tester.getTopLeft(title).dx, left);
        expect(find.text('Nenhuma turma cadastrada.'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(find.text('Todos'), findsOneWidget);
        final contentCenter = size.width >= 600
            ? 280 + (size.width - 280) / 2
            : size.width / 2;
        expect(tester.getCenter(filter).dx, closeTo(contentCenter, 0.1));

        await tester.tap(find.text('Arquivadas'));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(title).dx, left);
        expect(tester.getCenter(filter).dx, closeTo(contentCenter, 0.1));
        expect(find.text('Nenhuma turma arquivada.'), findsOneWidget);

        api.classes['g1'] = {
          'id': 'g1',
          'name': 'Turma Teste',
          'schedule': 'Segunda 10h',
          'instructor': 'Instrutora Fictícia',
          'capacity': 5,
          'color': 0xFF6A4A9C,
          'archived': false,
          'participant_count': 0,
          'waiting_count': 0,
        };
        await tester.tap(find.text('Ativas'));
        await tester.pumpAndSettle();
        final card = find
            .ancestor(
              of: find.text('Turma Teste'),
              matching: find.byType(InkWell),
            )
            .first;
        expect(tester.getTopLeft(title).dx, left);
        expect(tester.getCenter(filter).dx, closeTo(contentCenter, 0.1));
        expect(tester.getTopLeft(card).dx, left);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('class search and availability filters use real class data', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(390, 844));
    final api = FakePatientApi();
    for (final (id, name, instructor, count) in [
      ('g1', 'Turma Manhã', 'Ana Fictícia', 1),
      ('g2', 'Turma Noite', 'Bia Fictícia', 2),
    ]) {
      api.classes[id] = {
        'id': id,
        'name': name,
        'schedule': 'Segunda 10h',
        'instructor': instructor,
        'capacity': 2,
        'color': 0xFF6A4A9C,
        'archived': false,
        'participant_count': count,
        'waiting_count': 0,
      };
    }
    ApiClient.instance = api.client;
    await tester.pumpWidget(const MaterialApp(home: PilatesScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'bia');
    await tester.pumpAndSettle();
    expect(find.text('Turma Manhã'), findsNothing);
    expect(find.text('Turma Noite'), findsOneWidget);
    await tester.tap(find.byTooltip('Limpar busca'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disponíveis'));
    await tester.pumpAndSettle();
    expect(find.text('Turma Manhã'), findsOneWidget);
    expect(find.text('Turma Noite'), findsNothing);
    await tester.ensureVisible(find.text('Indisponíveis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indisponíveis'));
    await tester.pumpAndSettle();
    expect(find.text('Turma Manhã'), findsNothing);
    expect(find.text('Turma Noite'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'inexistente');
    await tester.pumpAndSettle();
    expect(find.text('Nenhuma turma encontrada.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new Pilates class is added to the class list', (tester) async {
    setTestScreenSize(tester, const Size(390, 844));

    await tester.pumpWidget(const MaterialApp(home: PilatesScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.widgetWithText(ElevatedButton, 'Nova Turma'), findsNothing);
    await tester.tap(find.byTooltip('Nova turma'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Pilates Clínico');
    await tester.tap(find.text('Selecionar dias'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seg'));
    await tester.tap(find.text('Qua'));
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selecionar horário').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), 'Dra. Teste');
    await tester.enterText(fields.at(2), '10');
    await tester.tap(find.text('Criar turma'));
    await tester.pumpAndSettle();

    expect(find.text('Pilates Clínico'), findsOneWidget);
    expect(find.text('10 vagas • Disponível'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final newClass = find.text('Pilates Clínico');
    await tester.ensureVisible(newClass);
    await tester.tap(newClass);
    await tester.pumpAndSettle();

    final details = find.byType(AlertDialog);
    expect(
      find.descendant(of: details, matching: find.text('Dra. Teste')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: details, matching: find.text('Seg/Qua • 08:00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: details, matching: find.text('10')),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: details, matching: find.text('Ativa')),
      findsOneWidget,
    );
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Turma Alterada');
    await tester.tap(find.text('Salvar alterações'));
    await tester.pumpAndSettle();
    expect(find.text('Turma Alterada'), findsOneWidget);
    await tester.tap(find.text('Turma Alterada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arquivar'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('0 participante(s) vinculado(s)'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Arquivar'));
    await tester.pumpAndSettle();
    expect(find.text('Turma Alterada'), findsNothing);
    await tester.tap(find.text('Arquivadas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turma Alterada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restaurar'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhuma turma arquivada.'), findsOneWidget);
    await tester.tap(find.text('Ativas'));
    await tester.pumpAndSettle();
    expect(find.text('Turma Alterada'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(320, 700),
    const Size(390, 844),
    const Size(900, 900),
  ]) {
    testWidgets('class details show values and actions at $size', (
      tester,
    ) async {
      setTestScreenSize(tester, size);
      final api = FakePatientApi();
      api.classes['g1'] = {
        'id': 'g1',
        'name': 'Turma Teste',
        'schedule': 'Seg/Qua/Sex • 20:00 - 21:00',
        'instructor': 'Instrutora Teste',
        'capacity': 5,
        'color': 0xFF6A4A9C,
        'archived': false,
        'participant_count': 1,
        'waiting_count': 2,
      };
      ApiClient.instance = api.client;
      await tester.pumpWidget(const MaterialApp(home: PilatesScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turma Teste'));
      await tester.pumpAndSettle();

      final details = find.byType(AlertDialog);
      for (final text in [
        'DETALHES DA TURMA',
        'Instrutora Teste',
        'Seg/Qua/Sex • 20:00 - 21:00',
        'Participantes vinculados',
        'Vagas disponíveis',
        'Lista de espera',
        '4',
        '2',
        'Ativa',
        'Fechar',
        'Arquivar',
        'Editar',
        'Inscrições',
      ]) {
        expect(
          find.descendant(of: details, matching: find.text(text)),
          findsOneWidget,
        );
      }
      final dialogRect = tester.getRect(details);
      for (final label in ['Fechar', 'Arquivar', 'Editar', 'Inscrições']) {
        final button = find.ancestor(
          of: find.descendant(of: details, matching: find.text(label)),
          matching: find.byWidgetPredicate(
            (widget) => widget is ButtonStyleButton,
          ),
        );
        final rect = tester.getRect(button);
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.left, greaterThanOrEqualTo(dialogRect.left));
        expect(rect.right, lessThanOrEqualTo(dialogRect.right));
        expect(rect.bottom, lessThanOrEqualTo(dialogRect.bottom));
      }
      final labelLeft = tester
          .getTopLeft(
            find.descendant(of: details, matching: find.text('Instrutor')),
          )
          .dx;
      final nextLabelLeft = tester
          .getTopLeft(
            find.descendant(of: details, matching: find.text('Horário')),
          )
          .dx;
      expect(labelLeft, nextLabelLeft);
      expect(tester.takeException(), isNull);
    });
  }

  for (final schedule in ['Seg/Qua 14h', 'Conforme combinado']) {
    testWidgets('class preserves or converts legacy schedule $schedule', (
      tester,
    ) async {
      setTestScreenSize(tester, const Size(900, 900));
      final api = FakePatientApi();
      api.classes['g1'] = {
        'id': 'g1',
        'name': 'Turma Teste',
        'schedule': schedule,
        'instructor': 'Instrutora',
        'capacity': 5,
        'color': 0xFF6A4A9C,
        'archived': false,
        'participant_count': 0,
        'waiting_count': 0,
      };
      ApiClient.instance = api.client;
      await tester.pumpWidget(const MaterialApp(home: PilatesScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turma Teste'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      if (schedule == 'Seg/Qua 14h') {
        expect(find.text('Seg/Qua'), findsOneWidget);
        expect(find.text('14:00'), findsOneWidget);
      } else {
        expect(
          find.textContaining('Horário anterior: Conforme combinado'),
          findsOneWidget,
        );
      }
      await tester.enterText(
        find.byType(TextFormField).first,
        'Turma Alterada',
      );
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();
      expect(
        api.classes['g1']!['schedule'],
        schedule == 'Seg/Qua 14h' ? 'Seg/Qua • 14:00' : schedule,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Pilates classes show API errors instead of demo classes', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(390, 844));
    final api = FakePatientApi()..offline = true;
    ApiClient.instance = api.client;
    await tester.pumpWidget(const MaterialApp(home: PilatesScreen()));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Não foi possível conectar à API'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNull,
    );
    expect(find.text('Pilates Solo Iniciante'), findsNothing);
    api.offline = false;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhuma turma cadastrada.'), findsOneWidget);
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('home action appears at full size after returning from agenda', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(900, 900));
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'initial home');
    await tester.tap(find.text('Agenda').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'agenda');
    await tester.tap(find.text('Início'));
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'return home');

    final action = find.byType(FloatingActionButton);
    final transition = find
        .ancestor(of: action, matching: find.byType(ScaleTransition))
        .first;
    expect(tester.widget<ScaleTransition>(transition).scale.value, 1);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byType(NewSessionScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home-created sessions are added to the agenda', (tester) async {
    setTestScreenSize(tester, const Size(900, 900));

    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selecionar paciente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carlos Santos').last);
    await tester.pumpAndSettle();

    final saveButton = find.text('Salvar Sessão');
    await tester.scrollUntilVisible(
      saveButton,
      300,
      scrollable: find
          .descendant(
            of: find.byType(NewSessionScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.byType(SessionCard), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('agenda shows sessions dated for the current day', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(900, 900));

    await tester.pumpWidget(const MaterialApp(home: AgendaScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Carlos Santos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(390, 844), const Size(900, 900)]) {
    testWidgets('agenda updates month and year at $size', (tester) async {
      setTestScreenSize(tester, size);
      ApiClient.instance = FakePatientApi(seeded: false).client;
      final key = GlobalKey<AgendaScreenState>();
      await tester.pumpWidget(MaterialApp(home: AgendaScreen(key: key)));
      await tester.pumpAndSettle();

      final date = DateTime(2026, 12, 31, 10);
      key.currentState!.addSession(
        Session(
          id: 'test',
          patient: const Patient(
            id: 'test',
            name: 'Paciente Teste',
            specialty: 'Fisioterapia',
            avatarColor: Color(0xFF6A4A9C),
          ),
          startTime: date,
          endTime: date.add(const Duration(hours: 1)),
          type: SessionType.treatment,
          status: SessionStatus.scheduled,
          room: '',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('dezembro de 2026'), findsOneWidget);

      await tester.ensureVisible(find.text('1'));
      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();
      expect(find.text('janeiro de 2027'), findsOneWidget);
      expect(find.textContaining('1 de janeiro de 2027'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
