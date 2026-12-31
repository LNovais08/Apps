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

  final List<Patient> _recentPatients = [
    Patient(
      id: '1',
      name: 'Ana Silva',
      specialty: 'Fisioterapia Ortopédica',
      lastSession: DateTime.now().subtract(const Duration(days: 2)),
      avatarColor: const Color(0xFF6A4A9C),
    ),
    Patient(
      id: '2',
      name: 'Carlos Santos',
      specialty: 'Fisioterapia Neurológica',
      lastSession: DateTime.now().subtract(const Duration(days: 5)),
      avatarColor: const Color(0xFF4A9C6A),
    ),
    Patient(
      id: '3',
      name: 'Maria Oliveira',
      specialty: 'Fisioterapia Respiratória',
      lastSession: DateTime.now().subtract(const Duration(days: 1)),
      avatarColor: const Color(0xFF9C6A4A),
    ),
  ];

  late final List<Widget> _screens = [
    AgendaScreen(key: _agendaKey),
    PatientsScreen(onSessionCreated: _addSessionToAgenda),
    const PilatesScreen(),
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
      body: _currentIndex == 0
          ? _HomeTab(
              recentPatients: _recentPatients,
              onViewPatients: () => setState(() => _currentIndex = 2),
              onLogout: _logout,
            )
          : _screens[_currentIndex - 1],
      floatingActionButton: _currentIndex == 1
          ? null
          : FloatingActionButton(
              heroTag: 'home-create-session',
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
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Início',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_month_outlined),
            activeIcon: Icon(Icons.calendar_month),
            label: 'Agenda',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.people_outline),
            activeIcon: Icon(Icons.people),
            label: 'Pacientes',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.fitness_center_outlined),
            activeIcon: Icon(Icons.fitness_center),
            label: 'Pilates',
          ),
        ],
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  final List<Patient> recentPatients;
  final VoidCallback onViewPatients;

  final VoidCallback onLogout;

  const _HomeTab({
    required this.recentPatients,
    required this.onViewPatients,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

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
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bom dia, Dr. João',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  '3 sessões agendadas hoje',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                icon: Icon(Icons.notifications_outlined, color: primaryColor),
                onPressed: () {},
              ),
              IconButton(
                icon: Icon(Icons.settings_outlined, color: primaryColor),
                onPressed: () {},
              ),
              IconButton(
                tooltip: 'Sair',
                icon: Icon(Icons.logout, color: primaryColor),
                onPressed: onLogout,
              ),
            ],
          ),

          // Conteúdo
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Card de próxima sessão
                  _NextSessionCard(),
                  const SizedBox(height: 24),

                  // Próximos pacientes
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Próximos Pacientes',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextButton(
                        onPressed: onViewPatients,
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
                  const SizedBox(height: 12),

                  // Lista de pacientes recentes
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: recentPatients.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final patient = recentPatients[index];
                      return _PatientCardPlaceholder(patient: patient);
                    },
                  ),
                  const SizedBox(height: 24),

                  // Estatísticas rápidas
                  Text(
                    'Resumo da Semana',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _StatsRow(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NextSessionCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: primaryColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.person, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Próxima sessão',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Ana Silva • 14:30',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Fisioterapia Ortopédica • Sala 2',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'INICIAR',
              style: theme.textTheme.labelLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final stats = [
      {
        'label': 'Sessões',
        'value': '12',
        'icon': Icons.calendar_today,
        'color': const Color(0xFF6A4A9C),
      },
      {
        'label': 'Pacientes',
        'value': '8',
        'icon': Icons.people,
        'color': const Color(0xFF4A9C6A),
      },
      {
        'label': 'Concluídas',
        'value': '10',
        'icon': Icons.check_circle,
        'color': const Color(0xFF9C6A4A),
      },
    ];

    return Row(
      children: stats.map((stat) {
        return Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.all(16),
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
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: (stat['color'] as Color).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    stat['icon'] as IconData,
                    color: stat['color'] as Color,
                    size: 22,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  stat['value'] as String,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  stat['label'] as String,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _PatientCardPlaceholder extends StatelessWidget {
  final Patient patient;

  const _PatientCardPlaceholder({required this.patient});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: patient.avatarColor,
            child: Text(
              patient.name.isNotEmpty ? patient.name[0].toUpperCase() : '?',
              style: const TextStyle(
                color: Colors.white,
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
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${patient.specialty} • Última sessão',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          ),
        ],
      ),
    );
  }
}
