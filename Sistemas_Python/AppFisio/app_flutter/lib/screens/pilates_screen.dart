import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/screens/pilates_participants_screen.dart';
import 'package:app_flutter/screens/pilates_attendance_screen.dart';
import 'package:app_flutter/screens/pilates_class_enrollments_screen.dart';
import 'package:app_flutter/models/pilates_class.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/widgets/form_submission.dart';

enum _ClassAvailabilityFilter {
  all('Todos'),
  available('Disponíveis'),
  unavailable('Indisponíveis');

  const _ClassAvailabilityFilter(this.label);

  final String label;
}

class PilatesScreen extends StatefulWidget {
  const PilatesScreen({super.key, this.onCreateSession});

  final VoidCallback? onCreateSession;

  @override
  State<PilatesScreen> createState() => _PilatesScreenState();
}

class _PilatesScreenState extends State<PilatesScreen> {
  int _selectedIndex = 0;
  List<PilatesClass> _realClasses = [];
  final TextEditingController _classSearchController = TextEditingController();
  String _classSearchQuery = '';
  _ClassAvailabilityFilter _classAvailabilityFilter =
      _ClassAvailabilityFilter.all;
  bool _showArchived = false;
  bool _loadingClasses = true;
  String? _classError;
  int _loadGeneration = 0;

  void _selectTab(int index) {
    if (_selectedIndex == index) return;
    setState(() => _selectedIndex = index);
  }

