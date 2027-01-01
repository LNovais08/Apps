import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/screens/agenda_screen.dart';
import 'package:app_flutter/screens/new_session_screen.dart';
import 'package:app_flutter/screens/patients_screen.dart';
import 'package:app_flutter/screens/pilates_screen.dart';
import 'package:app_flutter/models/patient.dart';
import 'package:app_flutter/models/session.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/widgets/form_submission.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  final _agendaKey = GlobalKey<AgendaScreenState>();

  late final List<Widget> _screens = [
    AgendaScreen(key: _agendaKey),
    PatientsScreen(onSessionCreated: _addSessionToAgenda),
    PilatesScreen(onCreateSession: _createSession),
  ];

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair da conta?'),
        content: const Text('Será preciso entrar novamente para continuar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    var message = 'Você saiu da sua conta.';
    try {
      await ApiClient.instance.logout();
    } on ApiException {
      message =
          'Você saiu, mas a API não confirmou. A sessão expira em até 8 horas.';
    }
    if (mounted) returnToLogin(context, message: message);
  }

  Future<void> _createSession() async {
    final session = await Navigator.of(context).push<Session>(
      MaterialPageRoute(builder: (_) => const NewSessionScreen()),
    );
    if (!mounted || session == null) return;

    _addSessionToAgenda(session);
  }

  void _addSessionToAgenda(Session session) {
    setState(() => _currentIndex = 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _agendaKey.currentState?.addSession(session);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      body: _currentIndex == 0
          ? _HomeTab(
              onViewPatients: () => setState(() => _currentIndex = 2),
              onLogout: _logout,
            )
          : _screens[_currentIndex - 1],
      floatingActionButton: _currentIndex == 1 || _currentIndex == 3
          ? null
          : FloatingActionButton(
              heroTag: null,
              onPressed: _createSession,
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add),
            ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        selectedItemColor: primaryColor,
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
        backgroundColor: Colors.white,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.home_outlined),
            activeIcon: _selectedNavigationIcon(
              Icons.home_outlined,
              primaryColor,
            ),
            label: 'Início',
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.calendar_month_outlined),
            activeIcon: _selectedNavigationIcon(
              Icons.calendar_month_outlined,
              primaryColor,
            ),
            label: 'Agenda',
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.people_outline),
            activeIcon: _selectedNavigationIcon(
              Icons.people_outline,
              primaryColor,
            ),
            label: 'Pacientes',
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.fitness_center_outlined),
            activeIcon: _selectedNavigationIcon(
              Icons.fitness_center_outlined,
              primaryColor,
            ),
            label: 'Pilates',
          ),
        ],
      ),
    );
  }

  Widget _selectedNavigationIcon(IconData icon, Color primaryColor) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 3),
        decoration: BoxDecoration(
          color: primaryColor.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Icon(icon, size: 20),
      );
}

class _HomeTab extends StatefulWidget {
  final VoidCallback onViewPatients;
  final VoidCallback onLogout;

