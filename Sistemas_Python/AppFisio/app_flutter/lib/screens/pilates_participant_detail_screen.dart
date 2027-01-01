import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/widgets/custom_text_field.dart';
import 'package:app_flutter/models/pilates_participant.dart';
import 'package:app_flutter/models/pilates_class.dart';
import 'package:app_flutter/models/pilates_enrollment.dart';
import 'package:app_flutter/models/pilates_attendance.dart';
import 'package:app_flutter/utils/validators.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/widgets/form_submission.dart';

class PilatesParticipantDetailScreen extends StatefulWidget {
  final PilatesParticipant participant;

  const PilatesParticipantDetailScreen({super.key, required this.participant});

  @override
  State<PilatesParticipantDetailScreen> createState() =>
      PilatesParticipantDetailScreenState();
}

class PilatesParticipantDetailScreenState
    extends State<PilatesParticipantDetailScreen> {
  bool _isEditing = false;
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  late TextEditingController _phoneController;
  late TextEditingController _classController;
  late PilatesParticipant _participant;
  bool _isSaving = false;
  bool _loadingLinks = true;
  bool _linking = false;
  String? _linksError;
  List<PilatesClass> _linkedClasses = [];
  List<PilatesClass> _availableClasses = [];
  List<PilatesAttendanceHistory> _attendanceHistory = [];
  bool _loadingAttendance = true;
  String? _attendanceError;
  late String _selectedPlan;
  late ParticipantStatus _selectedStatus;
  late Color _avatarColor;

  final List<String> _plans = [
    'Avulso',
    'Mensal 2x/semana',
    'Mensal 3x/semana',
    'Trimestral',
  ];

  final List<Color> _avatarColors = [
    const Color(0xFF6A4A9C),
    const Color(0xFF4A9C6A),
    const Color(0xFF9C6A4A),
    const Color(0xFF4A6A9C),
    const Color(0xFF9C4A8A),
    const Color(0xFF6A9C4A),
    const Color(0xFF9C4A6A),
    const Color(0xFF4A8A9C),
    const Color(0xFF8A4A9C),
    const Color(0xFF9C8A4A),
  ];

  @override
  void initState() {
    super.initState();
    _participant = widget.participant;
    _nameController = TextEditingController(text: widget.participant.name);
    _emailController = TextEditingController(text: widget.participant.email);
    _phoneController = TextEditingController(text: widget.participant.phone);
    _classController = TextEditingController(
      text: widget.participant.className,
    );
    _selectedPlan = widget.participant.plan;
    _selectedStatus = widget.participant.status;
    _avatarColor = widget.participant.avatarColor;
    _loadClassLinks();
    _loadAttendance();
  }

  Future<void> _loadAttendance() async {
    setState(() {
      _loadingAttendance = true;
      _attendanceError = null;
    });
    try {
      final history = await ApiClient.instance.pilatesAttendanceHistory(
        PilatesPersonKind.participant,
        _participant.id,
      );
      if (!mounted) return;
      setState(() {
        _attendanceHistory = history;
        _loadingAttendance = false;
      });
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _attendanceError = error.message;
        _loadingAttendance = false;
      });
    }
  }

  Future<void> _loadClassLinks() async {
    setState(() {
      _loadingLinks = true;
      _linksError = null;
    });
    try {
      final result = await Future.wait([
        ApiClient.instance.participantPilatesClasses(_participant.id),
        ApiClient.instance.listPilatesClasses(),
      ]);
      if (!mounted) return;
      setState(() {
        _linkedClasses = result[0];
        _availableClasses = result[1];
        _loadingLinks = false;
      });
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _linksError = error.message;
        _loadingLinks = false;
      });
    }
  }

  Future<void> _linkClass() async {
    final linkedIds = _linkedClasses.map((group) => group.id).toSet();
    final options = _availableClasses
        .where((group) => !linkedIds.contains(group.id))
        .toList();
    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nenhuma turma ativa disponível para vincular.'),
        ),
      );
      return;
    }
    final selected = await showDialog<PilatesClass>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Vincular turma'),
        children: options
            .map(
              (group) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, group),
                child: Text('${group.name} • ${group.schedule}'),
              ),
            )
            .toList(),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() => _linking = true);
    try {
      final status = await ApiClient.instance.enrollPilatesPerson(
        selected.id,
        PilatesPersonKind.participant,
        _participant.id,
      );
      if (mounted) {
        await _loadClassLinks();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                status == PilatesEnrollmentStatus.waiting
                    ? 'Participante incluído na lista de espera.'
                    : 'Participante inscrito na turma.',
              ),
            ),
          );
        }
      }
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
        await _loadClassLinks();
      }
    } finally {
      if (mounted) setState(() => _linking = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _classController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    final participant = _participant;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      body: CustomScrollView(
        slivers: [
          // App Bar with participant header
          SliverAppBar(
            expandedHeight: 280,
            pinned: true,
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            elevation: 0,
            leading: IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(Icons.arrow_back, color: primaryColor),
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
            actions: [
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    _isEditing ? Icons.check : Icons.edit,
                    color: primaryColor,
                  ),
                ),
                onPressed: _isSaving
                    ? null
                    : () {
                        if (_isEditing) {
                          _saveChanges();
                        } else {
                          setState(() => _isEditing = true);
                        }
                      },
              ),
              const SizedBox(width: 12),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      participant.avatarColor.withValues(alpha: 0.15),
                      participant.avatarColor.withValues(alpha: 0.05),
                    ],
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    CircleAvatar(
                      radius: 50,
                      backgroundColor: participant.avatarColor.withValues(
                        alpha: 0.15,
                      ),
                      child: Text(
                        participant.name.isNotEmpty
                            ? participant.name[0].toUpperCase()
                            : '?',
                        style: TextStyle(
                          color: participant.avatarColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 36,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      participant.name,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: participant.statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        participant.statusLabel,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: participant.statusColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),

          // Content
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Info Cards
                  _buildInfoSection(theme, participant),
                  const SizedBox(height: 24),

                  // Class & Plan Section
                  _buildClassPlanSection(theme),
                  const SizedBox(height: 24),

                  _buildLinkedClasses(theme),
                  const SizedBox(height: 24),

                  // Attendance Section
                  _buildAttendanceSection(theme, participant),
                  const SizedBox(height: 24),

                  // Notes Section
                  if (participant.notes != null &&
                      participant.notes!.isNotEmpty)
                    _buildNotesSection(theme, participant),
                  const SizedBox(height: 100), // Space for FAB if editing
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: _isEditing
          ? FloatingActionButton.extended(
              heroTag: null,
              onPressed: _isSaving ? null : _saveChanges,
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.save),
              label: const Text('Salvar Alterações'),
            )
          : null,
    );
  }

  Widget _buildLinkedClasses(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Turmas vinculadas', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (_loadingLinks)
              const CircularProgressIndicator()
            else if (_linksError != null) ...[
              Text(_linksError!),
              TextButton(
                onPressed: _loadClassLinks,
                child: const Text('Tentar novamente'),
              ),
            ] else ...[
              if (_linkedClasses.isEmpty)
                const Text('Nenhuma turma vinculada.')
              else
                ..._linkedClasses.map(
                  (group) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(group.name),
                    subtitle: Text(
                      '${group.schedule}${group.enrollmentStatus == PilatesEnrollmentStatus.waiting ? ' • Lista de espera' : ''}${group.archived ? ' • Arquivada' : ''}',
                    ),
                  ),
                ),
              TextButton.icon(
                onPressed: _linking ? null : _linkClass,
                icon: const Icon(Icons.link),
                label: const Text('Vincular turma'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoSection(ThemeData theme, PilatesParticipant participant) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Informações de Contato',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            _isEditing
                ? _buildEditableInfo(theme)
                : _buildViewInfo(theme, participant),
          ],
        ),
      ),
    );
  }

  Widget _buildViewInfo(ThemeData theme, PilatesParticipant participant) {
    final infoItems = [
      {
        'icon': Icons.email_outlined,
        'label': 'E-mail',
        'value': participant.email,
      },
      {
        'icon': Icons.phone_outlined,
        'label': 'Telefone',
        'value': participant.phone,
      },
      if (participant.birthDate != null)
        {
          'icon': Icons.cake_outlined,
          'label': 'Data de Nascimento',
          'value': _formatDate(participant.birthDate!),
        },
      if (participant.address != null && participant.address!.isNotEmpty)
        {
          'icon': Icons.location_on_outlined,
          'label': 'Endereço',
          'value': participant.address!,
        },
      {
        'icon': Icons.calendar_today_outlined,
        'label': 'Início no Pilates',
        'value': participant.formattedJoinDate,
      },
    ];

    return Column(
      children: infoItems.map((item) {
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
                child: Icon(
                  item['icon'] as IconData,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['label'] as String,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item['value'] as String,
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
      }).toList(),
    );
  }

  Widget _buildEditableInfo(ThemeData theme) {
    return Column(
      children: [
        CustomTextField(
          controller: _nameController,
          label: 'Nome Completo',
          hintText: 'Ex: Ana Paula Ferreira',
          prefixIcon: const Icon(Icons.person_outline),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Informe o nome';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        CustomTextField(
          controller: _emailController,
          label: 'E-mail',
          hintText: 'Ex: ana@email.com',
          keyboardType: TextInputType.emailAddress,
          prefixIcon: const Icon(Icons.email_outlined),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Informe o e-mail';
            }
            if (!isValidEmail(value)) {
              return 'E-mail inválido';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        CustomTextField(
          controller: _phoneController,
          label: 'Telefone',
          hintText: '(11) 98888-1111',
          keyboardType: TextInputType.phone,
          prefixIcon: const Icon(Icons.phone_outlined),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Informe o telefone';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildClassPlanSection(ThemeData theme) {
    final participant = _participant;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Turma e Plano',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            if (!_isEditing) ...[
              _buildInfoRow(
                theme,
                icon: Icons.fitness_center,
                label: 'Turma informativa',
                value: participant.className.isEmpty
                    ? 'Não informada'
                    : participant.className,
              ),
              const SizedBox(height: 12),
              _buildInfoRow(
                theme,
                icon: Icons.card_membership,
                label: 'Plano',
                value: participant.plan,
              ),
              const SizedBox(height: 12),
              _buildInfoRow(
                theme,
                icon: Icons.flag,
                label: 'Situação',
                value: participant.statusLabel,
                valueColor: participant.statusColor,
              ),
            ] else ...[
              CustomTextField(
                controller: _classController,
                label: 'Turma (opcional, informativo)',
                hintText: 'Nome da turma',
              ),
              const SizedBox(height: 16),
              // Plano dropdown
              Text(
                'Plano',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.dividerColor),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedPlan,
                    isExpanded: true,
                    icon: Icon(
                      Icons.keyboard_arrow_down,
                      color: theme.colorScheme.primary,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                    items: {..._plans, _selectedPlan}.map((plan) {
                      return DropdownMenuItem(value: plan, child: Text(plan));
                    }).toList(),
                    onChanged: (value) =>
                        setState(() => _selectedPlan = value!),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Status chips
              Text(
                'Situação',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ParticipantStatus.values.map((status) {
                  final isSelected = _selectedStatus == status;
                  return ChoiceChip(
                    label: Text(_getStatusLabel(status)),
                    selected: isSelected,
                    selectedColor: _getStatusColor(status)
                        .withValues(alpha: 0.2),
                    labelStyle: TextStyle(
                      color: isSelected
                          ? _getStatusColor(status)
                          : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                    onSelected: (_) => setState(() => _selectedStatus = status),
                    side: BorderSide(
                      color: isSelected
                          ? _getStatusColor(status)
                          : theme.dividerColor,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              // Avatar color
              Text(
                'Cor do Avatar',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _avatarColors.map((color) {
                  final isSelected = _avatarColor == color;
                  return GestureDetector(
                    onTap: () => setState(() => _avatarColor = color),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: isSelected
                            ? Border.all(
                                color: theme.colorScheme.onSurface,
                                width: 3,
                              )
                            : null,
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: color.withValues(alpha: 0.4),
                                  blurRadius: 8,
                                  spreadRadius: 2,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAttendanceSection(
    ThemeData theme,
    PilatesParticipant participant,
  ) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Frequência Recente',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            if (_loadingAttendance)
              const CircularProgressIndicator()
            else if (_attendanceError != null) ...[
              Text(_attendanceError!),
              TextButton(
                onPressed: _loadAttendance,
                child: const Text('Tentar novamente'),
              ),
            ] else if (_attendanceHistory.isEmpty)
              const Text('Nenhuma frequência encontrada.')
            else
              for (final entry in _attendanceHistory)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.className),
                  subtitle: Text(
                    '${entry.date} • ${entry.time ?? 'Sem horário'} • ${entry.person.status?.label ?? 'Pendente'}',
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotesSection(ThemeData theme, PilatesParticipant participant) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Observações',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                participant.notes!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(
    ThemeData theme, {
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Row(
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
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: valueColor ?? theme.colorScheme.onSurface,
                  fontWeight: valueColor != null
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _getStatusLabel(ParticipantStatus status) {
    switch (status) {
      case ParticipantStatus.active:
        return 'Ativo';
      case ParticipantStatus.inactive:
        return 'Inativo';
      case ParticipantStatus.pending:
        return 'Pendente';
    }
  }

  Color _getStatusColor(ParticipantStatus status) {
    switch (status) {
      case ParticipantStatus.active:
        return const Color(0xFF4A9C6A);
      case ParticipantStatus.inactive:
        return Colors.grey;
      case ParticipantStatus.pending:
        return const Color(0xFF9C6A4A);
    }
  }

  String _formatDate(DateTime date) {
    const months = [
      'jan',
      'fev',
      'mar',
      'abr',
      'mai',
      'jun',
      'jul',
      'ago',
      'set',
      'out',
      'nov',
      'dez',
    ];
    return '${date.day} de ${months[date.month - 1]} de ${date.year}';
  }

  Future<void> _saveChanges() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();
    if (name.isEmpty || phone.isEmpty || !isValidEmail(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Informe nome, telefone e e-mail válido.'),
        ),
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      final saved = await ApiClient.instance.updatePilatesParticipant(
        PilatesParticipant(
          id: _participant.id,
          name: name,
          email: email,
          phone: phone,
          className: _classController.text.trim(),
          plan: _selectedPlan,
          status: _selectedStatus,
          avatarColor: _avatarColor,
          joinDate: _participant.joinDate,
        ),
      );
      if (!mounted) return;
      setState(() {
        _participant = saved;
        _isEditing = false;
        _isSaving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alterações salvas com sucesso!')),
      );
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}
