import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/widgets/custom_button.dart';
import 'package:app_flutter/screens/pilates_participants_screen.dart';

class PilatesScreen extends StatefulWidget {
  const PilatesScreen({super.key});

  @override
  State<PilatesScreen> createState() => _PilatesScreenState();
}

class _PilatesScreenState extends State<PilatesScreen> {
  int _selectedIndex = 0;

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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    final isTablet = MediaQuery.of(context).size.width >= 600;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Row(
          children: [
            if (isTablet) _buildSideNavigation(theme, primaryColor),
            Expanded(
              child: _buildContent(theme, primaryColor, isTablet),
            ),
          ],
        ),
      ),
      bottomNavigationBar: !isTablet ? _buildBottomNavigation(theme, primaryColor) : null,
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
                  onTap: () => setState(() => _selectedIndex = item.index),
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
                  onTap: () => setState(() => _selectedIndex = item.index),
                  borderRadius: BorderRadius.circular(16),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? item.color.withValues(alpha: 0.12) : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isSelected ? item.activeIcon : item.icon,
                          color: isSelected ? item.color : theme.colorScheme.onSurface.withValues(alpha: 0.5),
                          size: 24,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.title,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isSelected ? item.color : theme.colorScheme.onSurface.withValues(alpha: 0.5),
                            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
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
    final item = _menuItems[_selectedIndex];

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: Column(
        children: [
          // Header da tela (apenas no tablet ou quando não há navegação lateral)
          if (isTablet)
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
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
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
              padding: EdgeInsets.all(isTablet ? 24 : 16),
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
      case 0:
        return _buildClassesTab(theme);
      case 1:
        return _buildParticipantsTab(theme);
      case 2:
        return _buildAttendanceTab(theme);
      case 3:
        return _buildContributionsTab(theme);
      default:
        return const SizedBox.shrink();
    }
  }

  // ========== TURMAS ==========
  Widget _buildClassesTab(ThemeData theme) {
    final classes = [
      _PilatesClass(
        name: 'Pilates Solo Iniciante',
        schedule: 'Seg/Qua/Sex • 07:00 - 08:00',
        instructor: 'Dra. Marina Souza',
        capacity: '8/12 vagas',
        status: ClassStatus.active,
        color: const Color(0xFF6A4A9C),
      ),
      _PilatesClass(
        name: 'Pilates Aparelhos Intermediário',
        schedule: 'Ter/Qui • 18:00 - 19:30',
        instructor: 'Dr. Rafael Lima',
        capacity: '6/8 vagas',
        status: ClassStatus.active,
        color: const Color(0xFF4A9C6A),
      ),
      _PilatesClass(
        name: 'Pilates Gestante',
        schedule: 'Sáb • 09:00 - 10:00',
        instructor: 'Dra. Carolina Mendes',
        capacity: '10/10 vagas',
        status: ClassStatus.full,
        color: const Color(0xFF9C6A4A),
      ),
      _PilatesClass(
        name: 'Pilates Reabilitação Lombar',
        schedule: 'Seg/Qua • 14:00 - 15:00',
        instructor: 'Dr. André Costa',
        capacity: '4/6 vagas',
        status: ClassStatus.active,
        color: const Color(0xFF4A6A9C),
      ),
      _PilatesClass(
        name: 'Pilates Avançado',
        schedule: 'Ter/Qui/Sex • 06:30 - 07:30',
        instructor: 'Dra. Marina Souza',
        capacity: '2/8 vagas',
        status: ClassStatus.upcoming,
        color: const Color(0xFF9C4A8A),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Turmas Ativas',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            CustomButton(
              text: 'Nova Turma',
              onPressed: () {
                // TODO: Abrir modal nova turma
              },
              prefixIcon: const Icon(Icons.add, size: 18),
              width: 140,
              height: 40,
            ),
          ],
        ),
        const SizedBox(height: 16),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: classes.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            return _ClassCard(
              pilatesClass: classes[index],
              onTap: () {
                // TODO: Abrir detalhes da turma
              },
            );
          },
        ),
      ],
    );
  }

  // ========== PARTICIPANTES ==========
  Widget _buildParticipantsTab(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Todos os Participantes',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            CustomButton(
              text: 'Adicionar',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PilatesParticipantsScreen(),
                  ),
                );
              },
              prefixIcon: const Icon(Icons.person_add, size: 18),
              width: 130,
              height: 40,
            ),
          ],
        ),
        const SizedBox(height: 16),
        // Botão para acessar tela completa de participantes
        SizedBox(
          width: double.infinity,
          child: CustomButton(
            text: 'Ver Gerenciamento Completo de Participantes',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const PilatesParticipantsScreen(),
                ),
              );
            },
            isOutlined: true,
            prefixIcon: const Icon(Icons.people, size: 18),
            height: 48,
          ),
        ),
      ],
    );
  }

  // ========== FREQUÊNCIA ==========
  Widget _buildAttendanceTab(ThemeData theme) {
    final today = DateTime.now();
    final attendanceRecords = [
      _AttendanceRecord(
        className: 'Pilates Solo Iniciante',
        date: today.subtract(const Duration(days: 1)),
        present: 10,
        total: 12,
        records: [
          {'name': 'Ana Paula Ferreira', 'status': AttendanceStatus.present, 'time': '07:00'},
          {'name': 'Juliana Costa', 'status': AttendanceStatus.present, 'time': '07:02'},
          {'name': 'Fernanda Lima', 'status': AttendanceStatus.late, 'time': '07:15'},
          {'name': 'Roberto Alves', 'status': AttendanceStatus.absent, 'time': '--:--'},
        ],
      ),
      _AttendanceRecord(
        className: 'Pilates Aparelhos Intermediário',
        date: today.subtract(const Duration(days: 2)),
        present: 7,
        total: 8,
        records: [
          {'name': 'Carlos Eduardo Lima', 'status': AttendanceStatus.present, 'time': '18:00'},
          {'name': 'Mariana Santos', 'status': AttendanceStatus.present, 'time': '17:58'},
          {'name': 'Pedro Henrique', 'status': AttendanceStatus.absent, 'time': '--:--'},
        ],
      ),
      _AttendanceRecord(
        className: 'Pilates Reabilitação Lombar',
        date: today.subtract(const Duration(days: 3)),
        present: 5,
        total: 6,
        records: [
          {'name': 'Roberto Alves', 'status': AttendanceStatus.present, 'time': '14:00'},
          {'name': 'Sofia Ribeiro', 'status': AttendanceStatus.present, 'time': '13:55'},
        ],
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Frequência Recente',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            CustomButton(
              text: 'Registrar',
              onPressed: () {
                // TODO: Abrir modal registrar frequência
              },
              prefixIcon: const Icon(Icons.check_circle_outline, size: 18),
              width: 130,
              height: 40,
            ),
          ],
        ),
        const SizedBox(height: 16),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: attendanceRecords.length,
          separatorBuilder: (_, _) => const SizedBox(height: 16),
          itemBuilder: (context, index) {
            return _AttendanceCard(
              record: attendanceRecords[index],
              onTap: () {
                // TODO: Abrir detalhes da frequência
              },
            );
          },
        ),
      ],
    );
  }

  // ========== CONTRIBUIÇÕES ==========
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
                value: 'R\$ ${totalPending.toStringAsFixed(2).replaceAll('.', ',')}',
                color: const Color(0xFF9C6A4A),
                icon: Icons.schedule,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ContributionStatCard(
                label: 'Em Atraso',
                value: 'R\$ ${totalOverdue.toStringAsFixed(2).replaceAll('.', ',')}',
                color: Colors.red,
                icon: Icons.warning_amber,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ContributionStatCard(
                label: 'Recebido',
                value: 'R\$ ${totalPaid.toStringAsFixed(2).replaceAll('.', ',')}',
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
              onTap: () {
                // TODO: Abrir detalhes da contribuição
              },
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

enum ClassStatus { active, full, upcoming, inactive }

class _PilatesClass {
  final String name;
  final String schedule;
  final String instructor;
  final String capacity;
  final ClassStatus status;
  final Color color;

  const _PilatesClass({
    required this.name,
    required this.schedule,
    required this.instructor,
    required this.capacity,
    required this.status,
    required this.color,
  });

  String get statusLabel {
    switch (status) {
      case ClassStatus.active:
        return 'Ativa';
      case ClassStatus.full:
        return 'Lotada';
      case ClassStatus.upcoming:
        return 'Próxima';
      case ClassStatus.inactive:
        return 'Inativa';
    }
  }

  Color get statusColor {
    switch (status) {
      case ClassStatus.active:
        return const Color(0xFF4A9C6A);
      case ClassStatus.full:
        return Colors.red;
      case ClassStatus.upcoming:
        return const Color(0xFF9C6A4A);
      case ClassStatus.inactive:
        return Colors.grey;
    }
  }
}

enum AttendanceStatus { present, late, absent, justified }

class _AttendanceRecord {
  final String className;
  final DateTime date;
  final int present;
  final int total;
  final List<Map<String, dynamic>> records;

  const _AttendanceRecord({
    required this.className,
    required this.date,
    required this.present,
    required this.total,
    required this.records,
  });

  String get formattedDate {
    const months = [
      'jan', 'fev', 'mar', 'abr', 'mai', 'jun',
      'jul', 'ago', 'set', 'out', 'nov', 'dez'
    ];
    return '${date.day} de ${months[date.month - 1]}';
  }

  double get percentage => total > 0 ? present / total : 0.0;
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

  String get formattedAmount => 'R\$ ${amount.toStringAsFixed(2).replaceAll('.', ',')}';

  String get formattedDueDate {
    const months = [
      'jan', 'fev', 'mar', 'abr', 'mai', 'jun',
      'jul', 'ago', 'set', 'out', 'nov', 'dez'
    ];
    return '${dueDate.day} de ${months[dueDate.month - 1]}';
  }

  bool get isOverdue => status == ContributionStatus.overdue || (status == ContributionStatus.pending && dueDate.isBefore(DateTime.now()));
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
          color: isSelected ? item.color.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: isSelected ? Border.all(color: item.color.withValues(alpha: 0.3), width: 1.5) : null,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isSelected ? item.color : item.color.withValues(alpha: 0.1),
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
              Icon(
                Icons.chevron_right,
                color: item.color,
                size: 24,
              ),
          ],
        ),
      ),
    );
  }
}

