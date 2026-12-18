import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/models/patient.dart';
import 'package:app_flutter/models/session.dart';
import 'package:app_flutter/screens/new_session_screen.dart' as ns;
import 'package:app_flutter/widgets/session_card.dart';

class AgendaScreen extends StatefulWidget {
  const AgendaScreen({super.key});

  @override
  AgendaScreenState createState() => AgendaScreenState();
}

class AgendaScreenState extends State<AgendaScreen> {
  DateTime _selectedDate = DateTime.now();

  late final List<Session> _sessions = [
    Session(
      id: '1',
      patient: Patient(
        id: '1',
        name: 'Ana Silva',
        specialty: 'Fisioterapia Ortopédica',
        lastSession: _selectedDate.subtract(const Duration(days: 2)),
        avatarColor: const Color(0xFF6A4A9C),
      ),
      startTime: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        8,
      ),
      endTime: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        8,
        50,
      ),
      type: SessionType.evaluation,
      status: SessionStatus.scheduled,
      room: 'Sala 2',
    ),
    Session(
      id: '2',
      patient: Patient(
        id: '2',
        name: 'Carlos Santos',
        specialty: 'Fisioterapia Neurológica',
        lastSession: _selectedDate.subtract(const Duration(days: 5)),
        avatarColor: const Color(0xFF4A9C6A),
      ),
      startTime: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        9,
      ),
      endTime: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        9,
        50,
      ),
      type: SessionType.treatment,
      status: SessionStatus.inProgress,
      room: 'Sala 1',
    ),
    Session(
      id: '3',
      patient: Patient(
        id: '3',
        name: 'Maria Oliveira',
        specialty: 'Fisioterapia Respiratória',
        lastSession: _selectedDate.subtract(const Duration(days: 1)),
        avatarColor: const Color(0xFF9C6A4A),
      ),
      startTime: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        10,
        30,
      ),
      endTime: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        11,
        20,
      ),
      type: SessionType.treatment,
      status: SessionStatus.scheduled,
      room: 'Sala 3',
    ),
    Session(
      id: '4',
      patient: Patient(
        id: '4',
        name: 'João Pereira',
        specialty: 'Fisioterapia Esportiva',
        lastSession: _selectedDate.subtract(const Duration(days: 10)),
        avatarColor: const Color(0xFF4A6A9C),
      ),
      startTime: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        14,
      ),
      endTime: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        14,
        50,
      ),
      type: SessionType.reevaluation,
      status: SessionStatus.scheduled,
      room: 'Sala 1',
    ),
    Session(
      id: '5',
      patient: Patient(
        id: '5',
        name: 'Fernanda Costa',
        specialty: 'Fisioterapia Pélvica',
        lastSession: _selectedDate.subtract(const Duration(days: 3)),
        avatarColor: const Color(0xFF9C4A8A),
      ),
      startTime: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        15,
        30,
      ),
      endTime: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        16,
        20,
      ),
      type: SessionType.treatment,
      status: SessionStatus.completed,
      room: 'Sala 2',
    ),
  ];

  List<Session> get _todaySessions {
    return _sessions.where((s) {
      return s.startTime.year == _selectedDate.year &&
          s.startTime.month == _selectedDate.month &&
          s.startTime.day == _selectedDate.day;
    }).toList()..sort((a, b) => a.startTime.compareTo(b.startTime));
  }

  Future<void> _openNewSession() async {
    final session = await Navigator.of(context).push<Session>(
      MaterialPageRoute(builder: (_) => const ns.NewSessionScreen()),
    );
    if (!mounted || session == null) return;
    addSession(session);
  }

  void addSession(Session session) {
    if (!mounted) return;
    setState(() {
      _sessions.add(session);
      _selectedDate = session.startTime;
    });
  }

  void _showSessionDetails(Session session) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(session.patient.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${session.type.label} • ${session.status.label}'),
            const SizedBox(height: 8),
            Text(session.timeRange),
            Text(session.room),
            if (session.notes?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Text(session.notes!),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // Header com calendário
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Agenda',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.add, color: primaryColor, size: 28),
                        onPressed: _openNewSession,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _CalendarWeekSelector(
                    selectedDate: _selectedDate,
                    onDateSelected: (date) =>
                        setState(() => _selectedDate = date),
                  ),
                ],
              ),
            ),

            // Lista de sessões
            Expanded(
              child: _todaySessions.isEmpty
                  ? _EmptyAgendaState(selectedDate: _selectedDate)
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _todaySessions.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final session = _todaySessions[index];
                        return SessionCard(
                          session: session,
                          onTap: () => _showSessionDetails(session),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'agenda-create-session',
        onPressed: _openNewSession,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _CalendarWeekSelector extends StatelessWidget {
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;

  const _CalendarWeekSelector({
    required this.selectedDate,
    required this.onDateSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    // Gerar 7 dias a partir do domingo da semana
    final startOfWeek = selectedDate.subtract(
      Duration(days: selectedDate.weekday % 7),
    );
    final days = List.generate(7, (i) => startOfWeek.add(Duration(days: i)));

    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final day = days[index];
          final isSelected =
              day.year == selectedDate.year &&
              day.month == selectedDate.month &&
              day.day == selectedDate.day;
          final isToday =
              day.year == DateTime.now().year &&
              day.month == DateTime.now().month &&
              day.day == DateTime.now().day;

          return GestureDetector(
            onTap: () => onDateSelected(day),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 56,
              decoration: BoxDecoration(
                color: isSelected
                    ? primaryColor
                    : (isToday
                          ? primaryColor.withValues(alpha: 0.1)
                          : Colors.transparent),
                borderRadius: BorderRadius.circular(16),
                border: isToday && !isSelected
                    ? Border.all(color: primaryColor, width: 2)
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _weekdayName(day.weekday),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isSelected
                          ? Colors.white
                          : theme.colorScheme.onSurface.withValues(alpha: 0.6),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    day.day.toString(),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: isSelected
                          ? Colors.white
                          : theme.colorScheme.onSurface,
                      fontWeight: isSelected || isToday
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (isToday && !isSelected)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: primaryColor,
                        shape: BoxShape.circle,
                      ),
                    )
                  else if (isSelected)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    )
                  else
                    const SizedBox(height: 6),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _weekdayName(int weekday) {
    const names = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];
    return names[weekday % 7];
  }
}

class _EmptyAgendaState extends StatelessWidget {
  final DateTime selectedDate;

  const _EmptyAgendaState({required this.selectedDate});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.calendar_month, size: 48, color: primaryColor),
            ),
            const SizedBox(height: 24),
            Text(
              'Nenhuma sessão agendada',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Toque no + para adicionar uma nova sessão para ${_formatDate(selectedDate)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    const months = [
      'janeiro',
      'fevereiro',
      'março',
      'abril',
      'maio',
      'junho',
      'julho',
      'agosto',
      'setembro',
      'outubro',
      'novembro',
      'dezembro',
    ];
    return '${date.day} de ${months[date.month - 1]}';
  }
}
