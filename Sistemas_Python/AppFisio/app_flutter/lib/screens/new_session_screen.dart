import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/models/patient.dart';
import 'package:app_flutter/models/session.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/widgets/form_submission.dart';

class NewSessionScreen extends StatefulWidget {
  final Patient? preSelectedPatient;
  final bool startImmediately;
  final Session? sessionToEdit;
  final Session? sessionTemplate;

  const NewSessionScreen({
    super.key,
    this.preSelectedPatient,
    this.startImmediately = false,
    this.sessionToEdit,
    this.sessionTemplate,
  });

  @override
  State<NewSessionScreen> createState() => _NewSessionScreenState();
}

class _NewSessionScreenState extends State<NewSessionScreen>
    with FormSubmission {
  final _formKey = GlobalKey<FormState>();
  final _requestId = newRequestId();
  final _notesController = TextEditingController();
  final _roomController = TextEditingController();

  Patient? _selectedPatient;
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = const TimeOfDay(hour: 9, minute: 0);
  SessionType _sessionType = SessionType.evaluation;
  SessionStatus _sessionStatus = SessionStatus.scheduled;

  List<Patient> _patients = [];
  bool _loadingPatients = true;
  String? _patientLoadError;

  @override
  void initState() {
    super.initState();
    final sessionToEdit = widget.sessionToEdit;
    final sessionTemplate = widget.sessionTemplate;
    _selectedPatient =
        sessionToEdit?.patient ??
        sessionTemplate?.patient ??
        widget.preSelectedPatient;
    _roomController.text =
        sessionToEdit?.room ?? sessionTemplate?.room ?? 'Sala 1';
    if (sessionToEdit != null) {
      _selectedDate = sessionToEdit.startTime;
      _selectedTime = TimeOfDay.fromDateTime(sessionToEdit.startTime);
      _sessionType = sessionToEdit.type;
      _sessionStatus = sessionToEdit.status;
      _notesController.text = sessionToEdit.notes ?? '';
    } else if (sessionTemplate != null) {
      _selectedDate = sessionTemplate.startTime;
      _selectedTime = TimeOfDay.fromDateTime(sessionTemplate.startTime);
      _sessionType = sessionTemplate.type;
      _sessionStatus = SessionStatus.scheduled;
      _notesController.text = sessionTemplate.notes ?? '';
    } else if (widget.startImmediately) {
      final now = DateTime.now();
      _selectedTime = TimeOfDay.fromDateTime(now);
      _sessionStatus = SessionStatus.inProgress;
    }
    _loadPatients();
  }

  Future<void> _loadPatients() async {
    setState(() {
      _loadingPatients = true;
      _patientLoadError = null;
    });
    try {
      final patients = await ApiClient.instance.listPatients();
      if (!mounted) return;
      setState(() {
        _patients = patients;
        _loadingPatients = false;
      });
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingPatients = false;
        _patientLoadError = error.message;
      });
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    _roomController.dispose();
    super.dispose();
  }

  DateTime get _sessionDateTime {
    return DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );
  }

  Future<void> _selectDate(BuildContext context) async {
    // Sessões salvas podem estar fora do intervalo padrão do calendário.
    final first = DateTime.now().subtract(const Duration(days: 365));
    final last = DateTime.now().add(const Duration(days: 365));
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: _selectedDate.isBefore(first) ? _selectedDate : first,
      lastDate: _selectedDate.isAfter(last) ? _selectedDate : last,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme
                .copyWith(primary: Theme.of(context).colorScheme.primary),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _selectTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme
                .copyWith(primary: Theme.of(context).colorScheme.primary),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedTime) {
      setState(() => _selectedTime = picked);
    }
  }

  void _handleSave() {
    if (!_formKey.currentState!.validate()) return;

    final sessionToEdit = widget.sessionToEdit;
    final session = Session(
      id: sessionToEdit?.id ?? '',
      patient: _selectedPatient!,
      startTime: _sessionDateTime,
      endTime: _sessionDateTime.add(
        sessionToEdit?.duration ??
            widget.sessionTemplate?.duration ??
            const Duration(minutes: 50),
      ),
      type: _sessionType,
      status: _sessionStatus,
      room: _roomController.text,
      notes: _notesController.text.isEmpty ? null : _notesController.text,
    );

    submit(
      () => sessionToEdit == null
          ? ApiClient.instance.createSession(session, requestId: _requestId)
          : ApiClient.instance.updateSession(session),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          widget.sessionToEdit != null
              ? 'Editar Sessão'
              : widget.startImmediately
              ? 'Iniciar Sessão'
              : 'Nova Sessão',
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Seleção de paciente
              Text(
                'Paciente',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),
              if (_loadingPatients) const LinearProgressIndicator(),
              if (_patientLoadError != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_patientLoadError!),
                    TextButton(
                      onPressed: _loadPatients,
                      child: const Text('Tentar novamente'),
                    ),
                  ],
                ),
              InkWell(
                onTap:
                    widget.sessionToEdit == null &&
                        !_loadingPatients &&
                        _patientLoadError == null
                    ? () => _showPatientSelector(context)
                    : null,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: theme.colorScheme.outline.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor:
                            (_selectedPatient?.avatarColor ??
                                    const Color(0xFF6A4A9C))
                                .withValues(alpha: 0.1),
                        child: Text(
                          _selectedPatient?.name.isNotEmpty == true
                              ? _selectedPatient!.name[0].toUpperCase()
                              : '?',
                          style: TextStyle(
                            color:
                                _selectedPatient?.avatarColor ??
                                const Color(0xFF6A4A9C),
                            fontWeight: FontWeight.w600,
                            fontSize: 18,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedPatient?.name ?? 'Selecionar paciente',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: _selectedPatient == null
                                    ? theme.colorScheme.onSurface.withValues(
                                        alpha: 0.5,
                                      )
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              _selectedPatient?.specialty ??
                                  'Toque para escolher um paciente',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.sessionToEdit == null)
                        Icon(
                          Icons.chevron_right,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.4,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Tipo de sessão
              Text(
                'Tipo de sessão',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: SessionType.values.map((type) {
                  final isSelected = _sessionType == type;
                  return ChoiceChip(
                    label: Text(type.label),
                    selected: isSelected,
                    onSelected: (_) => setState(() => _sessionType = type),
                    selectedColor: type.color.withValues(alpha: 0.15),
                    checkmarkColor: type.color,
                    labelStyle: TextStyle(
                      color: isSelected
                          ? type.color
                          : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                    side: BorderSide(
                      color: isSelected
                          ? type.color
                          : theme.colorScheme.outline.withValues(alpha: 0.3),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),

              // Data
              Text(
                'Data',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: widget.startImmediately
                    ? null
                    : () => _selectDate(context),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: theme.colorScheme.outline.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today, size: 20),
                      const SizedBox(width: 12),
                      Text(
                        '${_selectedDate.day.toString().padLeft(2, '0')}/${_selectedDate.month.toString().padLeft(2, '0')}/${_selectedDate.year}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.chevron_right,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Horário
              Text(
                'Horário',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: widget.startImmediately
                    ? null
                    : () => _selectTime(context),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: theme.colorScheme.outline.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.access_time, size: 20),
                      const SizedBox(width: 12),
                      Text(
                        '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.chevron_right,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Sala
              Text(
                'Sala',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _roomController,
                decoration: InputDecoration(
                  hintText: 'Ex: Sala 1',
                  prefixIcon: const Icon(Icons.meeting_room),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Informe a sala';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),

              if (!widget.startImmediately) ...[
                Text(
                  'Status',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<SessionStatus>(
                  initialValue: _sessionStatus,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(borderSide: BorderSide.none),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  items: SessionStatus.values.map((status) {
                    return DropdownMenuItem(
                      value: status,
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: status.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(status.label),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (value) => setState(() => _sessionStatus = value!),
                ),
                const SizedBox(height: 24),
              ],

              // Observações
              Text(
                'Observações (opcional)',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _notesController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText:
                      'Anote observações importantes sobre esta sessão...',
                  prefixIcon: const Icon(Icons.note),
                ),
              ),
              buildSaveError(context),
              const SizedBox(height: 32),

              // Botão salvar
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _selectedPatient == null || isSaving
                      ? null
                      : _handleSave,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    elevation: 0,
                    disabledBackgroundColor: primaryColor.withValues(
                      alpha: 0.4,
                    ),
                  ),
                  child: isSaving
                      ? savingIndicator
                      : Text(
                          widget.sessionToEdit != null
                              ? 'Salvar Alterações'
                              : widget.startImmediately
                              ? 'Iniciar Sessão'
                              : 'Salvar Sessão',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPatientSelector(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.4,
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
                      'Selecionar Paciente',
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
              Expanded(
                child: _patients.isEmpty
                    ? const Center(child: Text('Nenhum paciente cadastrado'))
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: _patients.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final patient = _patients[index];
                          final isSelected = _selectedPatient?.id == patient.id;
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                setState(() => _selectedPatient = patient);
                                Navigator.pop(context);
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? primaryColor.withValues(alpha: 0.1)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  border: isSelected
                                      ? Border.all(
                                          color: primaryColor,
                                          width: 1.5,
                                        )
                                      : null,
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 24,
                                      backgroundColor: patient.avatarColor
                                          .withValues(alpha: 0.1),
                                      child: Text(
                                        patient.name[0].toUpperCase(),
                                        style: TextStyle(
                                          color: patient.avatarColor,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 18,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            patient.name,
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  color: theme
                                                      .colorScheme
                                                      .onSurface,
                                                ),
                                          ),
                                          Text(
                                            patient.specialty,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurface
                                                      .withValues(alpha: 0.6),
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isSelected)
                                      Icon(
                                        Icons.check_circle,
                                        color: primaryColor,
                                        size: 20,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
