import 'package:app_flutter/models/pilates_attendance.dart';
import 'package:app_flutter/models/pilates_class.dart';
import 'package:app_flutter/models/pilates_enrollment.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/widgets/form_submission.dart';
import 'package:material_ui/material_ui.dart';

class PilatesAttendanceScreen extends StatelessWidget {
  const PilatesAttendanceScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    const content = PilatesAttendanceContent();
    if (embedded) return content;
    return const Scaffold(
      appBar: _AttendanceAppBar(),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: PilatesAttendanceContent(),
      ),
    );
  }
}

class _AttendanceAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _AttendanceAppBar();

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) =>
      AppBar(title: const Text('Frequência do Pilates'));
}

class _PersonOption {
  const _PersonOption(this.kind, this.id, this.name);
  final PilatesPersonKind kind;
  final String id;
  final String name;
  String get key => '${kind.name}:$id';
  Map<String, String> toJson() => {'kind': kind.name, 'person_id': id};
}

class PilatesAttendanceContent extends StatefulWidget {
  const PilatesAttendanceContent({super.key});

  @override
  State<PilatesAttendanceContent> createState() =>
      _PilatesAttendanceContentState();
}

class _PilatesAttendanceContentState extends State<PilatesAttendanceContent> {
  List<PilatesClass> _classes = [];
  PilatesClass? _group;
  List<PilatesLesson> _lessons = [];
  PilatesLesson? _lesson;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  bool _loading = true;
  bool _busy = false;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ApiClient.instance;
      final result = await Future.wait([
        api.listPilatesClasses(),
        api.listPilatesClasses(archived: true),
      ]);
      if (!mounted) return;
      setState(() {
        _classes = [...result[0], ...result[1]];
        _loading = false;
      });
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _selectGroup(PilatesClass group) async {
    final generation = ++_generation;
    setState(() {
      _group = group;
      _lesson = null;
      _lessons = [];
      _loading = true;
      _error = null;
    });
    try {
      final lessons = await ApiClient.instance.listPilatesLessons(group.id);
      if (!mounted || generation != _generation) return;
      setState(() {
        _lessons = lessons;
        final matching = lessons
            .where((item) => item.date == _dateString)
            .toList();
        _lesson = matching.length == 1 ? matching.single : null;
        _loading = false;
      });
    } on SessionExpiredException {
      if (mounted && generation == _generation) returnToLogin(context);
    } on ApiException catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _error = error.message;
        });
      }
    }
  }

  String get _dateString =>
      '${_date.year.toString().padLeft(4, '0')}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final result = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (result != null && mounted) _setDate(result);
  }

  void _setDate(DateTime date) {
    setState(() {
      _date = DateUtils.dateOnly(date);
      final matching = _lessons
          .where((item) => item.date == _dateString)
          .toList();
      _lesson = matching.length == 1 ? matching.single : null;
    });
  }

  Future<List<_PersonOption>> _options(bool historical) async {
    final api = ApiClient.instance;
    if (!historical) {
      final entries = await api.listPilatesEnrollments(_group!.id);
      return entries
          .where((e) => e.status == PilatesEnrollmentStatus.confirmed)
          .map((e) => _PersonOption(e.kind, e.personId, e.name))
          .toList();
    }
    final participants = await api.listPilatesParticipants();
    final patients = await api.listPatients();
    final archivedPatients = await api.listPatients(archived: true);
    return [
      ...participants.map(
        (p) => _PersonOption(PilatesPersonKind.participant, p.id, p.name),
      ),
      ...[
        ...patients,
        ...archivedPatients,
      ].map((p) => _PersonOption(PilatesPersonKind.patient, p.id, p.name)),
    ];
  }

  Future<void> _createLesson() async {
    final group = _group;
    if (group == null || group.archived || _busy) return;
    final withTime = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Horário da aula'),
        content: const Text('Informe o horário, se estiver disponível.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Sem horário'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Escolher horário'),
          ),
        ],
      ),
    );
    if (!mounted || withTime == null) return;
    TimeOfDay? selectedTime;
    if (withTime) {
      selectedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );
      if (!mounted || selectedTime == null) return;
    }
    final local = DateTime(
      _date.year,
      _date.month,
      _date.day,
      selectedTime?.hour ?? 0,
      selectedTime?.minute ?? 0,
    );
    final historical = selectedTime == null
        ? _date.isBefore(DateUtils.dateOnly(DateTime.now()))
        : local.isBefore(DateTime.now());
    setState(() => _busy = true);
    try {
      final options = await _options(historical);
      if (!mounted) return;
      final selected = await showDialog<List<_PersonOption>>(
        context: context,
        builder: (_) =>
            _PeopleSelectionDialog(options: options, historical: historical),
      );
      if (!mounted || selected == null) return;
      final lesson = await ApiClient.instance.createPilatesLesson(group.id, {
        'lesson_date': _dateString,
        'lesson_time': selectedTime == null
            ? null
            : '${selectedTime.hour.toString().padLeft(2, '0')}:${selectedTime.minute.toString().padLeft(2, '0')}',
        'utc_offset_minutes': local.timeZoneOffset.inMinutes,
        'people': selected.map((person) => person.toJson()).toList(),
        'historical_confirmed': historical,
      });
      if (!mounted) return;
      setState(() {
        _lessons = [lesson, ..._lessons];
        _lesson = lesson;
      });
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addPeople(PilatesLesson lesson) async {
    if (_busy || lesson.archived) return;
    final parts = lesson.date.split('-').map(int.parse).toList();
    final time = lesson.time?.split(':').map(int.parse).toList();
    final nowInZone = DateTime.now().toUtc().add(
      Duration(minutes: lesson.offsetMinutes),
    );
    final occurrence = DateTime.utc(
      parts[0],
      parts[1],
      parts[2],
      time?[0] ?? 0,
      time?[1] ?? 0,
    );
    final historical = time == null
        ? occurrence.isBefore(
            DateTime.utc(nowInZone.year, nowInZone.month, nowInZone.day),
          )
        : occurrence.isBefore(nowInZone);
    setState(() => _busy = true);
    try {
      final existing = lesson.people
          .map((p) => '${p.kind.name}:${p.personId}')
          .toSet();
      final options = (await _options(historical))
          .where((p) => !existing.contains(p.key))
          .toList();
      if (!mounted) return;
      final selected = await showDialog<List<_PersonOption>>(
        context: context,
        builder: (_) =>
            _PeopleSelectionDialog(options: options, historical: historical),
      );
      if (!mounted || selected == null || selected.isEmpty) return;
      final updated = await ApiClient.instance.addPilatesLessonPeople(
        lesson.id,
        {
          'people': selected.map((person) => person.toJson()).toList(),
          'historical_confirmed': historical,
        },
      );
      if (!mounted) return;
      setState(() {
        _lesson = updated;
        _lessons = _lessons
            .map((item) => item.id == updated.id ? updated : item)
            .toList();
      });
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _mark(
    PilatesAttendancePerson person,
    PilatesAttendanceStatus status,
  ) async {
    final lesson = _lesson;
    if (lesson == null || _busy) return;
    setState(() => _busy = true);
    try {
      final updated = await ApiClient.instance.updatePilatesAttendance(
        lesson.id,
        person.id,
        status,
      );
      if (!mounted) return;
      setState(() {
        _lesson = updated;
        _lessons = _lessons
            .map((item) => item.id == updated.id ? updated : item)
            .toList();
      });
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markAllPresent() async {
    final lesson = _lesson;
    if (lesson == null || lesson.archived || _busy) return;
    final changes = lesson.people
        .where((person) => person.status != PilatesAttendanceStatus.present)
        .toList();
    if (changes.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Marcar todos como presentes?'),
        content: Text(
          '${changes.length} marcação(ões) serão alteradas para presente, '
          'inclusive faltas, atrasos e justificativas existentes. '
          'O histórico de alterações será preservado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _busy = true);
    var completed = 0;
    try {
      for (final person in changes) {
        final updated = await ApiClient.instance.updatePilatesAttendance(
          lesson.id,
          person.id,
          PilatesAttendanceStatus.present,
        );
        if (!mounted) return;
        setState(() {
          _lesson = updated;
          _lessons = _lessons
              .map((item) => item.id == updated.id ? updated : item)
              .toList();
        });
        completed++;
      }
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      try {
        final refreshed = await ApiClient.instance.getPilatesLesson(lesson.id);
        if (!mounted) return;
        setState(() {
          _lesson = refreshed;
          _lessons = _lessons
              .map((item) => item.id == refreshed.id ? refreshed : item)
              .toList();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$completed de ${changes.length} marcações confirmadas antes da '
              'falha. Não foi possível concluir: ${error.message}',
            ),
          ),
        );
      } on SessionExpiredException {
        if (mounted) returnToLogin(context);
      } on ApiException catch (refreshError) {
        if (mounted) {
          setState(() {
            _error =
                '$completed de ${changes.length} marcações confirmadas antes '
                'da falha: ${error.message} '
                'Não foi possível atualizar a aula: ${refreshError.message}';
          });
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showHistory() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final options = await _options(true);
      if (!mounted) return;
      final person = await showDialog<_PersonOption>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Histórico por pessoa'),
          children: [
            if (options.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Nenhuma pessoa cadastrada.'),
              ),
            for (final option in options)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, option),
                child: Text(
                  '${option.name} • ${option.kind == PilatesPersonKind.patient ? 'Paciente' : 'Participante'}',
                ),
              ),
          ],
        ),
      );
      if (!mounted || person == null) return;
      final history = await ApiClient.instance.pilatesAttendanceHistory(
        person.kind,
        person.id,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Histórico: ${person.name}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (history.isEmpty)
                    const Text('Nenhuma frequência encontrada.'),
                  for (final entry in history)
                    ListTile(
                      title: Text(entry.className),
                      subtitle: Text(
                        '${entry.date} • ${entry.time ?? 'Sem horário'} • ${entry.person.status?.label ?? 'Pendente'}',
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showChanges(
    PilatesLesson lesson,
    PilatesAttendancePerson person,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final changes = await ApiClient.instance.pilatesAttendanceChanges(
        lesson.id,
        person.id,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Alterações: ${person.name}'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (changes.isEmpty)
                    const Text('Nenhuma marcação registrada.'),
                  for (final change in changes)
                    ListTile(
                      title: Text(change.status.label),
                      subtitle: Text(change.recordedAt.toLocal().toString()),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final group = _group;
    final lesson = _lesson;
    final matching = _lessons
        .where((item) => item.date == _dateString)
        .toList();
    const weekdays = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
    const months = [
      'Jan',
      'Fev',
      'Mar',
      'Abr',
      'Mai',
      'Jun',
      'Jul',
      'Ago',
      'Set',
      'Out',
      'Nov',
      'Dez',
    ];
    final dateLabel =
        '${DateUtils.isSameDay(_date, DateTime.now()) ? 'Hoje • ' : ''}'
        '${weekdays[_date.weekday - 1]}, '
        '${_date.day.toString().padLeft(2, '0')} '
        '${months[_date.month - 1]} ${_date.year}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              'Frequência',
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            OutlinedButton.icon(
              onPressed: _loading || _busy ? null : _showHistory,
              icon: const Icon(Icons.history, size: 18),
              label: const Text('Histórico por pessoa'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null) ...[
          Text(_error!),
          TextButton(
            onPressed: group == null ? _loadClasses : () => _selectGroup(group),
            child: const Text('Tentar novamente'),
          ),
        ] else ...[
          if (_classes.isEmpty)
            const Text('Nenhuma turma cadastrada.')
          else
            DropdownButtonFormField<String>(
              initialValue: group?.id,
              isExpanded: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.fitness_center),
                hintText: 'Selecionar turma',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(),
              ),
              items: _classes
                  .map(
                    (g) => DropdownMenuItem(
                      value: g.id,
                      child: Text(
                        '${g.name} • ${g.schedule}'
                        '${g.archived ? ' • Arquivada' : ''}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _busy
                  ? null
                  : (id) {
                      if (id != null) {
                        _selectGroup(_classes.firstWhere((g) => g.id == id));
                      }
                    },
            ),
          if (group != null) ...[
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: theme.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Dia anterior',
                    onPressed: _busy || !_date.isAfter(DateTime(1900))
                        ? null
                        : () => _setDate(
                            DateTime(_date.year, _date.month, _date.day - 1),
                          ),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: _busy ? null : _pickDate,
                      icon: const Icon(Icons.calendar_today_outlined, size: 18),
                      label: Text(
                        dateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: theme.colorScheme.onSurface,
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Próximo dia',
                    onPressed: _busy || !_date.isBefore(DateTime(2100))
                        ? null
                        : () => _setDate(
                            DateTime(_date.year, _date.month, _date.day + 1),
                          ),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            if (group.archived)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Turma arquivada: novos registros estão bloqueados.',
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: matching.length > 1
                      ? DropdownButtonFormField<String>(
                          key: ValueKey(
                            'attendance-lessons-${group.id}-$_dateString-${lesson?.id ?? ''}',
                          ),
                          initialValue: lesson?.id,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Aula nesta data',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(),
                          ),
                          items: matching
                              .map(
                                (item) => DropdownMenuItem(
                                  value: item.id,
                                  child: Text(
                                    'Aula ${item.time ?? 'sem horário'} • ${item.id}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _busy
                              ? null
                              : (id) {
                                  if (id == null) return;
                                  setState(() {
                                    _lesson = matching.firstWhere(
                                      (item) => item.id == id,
                                    );
                                  });
                                },
                        )
                      : Text(
                          matching.isEmpty
                              ? 'Nenhuma aula nesta data.'
                              : 'Aula ${matching.single.time ?? 'sem horário'}',
                        ),
                ),
                if (!group.archived) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _createLesson,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Nova aula'),
                  ),
                ],
              ],
            ),
            if (lesson != null) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  _AttendanceStat(
                    key: const ValueKey('attendance-total'),
                    label: 'Total',
                    value: lesson.people.length,
                    color: Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  _AttendanceStat(
                    key: const ValueKey('attendance-present'),
                    label: 'Presentes',
                    value: lesson.present,
                    color: Colors.green,
                  ),
                  const SizedBox(width: 8),
                  _AttendanceStat(
                    key: const ValueKey('attendance-absent'),
                    label: 'Ausentes',
                    value: lesson.absent,
                    color: Colors.red,
                  ),
                  const SizedBox(width: 8),
                  _AttendanceStat(
                    key: const ValueKey('attendance-justified'),
                    label: 'Justif.',
                    value: lesson.justified,
                    color: Colors.orange,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Presentes incluem atrasos (${lesson.late}) • '
                'Ausentes incluem justificadas • Pendentes: ${lesson.pending}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text(
                    'Alunos (${lesson.people.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextButton(
                    onPressed:
                        _busy ||
                            lesson.archived ||
                            !lesson.people.any(
                              (p) =>
                                  p.status != PilatesAttendanceStatus.present,
                            )
                        ? null
                        : _markAllPresent,
                    child: const Text('Marcar todos como presentes'),
                  ),
                ],
              ),
              if (!lesson.archived)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _busy ? null : () => _addPeople(lesson),
                    icon: const Icon(Icons.person_add_outlined, size: 18),
                    label: const Text('Adicionar pessoas à aula'),
                  ),
                ),
              if (lesson.people.isEmpty)
                const Text('Nenhuma pessoa na lista desta aula.')
              else
                for (final person in lesson.people)
                  _AttendancePersonCard(
                    key: ValueKey('attendance-${person.id}'),
                    person: person,
                    lesson: lesson,
                    enabled:
                        !_busy && (!lesson.archived || person.status != null),
                    historyEnabled: !_busy,
                    onMark: (status) => _mark(person, status),
                    onHistory: () => _showChanges(lesson, person),
                  ),
            ] else if (matching.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Selecione uma aula para ver a frequência.'),
            ],
          ],
        ],
      ],
    );
  }
}

class _AttendanceStat extends StatelessWidget {
  const _AttendanceStat({
    super.key,
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final MaterialColor color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color == Colors.grey
              ? Colors.white
              : color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: color == Colors.grey ? Colors.black54 : color.shade700,
              ),
            ),
            Text(
              '$value',
              style: theme.textTheme.titleLarge?.copyWith(
                color: color == Colors.grey ? Colors.black87 : color.shade700,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttendancePersonCard extends StatelessWidget {
  const _AttendancePersonCard({
    super.key,
    required this.person,
    required this.lesson,
    required this.enabled,
    required this.historyEnabled,
    required this.onMark,
    required this.onHistory,
  });

  final PilatesAttendancePerson person;
  final PilatesLesson lesson;
  final bool enabled;
  final bool historyEnabled;
  final ValueChanged<PilatesAttendanceStatus> onMark;
  final VoidCallback onHistory;

  static Color _statusColor(PilatesAttendanceStatus? status) =>
      switch (status) {
        PilatesAttendanceStatus.present => Colors.green.shade700,
        PilatesAttendanceStatus.absent => Colors.red.shade700,
        PilatesAttendanceStatus.late => Colors.blue.shade700,
        PilatesAttendanceStatus.justified => Colors.orange.shade800,
        null => Colors.grey.shade700,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = _statusColor(person.status);
    final info = Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.3),
          foregroundColor: theme.colorScheme.primary,
          child: Text(person.name.isEmpty ? '?' : person.name[0].toUpperCase()),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                person.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${person.status?.label ?? 'Pendente'} • '
                '${person.kind == PilatesPersonKind.patient ? 'Paciente' : 'Participante'}',
                style: theme.textTheme.bodySmall?.copyWith(color: statusColor),
              ),
              Text(
                '${lesson.className} • ${lesson.time ?? 'Sem horário'}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (status, letter) in [
          (PilatesAttendanceStatus.present, 'P'),
          (PilatesAttendanceStatus.absent, 'F'),
          (PilatesAttendanceStatus.late, 'A'),
          (PilatesAttendanceStatus.justified, 'J'),
        ]) ...[
          Tooltip(
            message: status.label,
            child: OutlinedButton(
              onPressed: enabled ? () => onMark(status) : null,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(32, 36),
                fixedSize: const Size(32, 36),
                padding: EdgeInsets.zero,
                backgroundColor: person.status == status
                    ? _statusColor(status)
                    : Colors.white,
                foregroundColor: person.status == status
                    ? Colors.white
                    : theme.colorScheme.onSurface,
                side: BorderSide(color: theme.colorScheme.outlineVariant),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(letter),
            ),
          ),
          const SizedBox(width: 4),
        ],
        IconButton(
          tooltip: 'Histórico de alterações',
          onPressed: historyEnabled ? onHistory : null,
          icon: const Icon(Icons.history, size: 18),
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 40),
          padding: EdgeInsets.zero,
        ),
      ],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 310) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                info,
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: info),
              const SizedBox(width: 8),
              actions,
            ],
          );
        },
      ),
    );
  }
}

