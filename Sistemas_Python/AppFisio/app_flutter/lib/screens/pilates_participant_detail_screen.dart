import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/widgets/custom_text_field.dart';
import 'package:app_flutter/models/pilates_participant.dart';
import 'package:app_flutter/utils/validators.dart';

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
  late String _selectedClass;
  late String _selectedPlan;
  late ParticipantStatus _selectedStatus;
  late Color _avatarColor;

  final List<String> _classes = [
    'Pilates Solo Iniciante',
    'Pilates Aparelhos Intermediário',
    'Pilates Gestante',
    'Pilates Reabilitação Lombar',
    'Pilates Avançado',
  ];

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
    _nameController = TextEditingController(text: widget.participant.name);
    _emailController = TextEditingController(text: widget.participant.email);
    _phoneController = TextEditingController(text: widget.participant.phone);
    _selectedClass = widget.participant.className;
    _selectedPlan = widget.participant.plan;
    _selectedStatus = widget.participant.status;
    _avatarColor = widget.participant.avatarColor;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    final participant = widget.participant;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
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
                onPressed: () {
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
              onPressed: _saveChanges,
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.save),
              label: const Text('Salvar Alterações'),
            )
          : null,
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
      {
        'icon': Icons.fitness_center_outlined,
        'label': 'Última Frequência',
        'value': participant.formattedLastAttendance,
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
    final participant = widget.participant;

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
                label: 'Turma',
                value: participant.className,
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
              // Turma dropdown
              Text(
                'Turma',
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
                    value: _selectedClass,
                    isExpanded: true,
                    icon: Icon(
                      Icons.keyboard_arrow_down,
                      color: theme.colorScheme.primary,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                    items: _classes.map((cls) {
                      return DropdownMenuItem(value: cls, child: Text(cls));
                    }).toList(),
                    onChanged: (value) =>
                        setState(() => _selectedClass = value!),
                  ),
                ),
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
                    items: _plans.map((plan) {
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
            // Mock attendance data
            _buildAttendanceItem(
              theme,
              'Segunda-feira, 02/12',
              'Presente',
              const Color(0xFF4A9C6A),
              Icons.check_circle,
            ),
            _buildAttendanceItem(
              theme,
              'Quarta-feira, 04/12',
              'Presente',
              const Color(0xFF4A9C6A),
              Icons.check_circle,
            ),
            _buildAttendanceItem(
              theme,
              'Sexta-feira, 06/12',
              'Falta',
              Colors.grey,
              Icons.cancel,
            ),
            _buildAttendanceItem(
              theme,
              'Segunda-feira, 09/12',
              'Presente',
              const Color(0xFF4A9C6A),
              Icons.check_circle,
            ),
            _buildAttendanceItem(
              theme,
              'Quarta-feira, 11/12',
              'Presente',
              const Color(0xFF4A9C6A),
              Icons.check_circle,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttendanceItem(
    ThemeData theme,
    String date,
    String status,
    Color statusColor,
    IconData icon,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: statusColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  date,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  status,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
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

  void _saveChanges() {
    // In a real app, this would save to a backend
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Alterações salvas com sucesso!'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
    setState(() => _isEditing = false);
  }
}
