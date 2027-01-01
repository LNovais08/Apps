import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/models/session.dart';
import 'package:app_flutter/screens/new_session_screen.dart' as ns;
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/widgets/form_submission.dart';
import 'package:app_flutter/widgets/session_card.dart';

const _months = [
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

class AgendaScreen extends StatefulWidget {
  const AgendaScreen({super.key});

  @override
  AgendaScreenState createState() => AgendaScreenState();
}

class AgendaScreenState extends State<AgendaScreen> {
  DateTime _selectedDate = DateTime.now();

  List<Session> _sessions = [];
  bool _isLoading = true;
  String? _loadError;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    final generation = ++_loadGeneration;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final sessions = await ApiClient.instance.listSessions();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _sessions = sessions;
        _isLoading = false;
      });
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoading = false;
        _loadError = error.message;
      });
    }
  }

  List<Session> get _todaySessions {
    return _sessions.where((s) {
      return s.startTime.year == _selectedDate.year &&
          s.startTime.month == _selectedDate.month &&
          s.startTime.day == _selectedDate.day;
    }).toList()..sort((a, b) => a.startTime.compareTo(b.startTime));
  }

  Future<void> _openSessionForm([Session? sessionToEdit]) async {
    final session = await Navigator.of(context).push<Object?>(
      MaterialPageRoute(
        builder: (_) => ns.NewSessionScreen(sessionToEdit: sessionToEdit),
      ),
    );
    if (!mounted) return;
    if (session is Session) {
      addSession(session);
    } else {
      // Um envio pode ter concluído depois de o formulário ser fechado.
      await _loadSessions();
    }
  }

  /// Mostra o dia de uma sessão já salva e atualiza a lista.
  void addSession(Session session) {
    if (!mounted) return;
    setState(() => _selectedDate = session.startTime);
    _loadSessions();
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
            if (session.patient.archived) ...[
              const SizedBox(height: 8),
              const Text('Paciente arquivado.'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fechar'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _openSessionForm(session);
            },
            child: const Text('Editar'),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionList() {
    if (_sessions.isEmpty) {
      if (_isLoading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (_loadError != null) return Center(child: _buildLoadError());
    }
    final sessions = _todaySessions;
    if (sessions.isEmpty) {
      return _EmptyAgendaState(selectedDate: _selectedDate);
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: sessions.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final session = sessions[index];
        return SessionCard(
          session: session,
          onTap: () => _showSessionDetails(session),
        );
      },
    );
  }

  Widget _buildLoadError() => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_loadError!, textAlign: TextAlign.center),
        TextButton.icon(
          onPressed: _loadSessions,
          icon: const Icon(Icons.refresh),
          label: const Text('Tentar novamente'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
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
                        onPressed: _openSessionForm,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${_months[_selectedDate.month - 1]} de ${_selectedDate.year}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _CalendarWeekSelector(
                    selectedDate: _selectedDate,
                    onDateSelected: (date) =>
                        setState(() => _selectedDate = date),
                  ),
                ],
              ),
            ),

            // Lista de sessões
            if (_isLoading && _sessions.isNotEmpty)
              const LinearProgressIndicator(minHeight: 2),
            if (_loadError != null && _sessions.isNotEmpty) _buildLoadError(),
            Expanded(child: _buildSessionList()),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        onPressed: _openSessionForm,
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
    return '${date.day} de ${_months[date.month - 1]} de ${date.year}';
  }
}