class _PeopleSelectionDialog extends StatefulWidget {
  const _PeopleSelectionDialog({
    required this.options,
    required this.historical,
  });
  final List<_PersonOption> options;
  final bool historical;

  @override
  State<_PeopleSelectionDialog> createState() => _PeopleSelectionDialogState();
}

class _PeopleSelectionDialogState extends State<_PeopleSelectionDialog> {
  final Set<String> _selected = {};
  bool _confirmed = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Selecionar pessoas da aula'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.historical
                  ? 'Aula retroativa: selecione manualmente quem participou. As inscrições atuais não comprovam a lista histórica.'
                  : 'Selecione pessoas com inscrição confirmada. A lista de espera não é incluída.',
            ),
            if (widget.options.isEmpty)
              const Text('Nenhuma pessoa disponível.'),
            for (final option in widget.options)
              CheckboxListTile(
                title: Text(option.name),
                subtitle: Text(
                  option.kind == PilatesPersonKind.patient
                      ? 'Paciente'
                      : 'Participante',
                ),
                value: _selected.contains(option.key),
                onChanged: (value) => setState(() {
                  if (value == true) {
                    _selected.add(option.key);
                  } else {
                    _selected.remove(option.key);
                  }
                }),
              ),
            if (widget.historical)
              CheckboxListTile(
                title: const Text(
                  'Confirmo manualmente a lista histórica selecionada',
                ),
                value: _confirmed,
                onChanged: (value) =>
                    setState(() => _confirmed = value == true),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: widget.historical && !_confirmed
            ? null
            : () => Navigator.pop(
                context,
                widget.options
                    .where((option) => _selected.contains(option.key))
                    .toList(),
              ),
        child: const Text('Confirmar lista'),
      ),
    ],
  );
}
