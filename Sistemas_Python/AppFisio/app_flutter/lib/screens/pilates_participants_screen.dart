import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/widgets/custom_button.dart';
import 'package:app_flutter/widgets/custom_text_field.dart';
import 'package:app_flutter/models/pilates_participant.dart';
import 'package:app_flutter/screens/pilates_participant_detail_screen.dart';
import 'package:app_flutter/utils/validators.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/widgets/form_submission.dart';

class PilatesParticipantsScreen extends StatefulWidget {
  const PilatesParticipantsScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<PilatesParticipantsScreen> createState() =>
      _PilatesParticipantsScreenState();
}

class _PilatesParticipantsScreenState extends State<PilatesParticipantsScreen> {
  final _searchController = TextEditingController();
  String _selectedClassFilter = 'Todas';
  List<PilatesParticipant> _allParticipants = [];
  bool _isLoading = true;
  String? _error;
  int _loadGeneration = 0;
  List<String> get _classFilters => [
    'Todas',
    ...(_allParticipants
        .map((p) => p.className)
        .where((s) => s.isNotEmpty && s != 'Todas')
        .toSet()
        .toList()
      ..sort()),
  ];

  @override
  void initState() {
    super.initState();
    _loadParticipants();
  }

  Future<void> _loadParticipants() async {
    final generation = ++_loadGeneration;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final participants = await ApiClient.instance.listPilatesParticipants();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _allParticipants = participants;
        if (!_classFilters.contains(_selectedClassFilter)) {
          _selectedClassFilter = 'Todas';
        }
        _isLoading = false;
      });
    } on SessionExpiredException {
      if (mounted && generation == _loadGeneration) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<PilatesParticipant> get _filteredParticipants {
    var result = _allParticipants;

    // Filtro de busca
    if (_searchController.text.isNotEmpty) {
      final query = _searchController.text.toLowerCase();
      result = result
          .where(
            (p) =>
                p.name.toLowerCase().contains(query) ||
                p.email.toLowerCase().contains(query) ||
                p.phone.contains(query) ||
                p.className.toLowerCase().contains(query),
          )
          .toList();
    }

    // Filtro por turma
    if (_selectedClassFilter != 'Todas') {
      result = result
          .where((p) => p.className == _selectedClassFilter)
          .toList();
    }

    return result;
  }

  int get _activeCount => _allParticipants
      .where((p) => p.status == ParticipantStatus.active)
      .length;
  int get _inactiveCount => _allParticipants
      .where((p) => p.status == ParticipantStatus.inactive)
      .length;
  int get _pendingCount => _allParticipants
      .where((p) => p.status == ParticipantStatus.pending)
      .length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    final isTablet = MediaQuery.of(context).size.width >= 600;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            _buildHeader(theme, primaryColor, isTablet),

            // Stats Row
            if (!_isLoading && _error == null) _buildStatsRow(theme),

            // Search and Filter
            if (!_isLoading && _error == null)
              _buildSearchAndFilter(theme, primaryColor, isTablet),

            // Participant List
            Expanded(child: _buildParticipantList(theme, primaryColor)),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        onPressed: _isLoading || _error != null
            ? null
            : _showAddParticipantDialog,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        child: const Icon(Icons.person_add),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, Color primaryColor, bool isTablet) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        isTablet ? 24 : 16,
        isTablet ? 24 : 16,
        isTablet ? 24 : 16,
        8,
      ),
      color: Colors.white,
      child: Row(
        children: [
          if (widget.onBack != null)
            BackButton(onPressed: widget.onBack)
          else if (ModalRoute.of(context)?.canPop == true)
            const BackButton(),
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.people, color: primaryColor, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Participantes do Pilates',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  'Gerencie alunos e suas turmas',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow(ThemeData theme) {
    final stats = [
      {
        'label': 'Ativos',
        'value': _activeCount.toString(),
        'color': const Color(0xFF4A9C6A),
        'icon': Icons.check_circle,
      },
      {
        'label': 'Inativos',
        'value': _inactiveCount.toString(),
        'color': Colors.grey,
        'icon': Icons.cancel,
      },
      {
        'label': 'Pendentes',
        'value': _pendingCount.toString(),
        'color': const Color(0xFF9C6A4A),
        'icon': Icons.schedule,
      },
      {
        'label': 'Total',
        'value': _allParticipants.length.toString(),
        'color': const Color(0xFF6A4A9C),
        'icon': Icons.people,
      },
    ];

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: stats.map((stat) {
          return Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (stat['color'] as Color).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  FittedBox(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          stat['icon'] as IconData,
                          color: stat['color'] as Color,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          stat['label'] as String,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.7,
                            ),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    stat['value'] as String,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: stat['color'] as Color,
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

  Widget _buildSearchAndFilter(
    ThemeData theme,
    Color primaryColor,
    bool isTablet,
  ) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
        isTablet ? 24 : 16,
        16,
        isTablet ? 24 : 16,
        16,
      ),
      child: Column(
        children: [
          // Search field
          CustomTextField(
            controller: _searchController,
            label: '',
            hintText: 'Buscar por nome, e-mail, telefone ou turma...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.clear,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {});
                    },
                  )
                : null,
            onChanged: (_) => setState(() {}),
            showLabel: false,
          ),
          const SizedBox(height: 12),
          // Class filter dropdown
          Row(
            children: [
              Icon(
                Icons.filter_list,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Filtrar por turma:',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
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
                      value: _selectedClassFilter,
                      isExpanded: true,
                      icon: Icon(
                        Icons.keyboard_arrow_down,
                        color: primaryColor,
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                      items: _classFilters.map((filter) {
                        return DropdownMenuItem(
                          value: filter,
                          child: Text(filter),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedClassFilter = value);
                        }
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantList(ThemeData theme, Color primaryColor) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            TextButton(
              onPressed: _loadParticipants,
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      );
    }
    final participants = _filteredParticipants;

    if (participants.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.people_outline,
              size: 64,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'Nenhum participante encontrado',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tente ajustar sua busca ou filtros',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: participants.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final participant = participants[index];
        return _ParticipantCard(
          participant: participant,
          onTap: () => _navigateToDetail(participant),
        );
      },
    );
  }

  Future<void> _navigateToDetail(PilatesParticipant participant) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            PilatesParticipantDetailScreen(participant: participant),
      ),
    );
    if (mounted) await _loadParticipants();
  }

  Future<void> _showAddParticipantDialog() async {
    final created = await showModalBottomSheet<PilatesParticipant>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const _AddParticipantBottomSheet(),
    );
    if (!mounted) return;
    if (created != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Participante cadastrado.')));
    }
    await _loadParticipants();
  }
}