  final List<_PilatesMenuItem> _menuItems = [
    _PilatesMenuItem(
      index: 0,
      title: 'Turmas',
      icon: Icons.groups_outlined,
      activeIcon: Icons.groups,
      color: const Color(0xFF6A4A9C),
    ),
    _PilatesMenuItem(
      index: 1,
      title: 'Participantes',
      icon: Icons.people_outline,
      activeIcon: Icons.people,
      color: const Color(0xFF4A9C6A),
    ),
    _PilatesMenuItem(
      index: 2,
      title: 'Frequência',
      icon: Icons.calendar_month_outlined,
      activeIcon: Icons.calendar_month,
      color: const Color(0xFF9C6A4A),
    ),
    _PilatesMenuItem(
      index: 3,
      title: 'Contribuições',
      icon: Icons.attach_money_outlined,
      activeIcon: Icons.attach_money,
      color: const Color(0xFF4A6A9C),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  @override
  void dispose() {
    _classSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadClasses() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loadingClasses = true;
      _classError = null;
    });
    try {
      final groups = await ApiClient.instance.listPilatesClasses(
        archived: _showArchived,
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _realClasses = groups;
        _loadingClasses = false;
      });
    } on SessionExpiredException {
      if (mounted && generation == _loadGeneration) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadingClasses = false;
        _classError = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    final isTablet = MediaQuery.of(context).size.width >= 600;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      body: SafeArea(
        child: Row(
          children: [
            if (isTablet) _buildSideNavigation(theme, primaryColor),
            Expanded(child: _buildContent(theme, primaryColor, isTablet)),
          ],
        ),
      ),
      floatingActionButton: _selectedIndex == 0
          ? FloatingActionButton(
              heroTag: null,
              tooltip: 'Nova turma',
              onPressed: _loadingClasses || _classError != null
                  ? null
                  : () => _showNewClassDialog(),
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add),
            )
          : widget.onCreateSession != null && _selectedIndex != 1
          ? FloatingActionButton(
              heroTag: null,
              tooltip: 'Nova sessão',
              onPressed: widget.onCreateSession,
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add),
            )
          : null,
      bottomNavigationBar: !isTablet
          ? _buildBottomNavigation(theme, primaryColor)
          : null,
    );
  }

  Widget _buildSideNavigation(ThemeData theme, Color primaryColor) {
    return Container(
      width: 280,
      color: Colors.white,
      child: Column(
        children: [
          // Header do menu lateral
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.05),
              border: Border(
                bottom: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.3),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.fitness_center,
                        color: primaryColor,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Pilates FisioVida',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Gerencie suas turmas e alunos',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),

          // Itens do menu
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              itemCount: _menuItems.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = _menuItems[index];
                final isSelected = _selectedIndex == item.index;

                return _SideMenuItem(
                  item: item,
                  isSelected: isSelected,
                  onTap: () => _selectTab(item.index),
                );
              },
            ),
          ),

          // Footer com versão/sair
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.3),
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 20,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'v1.0.0',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation(ThemeData theme, Color primaryColor) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: _menuItems.map((item) {
              final isSelected = _selectedIndex == item.index;
              return Expanded(
                child: InkWell(
                  onTap: () => _selectTab(item.index),
                  borderRadius: BorderRadius.circular(16),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? item.color.withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isSelected ? item.activeIcon : item.icon,
                          color: isSelected
                              ? item.color
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.5,
                                ),
                          size: 24,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.title,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isSelected
                                ? item.color
                                : theme.colorScheme.onSurface.withValues(
                                    alpha: 0.5,
                                  ),
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            fontSize: 11,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(ThemeData theme, Color primaryColor, bool isTablet) {
    if (_selectedIndex == 1) {
      return PilatesParticipantsScreen(onBack: () => _selectTab(0));
    }
    if (_selectedIndex == 0) {
      return _buildClassesTab(theme);
    }
    final item = _menuItems[_selectedIndex];

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: Column(
        children: [
          // Header da tela (apenas no tablet ou quando não há navegação lateral)
          if (isTablet && _selectedIndex != 2)
            Container(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              color: Colors.white,
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: item.color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(item.activeIcon, color: item.color, size: 26),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          _getSubtitle(item.index),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          // Conteúdo principal
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                isTablet ? 24 : 16,
                isTablet ? 24 : 16,
                isTablet ? 24 : 16,
                _selectedIndex == 0 || widget.onCreateSession != null ? 88 : 16,
              ),
              child: _buildTabContent(item.index, theme, primaryColor),
            ),
          ),
        ],
      ),
    );
  }

  String _getSubtitle(int index) {
    switch (index) {
      case 0:
        return 'Gerencie suas turmas de Pilates';
      case 1:
        return 'Visualize e gerencie participantes';
      case 2:
        return 'Controle de frequência das aulas';
      case 3:
        return 'Acompanhe contribuições e pagamentos';
      default:
        return '';
    }
  }

  Widget _buildTabContent(int index, ThemeData theme, Color primaryColor) {
    switch (index) {
      case 2:
        return const PilatesAttendanceScreen(embedded: true);
      case 3:
        return _buildContributionsTab(theme);
      default:
        return const SizedBox.shrink();
    }
  }

  // ========== TURMAS ==========
  Future<void> _showClassDetails(PilatesClass pilatesClass) async {
    try {
      pilatesClass = await ApiClient.instance.getPilatesClass(pilatesClass.id);
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
      return;
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
      return;
    }
    if (!mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (context) => _ClassDetailsDialog(pilatesClass: pilatesClass),
    );
    if (!mounted || action == null) return;
    if (action == 'enrollments') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              PilatesClassEnrollmentsScreen(classId: pilatesClass.id),
        ),
      );
      if (mounted) await _loadClasses();
      return;
    }
    if (action == 'edit') {
      await _showNewClassDialog(pilatesClass);
      return;
    }
    if (action == 'archive') {
      try {
        pilatesClass = await ApiClient.instance.getPilatesClass(
          pilatesClass.id,
        );
      } on SessionExpiredException {
        if (mounted) returnToLogin(context);
        return;
      } on ApiException catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.message)));
        }
        return;
      }
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Arquivar turma?'),
          content: Text(
            'Esta turma possui ${pilatesClass.participantCount} participante(s) vinculado(s). '
            'Os vínculos e participantes serão preservados. Revise compromissos futuros; '
            'nada será cancelado automaticamente.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Arquivar'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    try {
      if (action == 'archive') {
        await ApiClient.instance.archivePilatesClass(pilatesClass.id);
      } else {
        await ApiClient.instance.restorePilatesClass(pilatesClass.id);
      }
      if (mounted) await _loadClasses();
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _showNewClassDialog([PilatesClass? existing]) async {
    await showDialog<PilatesClass>(
      context: context,
      builder: (_) => _NewPilatesClassDialog(
        classColor: Theme.of(context).colorScheme.primary,
        existing: existing,
      ),
    );
    if (mounted) await _loadClasses();
  }

  Widget _buildClassesTab(ThemeData theme) {
    final query = _classSearchQuery.trim().toLowerCase();
    final classes = _realClasses.where((group) {
      final matchesSearch =
          query.isEmpty ||
          group.name.toLowerCase().contains(query) ||
          group.instructor.toLowerCase().contains(query) ||
          group.schedule.toLowerCase().contains(query);
      final available =
          !group.archived && group.participantCount < group.capacity;
      final matchesAvailability = switch (_classAvailabilityFilter) {
        _ClassAvailabilityFilter.all => true,
        _ClassAvailabilityFilter.available => available,
        _ClassAvailabilityFilter.unavailable => !available,
      };
      return matchesSearch && matchesAvailability;
    }).toList();
    final hasFilters =
        query.isNotEmpty ||
        _classAvailabilityFilter != _ClassAvailabilityFilter.all;
    final primaryColor = theme.colorScheme.primary;

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Turmas',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _classSearchController,
                  decoration: InputDecoration(
                    hintText: 'Buscar turma...',
                    prefixIcon: Icon(
                      Icons.search,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                    suffixIcon: _classSearchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'Limpar busca',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _classSearchController.clear();
                              setState(() => _classSearchQuery = '');
                            },
                          )
                        : null,
                  ),
                  onChanged: (value) =>
                      setState(() => _classSearchQuery = value),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Ativas')),
                    ButtonSegment(value: true, label: Text('Arquivadas')),
                  ],
                  selected: {_showArchived},
                  onSelectionChanged: (value) {
                    if (value.first == _showArchived) return;
                    setState(() => _showArchived = value.first);
                    _loadClasses();
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _ClassAvailabilityFilter.values.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final filter = _ClassAvailabilityFilter.values[index];
                      final selected = filter == _classAvailabilityFilter;
                      return FilterChip(
                        label: Text(filter.label),
                        selected: selected,
                        onSelected: (_) =>
                            setState(() => _classAvailabilityFilter = filter),
                        selectedColor: primaryColor.withValues(alpha: 0.15),
                        checkmarkColor: primaryColor,
                        labelStyle: TextStyle(
                          color: selected
                              ? primaryColor
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.7,
                                ),
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                        side: BorderSide(
                          color: selected
                              ? primaryColor
                              : theme.colorScheme.outline.withValues(
                                  alpha: 0.3,
                                ),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loadingClasses
                ? const Center(child: CircularProgressIndicator())
                : _classError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_classError!, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: _loadClasses,
                            child: const Text('Tentar novamente'),
                          ),
                        ],
                      ),
                    ),
                  )
                : classes.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        hasFilters
                            ? 'Nenhuma turma encontrada.'
                            : _showArchived
                            ? 'Nenhuma turma arquivada.'
                            : 'Nenhuma turma cadastrada.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                    itemCount: classes.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final group = classes[index];
                      return _ClassCard(
                        pilatesClass: group,
                        onTap: () => _showClassDetails(group),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ========== FREQUÊNCIA ==========
  void _showContributionDetails(_Contribution contribution) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Detalhes da contribuição'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              contribution.participant,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            _PilatesDetailRow(label: 'Turma', value: contribution.className),
            _PilatesDetailRow(label: 'Plano', value: contribution.plan),
            _PilatesDetailRow(
              label: 'Valor',
              value: contribution.formattedAmount,
            ),
            _PilatesDetailRow(
              label: 'Vencimento',
              value: contribution.formattedDueDate,
            ),
            _PilatesDetailRow(
              label: 'Status',
              value: contribution.statusLabel,
              valueColor: contribution.statusColor,
            ),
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

  Widget _buildContributionsTab(ThemeData theme) {
    final contributions = [
      _Contribution(
        participant: 'Ana Paula Ferreira',
        className: 'Pilates Solo Iniciante',
        plan: 'Mensal 3x/semana',
        amount: 350.00,
        dueDate: DateTime.now().add(const Duration(days: 5)),
        status: ContributionStatus.pending,
      ),
      _Contribution(
        participant: 'Carlos Eduardo Lima',
        className: 'Pilates Aparelhos Intermediário',
        plan: 'Mensal 2x/semana',
        amount: 280.00,
        dueDate: DateTime.now().subtract(const Duration(days: 2)),
        status: ContributionStatus.overdue,
      ),
      _Contribution(
        participant: 'Roberto Alves',
        className: 'Pilates Reabilitação Lombar',
        plan: 'Trimestral',
        amount: 750.00,
        dueDate: DateTime.now().add(const Duration(days: 15)),
        status: ContributionStatus.paid,
      ),
      _Contribution(
        participant: 'Juliana Costa',
        className: 'Pilates Solo Iniciante',
        plan: 'Mensal 3x/semana',
        amount: 350.00,
        dueDate: DateTime.now().add(const Duration(days: 10)),
        status: ContributionStatus.pending,
      ),
      _Contribution(
        participant: 'Mariana Santos',
        className: 'Pilates Gestante',
        plan: 'Avulso',
        amount: 80.00,
        dueDate: DateTime.now().subtract(const Duration(days: 1)),
        status: ContributionStatus.overdue,
      ),
    ];

    final totalPending = contributions
        .where((c) => c.status == ContributionStatus.pending)
        .fold(0.0, (sum, c) => sum + c.amount);
    final totalOverdue = contributions
        .where((c) => c.status == ContributionStatus.overdue)
        .fold(0.0, (sum, c) => sum + c.amount);
    final totalPaid = contributions
        .where((c) => c.status == ContributionStatus.paid)
        .fold(0.0, (sum, c) => sum + c.amount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Resumo financeiro
        Row(
          children: [
            Expanded(
              child: _ContributionStatCard(
                label: 'A Receber',
                value:
                    'R\$ ${totalPending.toStringAsFixed(2).replaceAll('.', ',')}',
                color: const Color(0xFF9C6A4A),
                icon: Icons.schedule,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ContributionStatCard(
                label: 'Em Atraso',
                value:
                    'R\$ ${totalOverdue.toStringAsFixed(2).replaceAll('.', ',')}',
                color: Colors.red,
                icon: Icons.warning_amber,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ContributionStatCard(
                label: 'Recebido',
                value:
                    'R\$ ${totalPaid.toStringAsFixed(2).replaceAll('.', ',')}',
                color: const Color(0xFF4A9C6A),
                icon: Icons.check_circle,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Contribuições',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: contributions.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            return _ContributionCard(
              contribution: contributions[index],
              onTap: () => _showContributionDetails(contributions[index]),
            );
          },
        ),
      ],
    );
  }
}

// ========== MODELOS AUXILIARES ==========

class _PilatesMenuItem {
  final int index;
  final String title;
  final IconData icon;
  final IconData activeIcon;
  final Color color;

  const _PilatesMenuItem({
    required this.index,
    required this.title,
    required this.icon,
    required this.activeIcon,
    required this.color,
  });
}

class _ClassDetailsDialog extends StatelessWidget {
  const _ClassDetailsDialog({required this.pilatesClass});

  final PilatesClass pilatesClass;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    const borderColor = Color(0xFFD8CADC);
    final details = <(String, String)>[
      ('Instrutor', pilatesClass.instructor),
      ('Horário', pilatesClass.schedule),
      ('Capacidade', '${pilatesClass.capacity}'),
      ('Participantes vinculados', '${pilatesClass.participantCount}'),
      (
        'Vagas disponíveis',
        '${(pilatesClass.capacity - pilatesClass.participantCount).clamp(0, pilatesClass.capacity)}',
      ),
      ('Lista de espera', '${pilatesClass.waitingCount}'),
    ];
    final textButtonStyle = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 48),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      foregroundColor: primary,
    );

    return AlertDialog(
      backgroundColor: const Color(0xFFEEE8EF),
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'DETALHES DA TURMA',
            style: TextStyle(
              color: primary,
              fontSize: 11,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            pilatesClass.name,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: const Color(0xFF17131A),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9F5FA),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (label, value) in details) ...[
                      _ClassDetailLine(label: label, value: Text(value)),
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: borderColor,
                      ),
                    ],
                    _ClassDetailLine(
                      label: 'Status',
                      value: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: pilatesClass.archived
                              ? const Color(0xFFE6E2E6)
                              : const Color(0xFFE2F0E3),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 6,
                              color: pilatesClass.archived
                                  ? Colors.grey.shade700
                                  : const Color(0xFF16822B),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              pilatesClass.archived ? 'Arquivada' : 'Ativa',
                              style: TextStyle(
                                fontSize: 13,
                                color: pilatesClass.archived
                                    ? Colors.grey.shade800
                                    : const Color(0xFF126E24),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Divider(height: 1, thickness: 1, color: borderColor),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
      buttonPadding: EdgeInsets.zero,
      actions: [
        SizedBox(
          width: double.maxFinite,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 4,
            runSpacing: 4,
            children: [
              TextButton(
                style: textButtonStyle.copyWith(
                  foregroundColor: const WidgetStatePropertyAll(
                    Color(0xFF17131A),
                  ),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('Fechar'),
              ),
              TextButton(
                style: textButtonStyle,
                onPressed: () => Navigator.pop(
                  context,
                  pilatesClass.archived ? 'restore' : 'archive',
                ),
                child: Text(pilatesClass.archived ? 'Restaurar' : 'Arquivar'),
              ),
              if (!pilatesClass.archived)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primary,
                    side: const BorderSide(color: borderColor),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    minimumSize: const Size(0, 48),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => Navigator.pop(context, 'edit'),
                  child: const Text('Editar'),
                ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  minimumSize: const Size(0, 48),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.pop(context, 'enrollments'),
                child: const Text('Inscrições'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ClassDetailLine extends StatelessWidget {
  const _ClassDetailLine({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: Text(
                label,
                style: const TextStyle(color: Color(0xFF28212C), fontSize: 13),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 7,
              child: DefaultTextStyle(
                style: const TextStyle(
                  color: Color(0xFF17131A),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.right,
                child: Align(alignment: Alignment.centerRight, child: value),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewPilatesClassDialog extends StatefulWidget {
  final Color classColor;
  final PilatesClass? existing;

  const _NewPilatesClassDialog({required this.classColor, this.existing});

  @override
  State<_NewPilatesClassDialog> createState() => _NewPilatesClassDialogState();
}

class _NewPilatesClassDialogState extends State<_NewPilatesClassDialog>
    with FormSubmission {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _instructorController = TextEditingController();
  final _capacityController = TextEditingController();
  final _requestId = newRequestId();
  final _days = <int>{};
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  String? _legacySchedule;
  static const _dayNames = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _nameController.text = existing.name;
      _readSchedule(existing.schedule);
      _instructorController.text = existing.instructor;
      _capacityController.text = '${existing.capacity}';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _instructorController.dispose();
    _capacityController.dispose();
    super.dispose();
  }

  Future<void> _createClass() async {
    if (_formKey.currentState?.validate() != true) return;
    final capacity = int.parse(_capacityController.text.trim());
    final existing = widget.existing;
    if (existing != null && capacity < existing.participantCount) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Reduzir capacidade?'),
          content: const Text(
            'Os primeiros inscritos excedentes serão movidos para o fim da lista de espera.',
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
    }

    final group = PilatesClass(
      id: widget.existing?.id ?? '',
      name: _nameController.text.trim(),
      schedule: _days.isEmpty && _startTime == null
          ? _legacySchedule!
          : '${_dayLabel()} • ${_formatTime(_startTime!)}${_endTime == null ? '' : ' - ${_formatTime(_endTime!)}'}',
      instructor: _instructorController.text.trim(),
      capacity: capacity,
      color: widget.existing?.color ?? widget.classColor,
    );
    submit(
      () => widget.existing == null
          ? ApiClient.instance.createPilatesClass(group, requestId: _requestId)
          : ApiClient.instance.updatePilatesClass(group),
    );
  }

  String _formatTime(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  String _dayLabel() => [
    for (var i = 0; i < _dayNames.length; i++)
      if (_days.contains(i)) _dayNames[i],
  ].join('/');

  void _readSchedule(String text) {
    final match = RegExp(
      r'^\s*([A-Za-zÀ-ÿ]+(?:\s*[/,]\s*[A-Za-zÀ-ÿ]+)*)\s*(?:•\s*)?(\d{1,2})(?::(\d{2})|h)?(?:\s*-\s*(\d{1,2})(?::(\d{2})|h)?)?\s*$',
      caseSensitive: false,
    ).firstMatch(text);
    if (match == null) {
      _legacySchedule = text;
      return;
    }
    const aliases = {
      'seg': 0,
      'segunda': 0,
      'ter': 1,
      'terça': 1,
      'terca': 1,
      'qua': 2,
      'quarta': 2,
      'qui': 3,
      'quinta': 3,
      'sex': 4,
      'sexta': 4,
      'sáb': 5,
      'sab': 5,
      'sábado': 5,
      'sabado': 5,
      'dom': 6,
      'domingo': 6,
    };
    final parsedDays = <int>{};
    for (final name in match.group(1)!.split(RegExp(r'[/,]'))) {
      final day = aliases[name.trim().toLowerCase()];
      if (day == null) {
        _legacySchedule = text;
        return;
      }
      parsedDays.add(day);
    }
    TimeOfDay? parseTime(String? hours, String? minutes) {
      if (hours == null) return null;
      final hour = int.parse(hours);
      final minute = int.parse(minutes ?? '0');
      if (hour > 23 || minute > 59) return null;
      return TimeOfDay(hour: hour, minute: minute);
    }

    final start = parseTime(match.group(2), match.group(3));
    final end = parseTime(match.group(4), match.group(5));
    if (start == null || (match.group(4) != null && end == null)) {
      _legacySchedule = text;
      return;
    }
    _days.addAll(parsedDays);
    _startTime = start;
    _endTime = end;
  }

  Future<void> _selectDays() async {
    final selected = Set<int>.of(_days);
    final result = await showDialog<Set<int>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Dias da semana'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < _dayNames.length; i++)
                    CheckboxListTile(
                      title: Text(_dayNames[i]),
                      value: selected.contains(i),
                      onChanged: (value) => update(() {
                        if (value == true) {
                          selected.add(i);
                        } else {
                          selected.remove(i);
                        }
                      }),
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
              onPressed: () => Navigator.pop(context, selected),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _days
          ..clear()
          ..addAll(result);
      });
    }
  }

  Future<void> _selectTime({required bool end}) async {
    final result = await showTimePicker(
      context: context,
      initialTime:
          (end ? _endTime : _startTime) ?? const TimeOfDay(hour: 8, minute: 0),
    );
    if (result != null && mounted) {
      setState(() {
        if (end) {
          _endTime = result;
        } else {
          _startTime = result;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Nova Turma' : 'Editar Turma'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nome da turma',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.words,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Informe o nome da turma'
                      : null,
                ),
                buildSaveError(context),
                const SizedBox(height: 12),
                if (_legacySchedule != null) ...[
                  Text(
                    'Horário anterior: $_legacySchedule. Selecione dias e horário para substituí-lo.',
                  ),
                  const SizedBox(height: 12),
                ],
                FormField<Set<int>>(
                  validator: (_) =>
                      _days.isEmpty &&
                          !(_legacySchedule != null &&
                              _startTime == null &&
                              _endTime == null)
                      ? 'Selecione os dias da turma'
                      : null,
                  builder: (field) => InkWell(
                    onTap: _selectDays,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Dias da semana',
                        prefixIcon: const Icon(Icons.calendar_today),
                        border: const OutlineInputBorder(),
                        errorText: field.errorText,
                      ),
                      child: Text(
                        _days.isEmpty ? 'Selecionar dias' : _dayLabel(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FormField<TimeOfDay>(
                  validator: (_) =>
                      _startTime == null &&
                          !(_legacySchedule != null &&
                              _days.isEmpty &&
                              _endTime == null)
                      ? 'Selecione o horário'
                      : null,
                  builder: (field) => InkWell(
                    onTap: () => _selectTime(end: false),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Horário de início',
                        prefixIcon: const Icon(Icons.access_time),
                        border: const OutlineInputBorder(),
                        errorText: field.errorText,
                      ),
                      child: Text(
                        _startTime == null
                            ? 'Selecionar horário'
                            : _formatTime(_startTime!),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () => _selectTime(end: true),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Horário de término (opcional)',
                      prefixIcon: const Icon(Icons.access_time),
                      border: const OutlineInputBorder(),
                      suffixIcon: _endTime == null
                          ? null
                          : IconButton(
                              tooltip: 'Limpar horário de término',
                              onPressed: () => setState(() => _endTime = null),
                              icon: const Icon(Icons.clear),
                            ),
                    ),
                    child: Text(
                      _endTime == null
                          ? 'Selecionar horário'
                          : _formatTime(_endTime!),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _instructorController,
                  decoration: const InputDecoration(
                    labelText: 'Instrutor(a)',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.words,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Informe o nome do instrutor'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _capacityController,
                  decoration: const InputDecoration(
                    labelText: 'Capacidade total',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) {
                    final capacity = int.tryParse(value?.trim() ?? '');
                    return capacity == null || capacity < 1
                        ? 'Informe uma quantidade maior que zero'
                        : null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: isSaving ? null : _createClass,
          child: isSaving
              ? savingIndicator
              : Text(
                  widget.existing == null ? 'Criar turma' : 'Salvar alterações',
                ),
        ),
      ],
    );
  }
}

enum ContributionStatus { pending, paid, overdue, cancelled }

class _Contribution {
  final String participant;
  final String className;
  final String plan;
  final double amount;
  final DateTime dueDate;
  final ContributionStatus status;

  const _Contribution({
    required this.participant,
    required this.className,
    required this.plan,
    required this.amount,
    required this.dueDate,
    required this.status,
  });

  String get statusLabel {
    switch (status) {
      case ContributionStatus.pending:
        return 'Pendente';
      case ContributionStatus.paid:
        return 'Pago';
      case ContributionStatus.overdue:
        return 'Em Atraso';
      case ContributionStatus.cancelled:
        return 'Cancelado';
    }
  }

  Color get statusColor {
    switch (status) {
      case ContributionStatus.pending:
        return const Color(0xFF9C6A4A);
      case ContributionStatus.paid:
        return const Color(0xFF4A9C6A);
      case ContributionStatus.overdue:
        return Colors.red;
      case ContributionStatus.cancelled:
        return Colors.grey;
    }
  }

  String get formattedAmount =>
      'R\$ ${amount.toStringAsFixed(2).replaceAll('.', ',')}';

  String get formattedDueDate {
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
    return '${dueDate.day} de ${months[dueDate.month - 1]}';
  }

  bool get isOverdue =>
      status == ContributionStatus.overdue ||
      (status == ContributionStatus.pending &&
          dueDate.isBefore(DateTime.now()));
}

// ========== WIDGETS DE APOIO ==========

class _SideMenuItem extends StatelessWidget {
  final _PilatesMenuItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _SideMenuItem({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? item.color.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: isSelected
              ? Border.all(color: item.color.withValues(alpha: 0.3), width: 1.5)
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isSelected
                    ? item.color
                    : item.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isSelected ? item.activeIcon : item.icon,
                color: isSelected ? Colors.white : item.color,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                item.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: isSelected ? item.color : theme.colorScheme.onSurface,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            if (isSelected)
              Icon(Icons.chevron_right, color: item.color, size: 24),
          ],
        ),
      ),
    );
  }
}

class _ClassCard extends StatelessWidget {
  final PilatesClass pilatesClass;
  final VoidCallback onTap;

  const _ClassCard({required this.pilatesClass, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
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
                backgroundColor: pilatesClass.color.withValues(alpha: 0.1),
                child: Text(
                  pilatesClass.name.isNotEmpty
                      ? pilatesClass.name[0].toUpperCase()
                      : '?',
                  style: TextStyle(
                    color: pilatesClass.color,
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
                      pilatesClass.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pilatesClass.instructor,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    _ClassInfoItem(
                      icon: Icons.access_time,
                      label: pilatesClass.schedule,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 2),
                    _ClassInfoItem(
                      icon: Icons.people_outline,
                      label:
                          '${(pilatesClass.capacity - pilatesClass.participantCount).clamp(0, pilatesClass.capacity)} vagas • ${pilatesClass.archived || pilatesClass.participantCount >= pilatesClass.capacity ? 'Indisponível' : 'Disponível'}',
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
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
        ),
      ),
    );
  }
}

class _ClassInfoItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _ClassInfoItem({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _ContributionStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _ContributionStatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

class _PilatesDetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _PilatesDetailRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(color: valueColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContributionCard extends StatelessWidget {
  final _Contribution contribution;
  final VoidCallback onTap;

  const _ContributionCard({required this.contribution, required this.onTap});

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
          border: contribution.isOverdue
              ? Border.all(color: Colors.red.withValues(alpha: 0.3), width: 1)
              : null,
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.1),
              child: Text(
                contribution.participant.isNotEmpty
                    ? contribution.participant[0].toUpperCase()
                    : '?',
                style: TextStyle(
                  color: theme.colorScheme.primary,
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
                    contribution.participant,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    contribution.className,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  Text(
                    contribution.plan,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  contribution.formattedAmount,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: contribution.statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    contribution.statusLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: contribution.statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Vence: ${contribution.formattedDueDate}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: contribution.isOverdue
                        ? Colors.red
                        : theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    fontWeight: contribution.isOverdue
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
