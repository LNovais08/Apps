import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:app_flutter/models/patient.dart';
import 'package:app_flutter/models/session.dart';
import 'package:app_flutter/screens/new_session_screen.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/widgets/form_submission.dart';
import 'package:app_flutter/widgets/session_card.dart';
import 'package:app_flutter/utils/patient_record_document.dart';
import 'package:app_flutter/utils/validators.dart';

enum _SessionDetailAction { edit, duplicate }

enum _PatientMoreAction { edit, delete, share, print }

class PatientDetailScreen extends StatefulWidget {
  final Patient patient;
  final ValueChanged<Patient> onPatientUpdated;
  final ValueChanged<Patient> onPatientDeleted;

  const PatientDetailScreen({
    super.key,
    required this.patient,
    required this.onPatientUpdated,
    required this.onPatientDeleted,
  });

  @override
  State<PatientDetailScreen> createState() => _PatientDetailScreenState();
}

class _PatientDetailScreenState extends State<PatientDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late Patient _patient;
  bool _isLoading = true;
  bool _isDeleting = false;
  String? _loadError;

  ApiClient get _api => ApiClient.instance;

  // Alterações e exportações exigem a ficha atual do servidor.
  bool get _canChangeRecord =>
      !_isLoading && !_isDeleting && _loadError == null;

  // Mock sessions for this patient
  final List<Session> _sessions = [
    Session(
      id: '1',
      patient: Patient(
        id: '1',
        name: 'Ana Silva',
        specialty: 'Fisioterapia Ortopédica',
        lastSession: DateTime.now(),
        avatarColor: const Color(0xFF6A4A9C),
      ),
      startTime: DateTime.now().subtract(const Duration(days: 2)),
      endTime: DateTime.now()
          .subtract(const Duration(days: 2))
          .add(const Duration(minutes: 50)),
      type: SessionType.treatment,
      status: SessionStatus.completed,
      room: 'Sala 2',
      notes: 'Paciente relatou melhora na amplitude de movimento. Aplicado exercícios de fortalecimento de quadríceps e alongamento de cadeia posterior.',
    ),
    Session(
      id: '2',
      patient: Patient(
        id: '1',
        name: 'Carlos Santos',
        specialty: 'Fisioterapia Neurológica',
        lastSession: DateTime.now(),
        avatarColor: const Color(0xFF4A9C6A),
      ),
      startTime: DateTime.now().subtract(const Duration(days: 9)),
      endTime: DateTime.now()
          .subtract(const Duration(days: 9))
          .add(const Duration(minutes: 50)),
      type: SessionType.treatment,
      status: SessionStatus.completed,
      room: 'Sala 1',
      notes: 'Início do protocolo de reabilitação pós-operatória. Orientado sobre exercícios domiciliares. Prescrito crioterapia 3x/dia.',
    ),
    Session(
      id: '3',
      patient: Patient(
        id: '1',
        name: 'Maria Oliveira',
        specialty: 'Fisioterapia Respiratória',
        lastSession: DateTime.now(),
        avatarColor: const Color(0xFF9C6A4A),
      ),
      startTime: DateTime.now().subtract(const Duration(days: 16)),
      endTime: DateTime.now()
          .subtract(const Duration(days: 16))
          .add(const Duration(minutes: 50)),
      type: SessionType.evaluation,
      status: SessionStatus.completed,
      room: 'Sala 2',
      notes: 'Avaliação inicial: artroplastia total de joelho direito há 3 semanas. Amplitude: 0-90 graus. Edema moderado. Plano: ganho de arco de movimento, fortalecimento progressivo, marcha.',
    ),
    Session(
      id: '4',
      patient: Patient(
        id: '1',
        name: 'João Pereira',
        specialty: 'Fisioterapia Esportiva',
        lastSession: DateTime.now(),
        avatarColor: const Color(0xFF4A6A9C),
      ),
      startTime: DateTime.now().add(const Duration(days: 3)),
      endTime: DateTime.now()
          .add(const Duration(days: 3))
          .add(const Duration(minutes: 50)),
      type: SessionType.treatment,
      status: SessionStatus.scheduled,
      room: 'Sala 1',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _patient = widget.patient;
    _loadPatient();
  }

  Future<void> _loadPatient() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final patient = await _api.getPatient(widget.patient.id);
      if (!mounted) return;
      setState(() {
        _patient = patient;
        _isLoading = false;
      });
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = error.message;
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverAppBar(
              pinned: true,
              floating: true,
              snap: true,
              expandedHeight: 160,
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.white,
              elevation: innerBoxIsScrolled ? 1 : 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).pop(),
              ),
              actions: [
                IconButton(
                  icon: Icon(Icons.edit, color: primaryColor),
                  tooltip: 'Editar paciente',
                  onPressed: _canChangeRecord ? _editPatient : null,
                ),
                IconButton(
                  icon: Icon(Icons.more_vert, color: primaryColor),
                  onPressed: _canChangeRecord
                      ? () => _showMoreOptions(context)
                      : null,
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                background: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxHeight < 120) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 36,
                              backgroundColor: _patient.avatarColor.withValues(
                                alpha: 0.1,
                              ),
                              child: Text(
                                _patient.name.isNotEmpty
                                    ? _patient.name[0].toUpperCase()
                                    : '?',
                                style: TextStyle(
                                  color: _patient.avatarColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 28,
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    _patient.name,
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _patient.specialty,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                _QuickActionButton(
                                  icon: Icons.add_circle_outline,
                                  label: 'Nova Sessão',
                                  onTap: () => _openNewSession(context),
                                ),
                                const SizedBox(height: 8),
                                _QuickActionButton(
                                  icon: Icons.play_circle_outline,
                                  label: 'Iniciar Sessão',
                                  onTap: _startSession,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _TabBarDelegate(
                TabBar(
                  controller: _tabController,
                  labelColor: primaryColor,
                  unselectedLabelColor: theme.colorScheme.onSurface.withValues(
                    alpha: 0.5,
                  ),
                  indicatorColor: primaryColor,
                  indicatorWeight: 3,
                  labelStyle: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  tabs: const [
                    Tab(text: 'Prontuário'),
                    Tab(text: 'Sessões'),
                    Tab(text: 'Evolução'),
                  ],
                ),
              ),
            ),
          ],
          body: TabBarView(
            controller: _tabController,
            children: [
              _buildMedicalRecordTab(context),
              _buildSessionsTab(context),
              _buildProgressTab(context),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openNewSession(context),
        icon: const Icon(Icons.add),
        label: const Text('Nova Sessão'),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
    );
  }

  Widget _buildMedicalRecordTab(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isLoading || _isDeleting) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
          ],
          if (_loadError != null) ...[
            Text(_loadError!),
            TextButton.icon(
              onPressed: _loadPatient,
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar novamente'),
            ),
            const SizedBox(height: 12),
          ],
          _SectionHeader(title: 'Dados Pessoais', icon: Icons.person_outline),
          const SizedBox(height: 12),
          _InfoCard(child: _buildPatientInfoRows(context)),
          const SizedBox(height: 24),

          _SectionHeader(
            title: 'Anamnese / Histórico Clínico',
            icon: Icons.medical_services_outlined,
          ),
          const SizedBox(height: 12),
          _InfoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _patient.notes?.isNotEmpty == true
                      ? _patient.notes!
                      : 'Nenhuma anamnese registrada.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: _patient.notes?.isNotEmpty == true
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    fontStyle: _patient.notes?.isNotEmpty == true
                        ? FontStyle.normal
                        : FontStyle.italic,
                  ),
                ),
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: _canChangeRecord ? _editAnamnesis : null,
                  icon: Icon(Icons.edit, size: 18, color: primaryColor),
                  label: Text(
                    'Editar anamnese',
                    style: TextStyle(color: primaryColor),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          _SectionHeader(
            title: 'Próximas Sessões',
            icon: Icons.upcoming_outlined,
          ),
          const SizedBox(height: 12),
          _buildUpcomingSessions(context),
        ],
      ),
    );
  }

  Widget _buildPatientInfoRows(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InfoRow(
          icon: Icons.cake_outlined,
          label: 'Data de nascimento',
          value: _patient.birthDate != null
              ? '${_patient.birthDate!.day.toString().padLeft(2, '0')}/${_patient.birthDate!.month.toString().padLeft(2, '0')}/${_patient.birthDate!.year}'
              : 'Não informado',
        ),
        _InfoRow(
          icon: Icons.phone_outlined,
          label: 'Telefone',
          value: _patient.phone ?? 'Não informado',
        ),
        _InfoRow(
          icon: Icons.email_outlined,
          label: 'E-mail',
          value: _patient.email ?? 'Não informado',
        ),
        if (_patient.address != null && _patient.address!.isNotEmpty)
          _InfoRow(
            icon: Icons.location_on_outlined,
            label: 'Endereço',
            value: _patient.address!,
          ),
      ],
    );
  }

  Widget _buildUpcomingSessions(BuildContext context) {
    final theme = Theme.of(context);
    final upcoming =
        _sessions
            .where(
              (s) =>
                  s.status == SessionStatus.inProgress ||
                  (s.status == SessionStatus.scheduled &&
                      s.startTime.isAfter(DateTime.now())),
            )
            .toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));

    if (upcoming.isEmpty) {
      return _InfoCard(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(
                  Icons.event_available,
                  size: 48,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                ),
                const SizedBox(height: 12),
                Text(
                  'Nenhuma sessão agendada',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => _openNewSession(context),
                  icon: const Icon(Icons.add),
                  label: const Text('Agendar nova sessão'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: upcoming
          .map(
            (session) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SessionCard(
                session: session,
                onTap: () => _showSessionDetails(context, session),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildSessionsTab(BuildContext context) {
    final theme = Theme.of(context);
    final pastSessions =
        _sessions
            .where(
              (s) =>
                  s.status == SessionStatus.completed ||
                  s.startTime.isBefore(DateTime.now()),
            )
            .toList()
          ..sort((a, b) => b.startTime.compareTo(a.startTime));

    if (pastSessions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.history,
                size: 64,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 16),
              Text(
                'Nenhuma sessão realizada',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'As sessões concluídas aparecerão aqui',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: pastSessions.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final session = pastSessions[index];
        return SessionCard(
          session: session,
          onTap: () => _showSessionDetails(context, session),
        );
      },
    );
  }

  Widget _buildProgressTab(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            title: 'Resumo do Tratamento',
            icon: Icons.analytics_outlined,
          ),
          const SizedBox(height: 12),
          _InfoCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _ProgressStat(
                        label: 'Total de sessões',
                        value: _sessions.length.toString(),
                        icon: Icons.calendar_today,
                        color: primaryColor,
                      ),
                    ),
                    Expanded(
                      child: _ProgressStat(
                        label: 'Concluídas',
                        value: _sessions
                            .where((s) => s.status == SessionStatus.completed)
                            .length
                            .toString(),
                        icon: Icons.check_circle,
                        color: const Color(0xFF4A9C6A),
                      ),
                    ),
                    Expanded(
                      child: _ProgressStat(
                        label: 'Agendadas',
                        value: _sessions
                            .where((s) => s.status == SessionStatus.scheduled)
                            .length
                            .toString(),
                        icon: Icons.schedule,
                        color: const Color(0xFF9C6A4A),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Divider(color: theme.dividerColor),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _ProgressStat(
                        label: 'Avaliações',
                        value: _sessions
                            .where((s) => s.type == SessionType.evaluation)
                            .length
                            .toString(),
                        icon: Icons.assignment,
                        color: const Color(0xFF6A4A9C),
                      ),
                    ),
                    Expanded(
                      child: _ProgressStat(
                        label: 'Tratamentos',
                        value: _sessions
                            .where((s) => s.type == SessionType.treatment)
                            .length
                            .toString(),
                        icon: Icons.healing,
                        color: const Color(0xFF4A9C6A),
                      ),
                    ),
                    Expanded(
                      child: _ProgressStat(
                        label: 'Reavaliações',
                        value: _sessions
                            .where((s) => s.type == SessionType.reevaluation)
                            .length
                            .toString(),
                        icon: Icons.compare_arrows,
                        color: const Color(0xFF9C4A8A),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          _SectionHeader(
            title: 'Evolução da Amplitude de Movimento',
            icon: Icons.show_chart,
          ),
          const SizedBox(height: 12),
          _InfoCard(
            child: Container(
              height: 200,
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.show_chart,
                    size: 64,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Gráfico de evolução (ADM, força, dor)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Integração com backend para dados reais',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          _SectionHeader(
            title: 'Objetivos do Tratamento',
            icon: Icons.flag_outlined,
          ),
          const SizedBox(height: 12),
          _InfoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _GoalItem(
                  title: 'Recuperar amplitude de movimento completa (0-135°)',
                  progress: 0.65,
                  color: primaryColor,
                ),
                const SizedBox(height: 16),
                _GoalItem(
                  title: 'Eliminar edema e dor ao final do dia',
                  progress: 0.45,
                  color: const Color(0xFF4A9C6A),
                ),
                const SizedBox(height: 16),
                _GoalItem(
                  title: 'Retorno às atividades esportivas (corrida leve)',
                  progress: 0.20,
                  color: const Color(0xFF9C6A4A),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showSessionDetails(
    BuildContext context,
    Session session,
  ) async {
    final theme = Theme.of(context);

    final action = await showModalBottomSheet<_SessionDetailAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Text(
                      'Detalhes da Sessão',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Tipo e status
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: session.type.color.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              session.type.label,
                              style: TextStyle(
                                color: session.type.color,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: session.status.color.withValues(
                                alpha: 0.15,
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              session.status.label,
                              style: TextStyle(
                                color: session.status.color,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (session.status == SessionStatus.inProgress) ...[
                        const SizedBox(height: 16),
                        _SessionElapsedTimer(startTime: session.startTime),
                      ],
                      const SizedBox(height: 24),

                      // Data e horário
                      _DetailRow(
                        icon: Icons.calendar_today,
                        label: 'Data',
                        value:
                            '${session.startTime.day.toString().padLeft(2, '0')}/${session.startTime.month.toString().padLeft(2, '0')}/${session.startTime.year}',
                      ),
                      _DetailRow(
                        icon: Icons.access_time,
                        label: 'Horário',
                        value:
                            '${session.startTime.hour.toString().padLeft(2, '0')}:${session.startTime.minute.toString().padLeft(2, '0')} - ${session.endTime.hour.toString().padLeft(2, '0')}:${session.endTime.minute.toString().padLeft(2, '0')}',
                      ),
                      _DetailRow(
                        icon: Icons.meeting_room,
                        label: 'Sala',
                        value: session.room,
                      ),
                      const SizedBox(height: 24),

                      // Observações
                      if (session.notes != null &&
                          session.notes!.isNotEmpty) ...[
                        Text(
                          'Observações',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: theme.scaffoldBackgroundColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            session.notes!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Actions
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            Navigator.pop(context, _SessionDetailAction.edit),
                        icon: const Icon(Icons.edit),
                        label: const Text('Editar'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.pop(
                          context,
                          _SessionDetailAction.duplicate,
                        ),
                        icon: const Icon(Icons.content_copy),
                        label: const Text('Duplicar'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted) return;
    if (action == _SessionDetailAction.edit) {
      await _editSession(session);
    } else if (action == _SessionDetailAction.duplicate) {
      await _duplicateSession(session);
    }
  }

  Future<void> _editSession(Session session) async {
    final updatedSession = await Navigator.of(context).push<Session>(
      MaterialPageRoute(
        builder: (_) => NewSessionScreen(sessionToEdit: session),
      ),
    );
    if (updatedSession == null || !mounted) return;

    final index = _sessions.indexWhere((item) => item.id == session.id);
    if (index == -1) {
      throw StateError('Sessão não encontrada para atualização.');
    }

    setState(() => _sessions[index] = updatedSession);
  }

  Future<void> _duplicateSession(Session session) async {
    final duplicatedSession = await Navigator.of(context).push<Session>(
      MaterialPageRoute(
        builder: (_) => NewSessionScreen(sessionTemplate: session),
      ),
    );
    if (duplicatedSession == null || !mounted) return;

    setState(() => _sessions.add(duplicatedSession));
  }

  Future<void> _editAnamnesis() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _AnamnesisEditorDialog(
        initialNotes: _patient.notes ?? '',
        onSave: (notes) =>
            _saveChanges({'notes': notes.isEmpty ? null : notes}),
      ),
    );
  }

  Future<void> _editPatient() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _EditPatientDialog(
        patient: _patient,
        onSave: (draft) => _saveChanges(draft.changesFrom(_patient)),
      ),
    );
  }

  Future<void> _saveChanges(Map<String, Object?> changes) async {
    if (changes.isEmpty) return;
    final updatedPatient = await _api.updatePatient(_patient.id, changes);
    widget.onPatientUpdated(updatedPatient);
    if (!mounted) return;
    setState(() => _patient = updatedPatient);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Prontuário atualizado com sucesso.')),
    );
  }

  void _openNewSession(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NewSessionScreen(preSelectedPatient: _patient),
      ),
    );
  }

  Future<void> _startSession() async {
    final session = await Navigator.of(context).push<Session>(
      MaterialPageRoute(
        builder: (_) => NewSessionScreen(
          preSelectedPatient: _patient,
          startImmediately: true,
        ),
      ),
    );
    if (session == null || !mounted) return;

    setState(() => _sessions.add(session));
    await _showSessionDetails(context, session);
  }

  Future<void> _showMoreOptions(BuildContext context) async {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    final action = await showModalBottomSheet<_PatientMoreAction>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outline.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: Icon(Icons.edit, color: primaryColor),
              title: const Text('Editar paciente'),
              onTap: () => Navigator.pop(context, _PatientMoreAction.edit),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red),
              title: const Text(
                'Excluir paciente',
                style: TextStyle(color: Colors.red),
              ),
              onTap: () => Navigator.pop(context, _PatientMoreAction.delete),
            ),
            ListTile(
              leading: Icon(Icons.share, color: primaryColor),
              title: const Text('Compartilhar prontuário'),
              onTap: () => Navigator.pop(context, _PatientMoreAction.share),
            ),
            ListTile(
              leading: Icon(Icons.print, color: primaryColor),
              title: const Text('Imprimir prontuário'),
              onTap: () => Navigator.pop(context, _PatientMoreAction.print),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );

    if (!mounted) return;
    if (action == _PatientMoreAction.edit) {
      await _editPatient();
    } else if (action == _PatientMoreAction.delete) {
      await _confirmDeletePatient();
    } else if (action == _PatientMoreAction.share) {
      await _sharePatientRecord();
    } else if (action == _PatientMoreAction.print) {
      await _printPatientRecord();
    }
  }

  Future<void> _printPatientRecord() async {
    try {
      final printed = await Printing.layoutPdf(
        name: 'Prontuário - ${_patient.name}',
        format: PdfPageFormat.a4,
        onLayout: (format) => buildPatientRecordPdf(_patient, format),
      );
      if (!mounted || !printed) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Prontuário enviado para impressão.')),
      );
    } on Exception catch (error) {
      debugPrint('Falha ao imprimir o prontuário: ${error.runtimeType}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível imprimir o prontuário.'),
        ),
      );
    }
  }

  Future<void> _sharePatientRecord() async {
    final renderObject = context.findRenderObject();
    final sharePositionOrigin =
        renderObject is RenderBox && renderObject.hasSize
        ? renderObject.localToGlobal(Offset.zero) & renderObject.size
        : null;

    try {
      await SharePlus.instance.share(
        ShareParams(
          title: 'Prontuário de ${_patient.name}',
          subject: 'Prontuário de ${_patient.name}',
          text: buildPatientRecordText(_patient),
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
    } on Exception catch (error) {
      debugPrint('Falha ao compartilhar o prontuário: ${error.runtimeType}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível compartilhar o prontuário.'),
        ),
      );
    }
  }

  Future<void> _confirmDeletePatient() async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Excluir paciente?'),
        content: Text(
          'Deseja excluir ${_patient.name} da lista de pacientes? '
          'Esta ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (shouldDelete != true || !mounted) return;

    setState(() => _isDeleting = true);
    try {
      await _api.deletePatient(_patient.id);
      widget.onPatientDeleted(_patient);
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _isDeleting = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}

class _SessionElapsedTimer extends StatefulWidget {
  final DateTime startTime;

  const _SessionElapsedTimer({required this.startTime});

  @override
  State<_SessionElapsedTimer> createState() => _SessionElapsedTimerState();
}

class _SessionElapsedTimerState extends State<_SessionElapsedTimer> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final elapsed = DateTime.now().difference(widget.startTime);
    final duration = elapsed.isNegative ? Duration.zero : elapsed;
    final elapsedText = [
      duration.inHours.toString().padLeft(2, '0'),
      (duration.inMinutes % 60).toString().padLeft(2, '0'),
      (duration.inSeconds % 60).toString().padLeft(2, '0'),
    ].join(':');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          const Expanded(child: Text('Tempo decorrido')),
          Text(
            elapsedText,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnamnesisEditorDialog extends StatefulWidget {
  final String initialNotes;
  final Future<void> Function(String notes) onSave;

  const _AnamnesisEditorDialog({
    required this.initialNotes,
    required this.onSave,
  });

  @override
  State<_AnamnesisEditorDialog> createState() => _AnamnesisEditorDialogState();
}

class _AnamnesisEditorDialogState extends State<_AnamnesisEditorDialog>
    with FormSubmission {
  late final TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _notesController = TextEditingController(text: widget.initialNotes);
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar anamnese'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: TextField(
                controller: _notesController,
                autofocus: true,
                minLines: 5,
                maxLines: 10,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Histórico clínico',
                  hintText:
                      'Registre sintomas, histórico e observações relevantes.',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            buildSaveError(context),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: isSaving
              ? null
              : () => submit(() => widget.onSave(_notesController.text.trim())),
          child: isSaving ? savingIndicator : const Text('Salvar anamnese'),
        ),
      ],
    );
  }
}

class _EditPatientDialog extends StatefulWidget {
  final Patient patient;
  final Future<void> Function(Patient draft) onSave;

  const _EditPatientDialog({required this.patient, required this.onSave});

  @override
  State<_EditPatientDialog> createState() => _EditPatientDialogState();
}

class _EditPatientDialogState extends State<_EditPatientDialog>
    with FormSubmission {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _specialtyController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.patient.name);
    _specialtyController = TextEditingController(
      text: widget.patient.specialty,
    );
    _phoneController = TextEditingController(text: widget.patient.phone ?? '');
    _emailController = TextEditingController(text: widget.patient.email ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _specialtyController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar paciente'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'Nome completo'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Informe o nome'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _specialtyController,
                  decoration: const InputDecoration(labelText: 'Especialidade'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Informe a especialidade'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Telefone (opcional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'E-mail (opcional)',
                  ),
                  validator: (value) {
                    if (value == null ||
                        value.trim().isEmpty ||
                        isValidEmail(value)) {
                      return null;
                    }
                    return 'E-mail inválido';
                  },
                ),
                buildSaveError(context),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: isSaving ? null : _savePatient,
          child: isSaving ? savingIndicator : const Text('Salvar alterações'),
        ),
      ],
    );
  }

  void _savePatient() {
    if (!_formKey.currentState!.validate()) return;

    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();
    final draft = Patient(
      id: widget.patient.id,
      name: _nameController.text.trim(),
      specialty: _specialtyController.text.trim(),
      lastSession: widget.patient.lastSession,
      avatarColor: widget.patient.avatarColor,
      phone: phone.isEmpty ? null : phone,
      email: email.isEmpty ? null : email,
      birthDate: widget.patient.birthDate,
      address: widget.patient.address,
      notes: widget.patient.notes,
    );
    submit(() => widget.onSave(draft));
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  _TabBarDelegate(this.tabBar);

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(color: Colors.white, child: tabBar);
  }

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) =>
      false;
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;

  const _SectionHeader({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Row(
      children: [
        Icon(icon, color: primaryColor, size: 22),
        const SizedBox(width: 8),
        Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  final Widget child;

  const _InfoCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: theme.colorScheme.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: primaryColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: primaryColor.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: primaryColor, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: primaryColor,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _ProgressStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _GoalItem extends StatelessWidget {
  final String title;
  final double progress;
  final Color color;

  const _GoalItem({
    required this.title,
    required this.progress,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            Text(
              '${(progress * 100).toInt()}%',
              style: theme.textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: progress,
            backgroundColor: color.withValues(alpha: 0.1),
            valueColor: AlwaysStoppedAnimation<Color>(color),
            minHeight: 6,
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: theme.colorScheme.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
