import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/models/pilates_participant.dart';
import 'package:app_flutter/widgets/custom_text_field.dart';

class PilatesAttendanceScreen extends StatefulWidget {
  const PilatesAttendanceScreen({super.key});

  @override
  State<PilatesAttendanceScreen> createState() =>
      _PilatesAttendanceScreenState();
}

class _PilatesAttendanceScreenState extends State<PilatesAttendanceScreen> {
  final _searchController = TextEditingController();
  final _dateController = TextEditingController();
  String _selectedClass = 'Todas as Turmas';
  final List<String> _classFilterOptions = [
    'Todas as Turmas',
    'Pilates Solo Iniciante',
    'Pilates Aparelhos Intermediário',
    'Pilates Gestante',
    'Pilates Reabilitação Lombar',
    'Pilates Avançado',
  ];
  DateTime _selectedDate = DateTime.now();
  final List<PilatesParticipant> _allParticipants =
      PilatesParticipant.getMockParticipants();
  final Set<String> _presentParticipants = {};
  final Set<String> _absentParticipants = {};

  @override
  void initState() {
    super.initState();
    _dateController.text =
        '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}';
  }

  @override
  void dispose() {
    _searchController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  List<PilatesParticipant> get _presentList =>
      _classFiltered.where((p) => _presentParticipants.contains(p.id)).toList();
  List<PilatesParticipant> get _absentList =>
      _classFiltered.where((p) => _absentParticipants.contains(p.id)).toList();

  int get _presentCount => _presentList.length;
  int get _absentCount => _absentList.length;
  int get _totalCount => _classFiltered.length;

  List<PilatesParticipant> get _searchFiltered {
    if (_searchController.text.isEmpty) return _classFiltered;
    final query = _searchController.text.toLowerCase();
    return _classFiltered
        .where(
          (p) =>
              p.name.toLowerCase().contains(query) ||
              p.email.toLowerCase().contains(query) ||
              p.phone.contains(query) ||
              p.className.toLowerCase().contains(query),
        )
        .toList();
  }

  List<PilatesParticipant> get _classFiltered {
    if (_selectedClass == 'Todas as Turmas') return _allParticipants;
    return _allParticipants
        .where((p) => p.className == _selectedClass)
        .toList();
  }

  List<PilatesParticipant> get _finalFiltered => _searchFiltered;

  Future<void> _selectDate(BuildContext context) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(today.year - 20),
      lastDate: DateTime(today.year + 20),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _dateController.text = '${picked.day}/${picked.month}/${picked.year}';
      });
    }
  }

  Future<void> _showClassSelector() async {
    final selectedClass = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Selecionar turma'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: _classFilterOptions.map((className) {
            return ListTile(
              title: Text(className),
              trailing: _selectedClass == className
                  ? Icon(
                      Icons.check,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.of(dialogContext).pop(className),
            );
          }).toList(),
        ),
      ),
    );
    if (!mounted || selectedClass == null) return;
    setState(() => _selectedClass = selectedClass);
  }

  void _toggleAttendance(
    PilatesParticipant participant,
    AttendanceStatus status,
  ) {
    setState(() {
      switch (status) {
        case AttendanceStatus.present:
          if (!_presentParticipants.contains(participant.id)) {
            _presentParticipants.add(participant.id);
            _absentParticipants.remove(participant.id);
          }
          break;
        case AttendanceStatus.absent:
          if (!_absentParticipants.contains(participant.id)) {
            _absentParticipants.add(participant.id);
            _presentParticipants.remove(participant.id);
          }
          break;
        case AttendanceStatus.late:
          break;
        case AttendanceStatus.justified:
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    final isTablet = MediaQuery.of(context).size.width >= 600;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: isTablet
          ? _buildTabletLayout(theme, primaryColor)
          : _buildMobileLayout(theme, primaryColor),
    );
  }

  Widget _buildMobileLayout(ThemeData theme, Color primaryColor) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildMobileHeader(theme, primaryColor),
            const SizedBox(height: 24),
            _buildMobileFilters(theme, primaryColor),
            const SizedBox(height: 24),
            _buildMobileSummary(theme, primaryColor),
            const SizedBox(height: 24),
            _buildMobileParticipantList(theme, primaryColor),
          ],
        ),
      ),
    );
  }

  Widget _buildTabletLayout(ThemeData theme, Color primaryColor) {
    return Row(
      children: [
        _buildTabletSidebar(theme, primaryColor),
        const VerticalDivider(thickness: 1, width: 1),
        Expanded(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTabletHeader(theme, primaryColor),
                  const SizedBox(height: 24),
                  _buildTabletFilters(theme, primaryColor),
                  const SizedBox(height: 24),
                  _buildTabletSummary(theme, primaryColor),
                  const SizedBox(height: 24),
                  _buildTabletParticipantList(theme, primaryColor),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileHeader(ThemeData theme, Color primaryColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            'Frequência do Pilates',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
        IconButton(
          icon: Icon(Icons.calendar_today, color: primaryColor),
          onPressed: () => _selectDate(context),
        ),
      ],
    );
  }

  Widget _buildMobileFilters(ThemeData theme, Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(12),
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
          DropdownButtonFormField<String>(
            initialValue: _selectedClass,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Turma',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              prefixIcon: const Icon(Icons.groups_outlined),
            ),
            items: _classFilterOptions.map((String value) {
              return DropdownMenuItem<String>(
                value: value,
                child: Text(value, overflow: TextOverflow.ellipsis),
              );
            }).toList(),
            onChanged: (String? newValue) {
              if (newValue != null) {
                setState(() => _selectedClass = newValue);
              }
            },
          ),
          const SizedBox(height: 12),

          GestureDetector(
            onTap: () => _selectDate(context),
            child: AbsorbPointer(
              child: TextFormField(
                controller: _dateController,
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Data da Aula',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.calendar_today),
                  hintText:
                      '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileSummary(ThemeData theme, Color primaryColor) {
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
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildSummaryCard(
            label: 'Presentes',
            value: _presentCount.toString(),
            icon: Icons.check_circle,
            color: const Color(0xFF4A9C6A),
          ),
          const SizedBox(width: 8),
          _buildSummaryCard(
            label: 'Ausentes',
            value: _absentCount.toString(),
            icon: Icons.cancel,
            color: Colors.red,
          ),
          const SizedBox(width: 8),
          _buildSummaryCard(
            label: 'Total',
            value: _totalCount.toString(),
            icon: Icons.people,
            color: primaryColor,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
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
    );
  }

  Widget _buildMobileParticipantList(ThemeData theme, Color primaryColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Participantes (${_finalFiltered.length})',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 16),

        CustomTextField(
          controller: _searchController,
          label: 'Buscar participante',
          hintText: 'Digite o nome ou e-mail',
          prefixIcon: const Icon(Icons.search),
          onChanged: (_) => setState(() {}),
        ),

        const SizedBox(height: 16),

        _finalFiltered.isEmpty
            ? const Center(child: Text('Nenhum participante encontrado'))
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemCount: _finalFiltered.length,
                itemBuilder: (context, index) {
                  final participant = _finalFiltered[index];
                  final isPresent = _presentParticipants.contains(
                    participant.id,
                  );
                  final isAbsent = _absentParticipants.contains(participant.id);

                  return ParticipantAttendanceCard(
                    participant: participant,
                    isPresent: isPresent,
                    isAbsent: isAbsent,
                    onTogglePresent: () => setState(
                      () => _toggleAttendance(
                        participant,
                        AttendanceStatus.present,
                      ),
                    ),
                    onToggleAbsent: () => setState(
                      () => _toggleAttendance(
                        participant,
                        AttendanceStatus.absent,
                      ),
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildTabletSidebar(ThemeData theme, Color primaryColor) {
    return Container(
      width: 280,
      color: Colors.white,
      child: Column(
        children: [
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
                    const Expanded(
                      child: Text(
                        'Pilates FisioVida',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF2D2D2D),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Gerencie a frequência',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              itemCount: 2,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                return TabletMenuItem(
                  title: index == 0 ? 'Turma' : 'Data',
                  onTap: index == 0
                      ? _showClassSelector
                      : () => _selectDate(context),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabletHeader(ThemeData theme, Color primaryColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            'Frequência do Pilates',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
        IconButton(
          icon: Icon(Icons.calendar_today, color: primaryColor),
          onPressed: () => _selectDate(context),
        ),
      ],
    );
  }

  Widget _buildTabletFilters(ThemeData theme, Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(12),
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
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _selectedClass,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Turma',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                prefixIcon: const Icon(Icons.groups_outlined),
              ),
              items: _classFilterOptions.map((String value) {
                return DropdownMenuItem<String>(
                  value: value,
                  child: Text(value, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: (String? newValue) {
                if (newValue != null) {
                  setState(() => _selectedClass = newValue);
                }
              },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              onTap: () => _selectDate(context),
              child: AbsorbPointer(
                child: TextFormField(
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: 'Data',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    prefixIcon: const Icon(Icons.calendar_today),
                    hintText:
                        '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabletSummary(ThemeData theme, Color primaryColor) {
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
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildSummaryCard(
            label: 'Presentes',
            value: _presentCount.toString(),
            icon: Icons.check_circle,
            color: const Color(0xFF4A9C6A),
          ),
          const SizedBox(width: 8),
          _buildSummaryCard(
            label: 'Ausentes',
            value: _absentCount.toString(),
            icon: Icons.cancel,
            color: Colors.red,
          ),
          const SizedBox(width: 8),
          _buildSummaryCard(
            label: 'Total',
            value: _totalCount.toString(),
            icon: Icons.people,
            color: primaryColor,
          ),
        ],
      ),
    );
  }

  Widget _buildTabletParticipantList(ThemeData theme, Color primaryColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Participantes (${_finalFiltered.length})',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 16),

        CustomTextField(
          controller: _searchController,
          label: 'Buscar participante',
          hintText: 'Digite o nome ou e-mail',
          prefixIcon: const Icon(Icons.search),
          onChanged: (_) => setState(() {}),
        ),

        const SizedBox(height: 16),

        _finalFiltered.isEmpty
            ? const Center(child: Text('Nenhum participante encontrado'))
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemCount: _finalFiltered.length,
                itemBuilder: (context, index) {
                  final participant = _finalFiltered[index];
                  final isPresent = _presentParticipants.contains(
                    participant.id,
                  );
                  final isAbsent = _absentParticipants.contains(participant.id);

                  return ParticipantAttendanceCard(
                    participant: participant,
                    isPresent: isPresent,
                    isAbsent: isAbsent,
                    onTogglePresent: () => setState(
                      () => _toggleAttendance(
                        participant,
                        AttendanceStatus.present,
                      ),
                    ),
                    onToggleAbsent: () => setState(
                      () => _toggleAttendance(
                        participant,
                        AttendanceStatus.absent,
                      ),
                    ),
                  );
                },
              ),
      ],
    );
  }
}

class ParticipantAttendanceCard extends StatelessWidget {
  final PilatesParticipant participant;
  final bool isPresent;
  final bool isAbsent;
  final VoidCallback onTogglePresent;
  final VoidCallback onToggleAbsent;

  const ParticipantAttendanceCard({
    super.key,
    required this.participant,
    required this.isPresent,
    required this.isAbsent,
    required this.onTogglePresent,
    required this.onToggleAbsent,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final statusColor = isPresent
        ? const Color(0xFF4A9C6A)
        : (isAbsent ? Colors.red : theme.colorScheme.outline);
    final statusLabel = isPresent
        ? 'Presente'
        : (isAbsent ? 'Ausente' : 'Não registrado');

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
        border: Border.all(
          color: isPresent
              ? const Color(0xFF4A9C6A)
              : (isAbsent
                    ? Colors.red
                    : theme.colorScheme.outline.withValues(alpha: 0.3)),
          width: 2,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.1),
            child: Text(
              participant.name.isNotEmpty
                  ? participant.name[0].toUpperCase()
                  : '?',
              style: TextStyle(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 16),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  participant.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  participant.className,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
              border: (isPresent || isAbsent)
                  ? Border.all(color: statusColor, width: 1)
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isPresent
                      ? Icons.check_circle
                      : (isAbsent
                            ? Icons.cancel
                            : Icons.radio_button_unchecked),
                  size: 14,
                  color: statusColor,
                ),
                const SizedBox(width: 4),
                Text(
                  statusLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          PopupMenuButton<AttendanceStatus>(
            onSelected: (status) {
              if (status == AttendanceStatus.present) {
                onTogglePresent();
              } else if (status == AttendanceStatus.absent) {
                onToggleAbsent();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: AttendanceStatus.present,
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      size: 18,
                      color: Color(0xFF4A9C6A),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Presente',
                      style: TextStyle(fontSize: 12, color: Color(0xFF4A9C6A)),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: AttendanceStatus.absent,
                child: Row(
                  children: [
                    const Icon(Icons.cancel, size: 18, color: Colors.red),
                    const SizedBox(width: 8),
                    Text(
                      'Ausente',
                      style: TextStyle(fontSize: 12, color: Colors.red),
                    ),
                  ],
                ),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Icon(
                Icons.tune,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TabletMenuItem extends StatelessWidget {
  final String title;
  final VoidCallback onTap;

  const TabletMenuItem({super.key, required this.title, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.dividerColor.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            Icon(
              Icons.chevron_right,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );
  }
}

enum AttendanceStatus { present, late, absent, justified }