class _ClassCard extends StatelessWidget {
  final _PilatesClass pilatesClass;
  final VoidCallback onTap;

  const _ClassCard({
    required this.pilatesClass,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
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
          border: Border.all(color: pilatesClass.color.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: pilatesClass.color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.fitness_center,
                    color: pilatesClass.color,
                    size: 22,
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
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        pilatesClass.instructor,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: pilatesClass.statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    pilatesClass.statusLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: pilatesClass.statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _ClassInfoItem(
                  icon: Icons.calendar_today,
                  label: pilatesClass.schedule,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
                const SizedBox(width: 16),
                _ClassInfoItem(
                  icon: Icons.people,
                  label: pilatesClass.capacity,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ],
            ),
          ],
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
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _AttendanceCard extends StatelessWidget {
  final _AttendanceRecord record;
  final VoidCallback onTap;

  const _AttendanceCard({
    required this.record,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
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
            // Header
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.05),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.groups, color: primaryColor, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.className,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          record.formattedDate,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${record.present}/${record.total}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: primaryColor,
                        ),
                      ),
                      Text(
                        '${(record.percentage * 100).toInt()}% presença',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Progress bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: record.percentage,
                  backgroundColor: primaryColor.withValues(alpha: 0.1),
                  valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                  minHeight: 6,
                ),
              ),
            ),

