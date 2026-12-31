import 'package:app_flutter/screens/agenda_screen.dart';
import 'package:app_flutter/screens/home_screen.dart';
import 'package:app_flutter/screens/new_session_screen.dart';
import 'package:app_flutter/screens/patient_detail_screen.dart';
import 'package:app_flutter/screens/pilates_attendance_screen.dart';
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
    // A última sessão ainda não é persistida, então nenhum paciente a exibe.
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

    final upcomingSession = find.text('João Pereira');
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
    await tester.ensureVisible(saveChanges);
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
    expect(find.text('João Pereira'), findsOneWidget);
    expect(find.text('Tratamento'), findsOneWidget);
    final saveSession = find.text('Salvar Sessão');
    await tester.ensureVisible(saveSession);
    await tester.tap(saveSession);
    await tester.pumpAndSettle();

    expect(find.byType(SessionCard), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting a patient requires confirmation', (tester) async {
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
    await tester.tap(find.text('Excluir paciente'));
    await tester.pumpAndSettle();
    expect(find.text('Excluir paciente?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(PatientDetailScreen), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir paciente'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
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

  testWidgets('starting from patient details shows an elapsed-time timer', (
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

    await tester.tap(find.text('Iniciar Sessão'));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar Sessão'), findsNWidgets(2));

    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Iniciar Sessão'));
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

  testWidgets('attendance registration is added to recent records', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(390, 844));

    await tester.pumpWidget(const MaterialApp(home: PilatesScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Frequência').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Registrar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Beatriz Teste');
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(find.text('Beatriz Teste'), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget);
    expect(find.text('100% presença'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final participant = find.text('Beatriz Teste');
    await tester.ensureVisible(participant);
    await tester.tap(participant);
    await tester.pumpAndSettle();

    final details = find.byType(AlertDialog);
    expect(
      find.descendant(
        of: details,
        matching: find.text('Detalhes da frequência'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: details, matching: find.text('Beatriz Teste')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: details, matching: find.text('1/1 (100%)')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: details, matching: find.textContaining('Presente •')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new Pilates class is added to the class list', (tester) async {
    setTestScreenSize(tester, const Size(390, 844));

    await tester.pumpWidget(const MaterialApp(home: PilatesScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Nova Turma'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Pilates Clínico');
    await tester.enterText(fields.at(1), 'Seg/Qua • 08:00 - 09:00');
    await tester.enterText(fields.at(2), 'Dra. Teste');
    await tester.enterText(fields.at(3), '10');
    await tester.tap(find.text('Criar turma'));
    await tester.pumpAndSettle();

    expect(find.text('Pilates Clínico'), findsOneWidget);
    expect(find.text('0/10 vagas'), findsOneWidget);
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
      find.descendant(
        of: details,
        matching: find.text('Seg/Qua • 08:00 - 09:00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: details, matching: find.text('0/10 vagas')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: details, matching: find.text('Ativa')),
      findsOneWidget,
    );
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
    await tester.tap(find.text('Fernanda Costa').last);
    await tester.pumpAndSettle();

    final saveButton = find.text('Salvar Sessão');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.byType(SessionCard), findsNWidgets(6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('agenda shows sessions dated for the current day', (
    tester,
  ) async {
    setTestScreenSize(tester, const Size(900, 900));

    await tester.pumpWidget(const MaterialApp(home: AgendaScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Ana Silva'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'attendance filters can be changed and search hides non-matches',
    (tester) async {
      setTestScreenSize(tester, const Size(390, 844));

      await tester.pumpWidget(
        const MaterialApp(home: PilatesAttendanceScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ana Paula Ferreira'), findsOneWidget);

      final classFilter = find.byType(DropdownButtonFormField<String>).first;
      await tester.tap(classFilter);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilates Solo Iniciante').last);
      await tester.pumpAndSettle();

      await tester.tap(classFilter);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilates Gestante').last);
      await tester.pumpAndSettle();

      expect(find.text('Mariana Santos'), findsOneWidget);
      expect(find.text('Camila Oliveira'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).last, 'Mariana');
      await tester.pumpAndSettle();

      expect(find.text('Mariana Santos'), findsOneWidget);
      expect(find.text('Camila Oliveira'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('attendance menu records the selected status', (tester) async {
    setTestScreenSize(tester, const Size(390, 844));

    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Não registrado'), findsNWidgets(10));
    final attendanceMenu = find.byType(PopupMenuButton<AttendanceStatus>).first;
    await tester.ensureVisible(attendanceMenu);
    await tester.pumpAndSettle();
    await tester.tap(attendanceMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Presente').last);
    await tester.pumpAndSettle();

    expect(find.text('Presente'), findsOneWidget);
    expect(find.text('Não registrado'), findsNWidgets(9));
  });

  testWidgets('tablet attendance menu opens class selection', (tester) async {
    setTestScreenSize(tester, const Size(1100, 900));

    await tester.pumpWidget(const MaterialApp(home: PilatesAttendanceScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TabletMenuItem).first);
    await tester.pumpAndSettle();

    expect(find.text('Selecionar turma'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