  const _HomeTab({required this.onViewPatients, required this.onLogout});

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  List<Patient> _activePatients = [];
  List<Patient> _archivedPatients = [];
  List<Session> _sessions = [];
  bool _loading = true;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ApiClient.instance;
      final results = await Future.wait<Object>([
        api.listPatients(),
        api.listPatients(archived: true),
        api.listSessions(),
      ]);
      if (!mounted || generation != _generation) return;
      setState(() {
        _activePatients = results[0] as List<Patient>;
        _archivedPatients = results[1] as List<Patient>;
        _sessions = results[2] as List<Session>;
        _loading = false;
      });
    } on SessionExpiredException {
      if (mounted && generation == _generation) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    final now = DateTime.now();
    final today = _sessions
        .where(
          (s) =>
              s.status == SessionStatus.scheduled &&
              s.startTime.year == now.year &&
              s.startTime.month == now.month &&
              s.startTime.day == now.day,
        )
        .length;
    final upcoming =
        _sessions
            .where(
              (s) =>
                  s.status == SessionStatus.scheduled &&
                  s.startTime.isAfter(now),
            )
            .toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final completed = _sessions
        .where((s) => s.status == SessionStatus.completed)
        .length;
    final monthlyClosed = _sessions.where(
      (s) =>
          s.startTime.year == now.year &&
          s.startTime.month == now.month &&
          (s.status == SessionStatus.completed ||
              s.status == SessionStatus.cancelled ||
              s.status == SessionStatus.noShow),
    );
    final closedCount = monthlyClosed.length;
    final monthlyCompleted = monthlyClosed
        .where((s) => s.status == SessionStatus.completed)
        .length;

    return SafeArea(
      child: CustomScrollView(
        slivers: [
          // App Bar customizada
          SliverAppBar(
            pinned: true,
            floating: true,
            snap: true,
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            elevation: 0,
            automaticallyImplyLeading: false,
            titleSpacing: 16,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Início',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  _loading || _error != null
                      ? 'Resumo do consultório'
                      : '$today sessões agendadas hoje',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
              ],
            ),
            actions: [
              _HomeHeaderButton(
                tooltip: 'Notificações',
                icon: Icon(Icons.notifications_outlined, color: primaryColor),
                onPressed: () {},
              ),
              _HomeHeaderButton(
                tooltip: 'Configurações',
                icon: Icon(Icons.settings_outlined, color: primaryColor),
                onPressed: () {},
              ),
              _HomeHeaderButton(
                tooltip: 'Sair',
                icon: Icon(Icons.logout, color: primaryColor),
                onPressed: widget.onLogout,
              ),
              const SizedBox(width: 12),
            ],
          ),

          // Conteúdo
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else if (_error != null)
                    Center(
                      child: Column(
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          TextButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Tentar novamente'),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    _NextSessionCard(sessions: upcoming.take(3).toList()),
                    const SizedBox(height: 20),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Últimos pacientes cadastrados',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: widget.onViewPatients,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            minimumSize: const Size(0, 40),
                          ),
                          child: Text(
                            'Ver todos',
                            style: TextStyle(
                              color: primaryColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),

                    if (_activePatients.isEmpty)
                      const Text('Nenhum paciente ativo cadastrado.')
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _activePatients.length.clamp(0, 3),
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final patient = _activePatients[index];
                          return _PatientCard(patient: patient);
                        },
                      ),
                    const SizedBox(height: 20),

                    // Estatísticas rápidas
                    Text(
                      'Resumo',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _StatsRow(
                      active: _activePatients.length,
                      archived: _archivedPatients.length,
                      today: today,
                      completed: completed,
                    ),
                    const SizedBox(height: 20),
                    _CompletionCard(
                      closed: closedCount,
                      completed: monthlyCompleted,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeHeaderButton extends StatelessWidget {
  const _HomeHeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final Widget icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFF7F2F9),
      borderRadius: BorderRadius.circular(12),
    ),
    child: IconButton(
      tooltip: tooltip,
      icon: icon,
      iconSize: 20,
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      padding: const EdgeInsets.all(8),
      onPressed: onPressed,
    ),
  );
}

class _NextSessionCard extends StatelessWidget {
  final List<Session> sessions;

  const _NextSessionCard({required this.sessions});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEEE5F5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE0D2E9)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFE4D7EF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.calendar_today_outlined,
              color: primaryColor,
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Próximos atendimentos',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                if (sessions.isEmpty)
                  const Text(
                    'Nenhum atendimento agendado.',
                    style: TextStyle(fontSize: 11),
                  )
                else
                  for (final session in sessions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${session.startTime.day.toString().padLeft(2, '0')}/'
                            '${session.startTime.month.toString().padLeft(2, '0')}/'
                            '${session.startTime.year} • ${session.timeRange}',
                            style: theme.textTheme.bodySmall,
                          ),
                          Text(
                            session.patient.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${session.patient.specialty}${session.room.isEmpty ? '' : ' • ${session.room}'}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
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

class _StatsRow extends StatelessWidget {
  final int active;
  final int archived;
  final int today;
  final int completed;

  const _StatsRow({
    required this.active,
    required this.archived,
    required this.today,
    required this.completed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final stats = [
      {
        'label': 'Agendadas hoje',
        'value': '$today',
        'icon': Icons.calendar_today,
        'color': const Color(0xFF6A4A9C),
      },
      {
        'label': 'Ativos',
        'value': '$active',
        'icon': Icons.people,
        'color': const Color(0xFF4A9C6A),
      },
      {
        'label': 'Arquivados',
        'value': '$archived',
        'icon': Icons.archive,
        'color': const Color(0xFF4A6A9C),
      },
      {
        'label': 'Concluídas (total)',
        'value': '$completed',
        'icon': Icons.check_circle,
        'color': const Color(0xFF9C6A4A),
      },
    ];

    return LayoutBuilder(
      builder: (context, constraints) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: stats.map((stat) {
          return SizedBox(
            width: (constraints.maxWidth - 8) / 2,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBFF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE0D2E9)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: (stat['color'] as Color).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      stat['icon'] as IconData,
                      color: stat['color'] as Color,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          stat['value'] as String,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          stat['label'] as String,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 10,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _CompletionCard extends StatelessWidget {
  const _CompletionCard({required this.closed, required this.completed});

  final int closed;
  final int completed;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE0D2E9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Taxa de conclusão no mês',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEE4F5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  closed == 0
                      ? 'Sem dados'
                      : '${(completed * 100 / closed).toStringAsFixed(1)}%',
                  style: TextStyle(
                    color: primary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (closed > 0) ...[
            const SizedBox(height: 6),
            Text(
              '$completed de $closed sessões encerradas',
              style: const TextStyle(fontSize: 11),
            ),
          ],
          const SizedBox(height: 6),
          const Text(
            'Concluídas ÷ (concluídas + canceladas + faltas), '
            'pela data programada no mês atual.',
            style: TextStyle(fontSize: 11, color: Color(0xFF514858)),
          ),
        ],
      ),
    );
  }
}

class _PatientCard extends StatelessWidget {
  final Patient patient;

  const _PatientCard({required this.patient});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE0D2E9)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: patient.avatarColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              patient.name.isNotEmpty ? patient.name[0].toUpperCase() : '?',
              style: TextStyle(
                color: patient.avatarColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  patient.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  patient.specialty,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: theme.colorScheme.primary),
        ],
      ),
    );
  }
}