            // Lista de participantes
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: record.records.map((r) {
                  final status = r['status'] as AttendanceStatus;
                  final statusColors = {
                    AttendanceStatus.present: const Color(0xFF4A9C6A),
                    AttendanceStatus.late: const Color(0xFF9C6A4A),
                    AttendanceStatus.absent: Colors.red,
                    AttendanceStatus.justified: Colors.blue,
                  };
                  final statusLabels = {
                    AttendanceStatus.present: 'Presente',
                    AttendanceStatus.late: 'Atraso',
                    AttendanceStatus.absent: 'Falta',
                    AttendanceStatus.justified: 'Justificada',
                  };
                  final statusIcons = {
                    AttendanceStatus.present: Icons.check_circle,
                    AttendanceStatus.late: Icons.access_time,
                    AttendanceStatus.absent: Icons.cancel,
                    AttendanceStatus.justified: Icons.verified,
                  };

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.1),
                          child: Text(
                            (r['name'] as String).isNotEmpty
                                ? (r['name'] as String)[0].toUpperCase()
                                : '?',
                            style: TextStyle(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            r['name'] as String,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: statusColors[status]!.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                statusIcons[status],
                                size: 12,
                                color: statusColors[status],
                              ),
                              const SizedBox(width: 4),
                              Text(
                                statusLabels[status]!,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: statusColors[status],
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          r['time'] as String,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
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

class _ContributionCard extends StatelessWidget {
  final _Contribution contribution;
  final VoidCallback onTap;

  const _ContributionCard({
    required this.contribution,
    required this.onTap,
  });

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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
                    fontWeight: contribution.isOverdue ? FontWeight.w600 : FontWeight.w400,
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