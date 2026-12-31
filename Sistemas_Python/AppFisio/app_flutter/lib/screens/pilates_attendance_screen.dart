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
    if (result != null && mounted) {
      setState(() {
        _date = result;
        _lesson = null;
      });
    }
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
    final group = _group;
    final lesson = _lesson;
    final matching = _lessons
        .where((item) => item.date == _dateString)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null) ...[
          Text(_error!),
          TextButton(
            onPressed: group == null ? _loadClasses : () => _selectGroup(group),
            child: const Text('Tentar novamente'),
          ),
        ] else ...[
          OutlinedButton.icon(
            onPressed: _busy ? null : _showHistory,
            icon: const Icon(Icons.history),
            label: const Text('Histórico por pessoa'),
          ),
          if (_classes.isEmpty)
            const Text('Nenhuma turma cadastrada.')
          else
            DropdownButtonFormField<String>(
              initialValue: group?.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Turma'),
              items: _classes
                  .map(
                    (g) => DropdownMenuItem(
                      value: g.id,
                      child: Text(
                        '${g.name}${g.archived ? ' • Arquivada' : ''}',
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
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickDate,
              icon: const Icon(Icons.calendar_today),
              label: Text(
                'Data: ${_date.day.toString().padLeft(2, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.year}',
              ),
            ),
            if (group.archived)
              const Text('Turma arquivada: novos registros estão bloqueados.'),
            if (!group.archived)
              ElevatedButton.icon(
                onPressed: _busy ? null : _createLesson,
                icon: const Icon(Icons.add),
                label: const Text('Nova aula'),
              ),
            const SizedBox(height: 12),
            if (matching.isEmpty)
              const Text('Nenhuma aula nesta data.')
            else ...[
              const Text('Aulas nesta data'),
              for (final item in matching)
                ListTile(
                  title: Text('Aula ${item.time ?? 'sem horário'}'),
                  subtitle: Text('Identificador: ${item.id}'),
                  selected: lesson?.id == item.id,
                  leading: Icon(
                    lesson?.id == item.id
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                  ),
                  onTap: _busy ? null : () => setState(() => _lesson = item),
                ),
            ],
            if (lesson != null) ...[
              const SizedBox(height: 12),
              if (!lesson.archived)
                TextButton.icon(
                  onPressed: _busy ? null : () => _addPeople(lesson),
                  icon: const Icon(Icons.person_add_outlined),
                  label: const Text('Adicionar pessoas à aula'),
                ),
              if (lesson.people.isEmpty)
                const Text('Nenhuma pessoa na lista desta aula.')
              else ...[
                Text('Presentes: ${lesson.present} (atrasos: ${lesson.late})'),
                Text(
                  'Ausentes: ${lesson.absent} (justificadas: ${lesson.justified})',
                ),
                Text(
                  'Total: ${lesson.people.length} • Pendentes: ${lesson.pending}',
                ),
                for (final person in lesson.people)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(person.name),
                    subtitle: Text(
                      '${person.kind == PilatesPersonKind.patient ? 'Paciente' : 'Participante'} • ${person.status?.label ?? 'Pendente'}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Histórico de alterações',
                          onPressed: _busy
                              ? null
                              : () => _showChanges(lesson, person),
                          icon: const Icon(Icons.history),
                        ),
                        PopupMenuButton<PilatesAttendanceStatus>(
                          tooltip: 'Marcar frequência',
                          enabled:
                              !_busy &&
                              (!lesson.archived || person.status != null),
                          onSelected: (status) => _mark(person, status),
                          itemBuilder: (_) => PilatesAttendanceStatus.values
                              .map(
                                (status) => PopupMenuItem(
                                  value: status,
                                  child: Text(status.label),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ],
        ],
      ],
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