class _ParticipantCard extends StatelessWidget {
  final PilatesParticipant participant;
  final VoidCallback onTap;

  const _ParticipantCard({required this.participant, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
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
              radius: 26,
              backgroundColor: participant.avatarColor.withValues(alpha: 0.1),
              child: Text(
                participant.name.isNotEmpty
                    ? participant.name[0].toUpperCase()
                    : '?',
                style: TextStyle(
                  color: participant.avatarColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 20,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          participant.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: participant.statusColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          participant.statusLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: participant.statusColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.fitness_center,
                        size: 14,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          participant.className.isEmpty
                              ? 'Turma não informada'
                              : participant.className,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        Icons.email_outlined,
                        size: 14,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          participant.email,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        Icons.phone_outlined,
                        size: 14,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        participant.phone,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              size: 24,
            ),
          ],
        ),
      ),
    );
  }
}

class _AddParticipantBottomSheet extends StatefulWidget {
  const _AddParticipantBottomSheet();

  @override
  State<_AddParticipantBottomSheet> createState() =>
      _AddParticipantBottomSheetState();
}

class _AddParticipantBottomSheetState extends State<_AddParticipantBottomSheet>
    with FormSubmission {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _classController = TextEditingController();
  final _requestId = newRequestId();
  String _selectedPlan = 'Mensal 2x/semana';
  ParticipantStatus _selectedStatus = ParticipantStatus.active;
  Color _avatarColor = const Color(0xFF6A4A9C);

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

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.dividerColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              Text(
                'Novo Participante',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),

              // Nome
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

              // E-mail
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

              // Telefone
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
              const SizedBox(height: 16),

              // Turma
              CustomTextField(
                controller: _classController,
                label: 'Turma (opcional, informativo)',
                hintText: 'Nome da turma',
              ),
              const SizedBox(height: 16),

              // Plano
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
                    icon: Icon(Icons.keyboard_arrow_down, color: primaryColor),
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

              // Status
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

              // Cor do avatar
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
              const SizedBox(height: 24),

              // Botão salvar
              buildSaveError(context),
              CustomButton(
                text: 'Adicionar Participante',
                onPressed: isSaving ? null : _handleAdd,
                isLoading: isSaving,
                width: double.infinity,
              ),
            ],
          ),
        ),
      ),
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

  void _handleAdd() {
    if (!_formKey.currentState!.validate()) return;
    final newParticipant = PilatesParticipant(
      id: '',
      name: _nameController.text.trim(),
      email: _emailController.text.trim(),
      phone: _phoneController.text.trim(),
      className: _classController.text.trim(),
      plan: _selectedPlan,
      status: _selectedStatus,
      avatarColor: _avatarColor,
      joinDate: DateTime.now(),
      lastAttendance: null,
    );

    submit(
      () => ApiClient.instance.createPilatesParticipant(
        newParticipant,
        requestId: _requestId,
      ),
    );
  }
}
