import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/models/pilates_participant.dart';
import 'package:app_flutter/widgets/custom_button.dart';
import 'package:app_flutter/widgets/custom_text_field.dart';

class PilatesAttendanceScreen extends StatefulWidget {
  const PilatesAttendanceScreen({super.key});

  @override
  State<PilatesAttendanceScreen> createState() => _PilatesAttendanceScreenState();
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
  final List<PilatesParticipant> _allParticipants = PilatesParticipant.getMockParticipants();
  late List<PilatesParticipant> _filteredParticipants;
  final Set<String> _presentParticipants = {};
  final Set<String> _absentParticipants = {};

  @override
  void initState() {
    super.initState();
    _filteredParticipants = List.from(_allParticipants);
    _dateController.text = '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}';
  }

  @override
  void dispose() {
    _searchController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  List<PilatesParticipant> get _presentList =>
      _filteredParticipants.where((p) => _presentParticipants.contains(p.id)).toList();
  List<PilatesParticipant> get _absentList =>
      _filteredParticipants.where((p) => _absentParticipants.contains(p.id)).toList();

  int get _presentCount => _presentList.length;
  int get _absentCount => _absentList.length;
  int get _totalCount => _filteredParticipants.length;

  List<PilatesParticipant> get _searchFiltered {
    if (_searchController.text.isEmpty) return _filteredParticipants;
    final query = _searchController.text.toLowerCase();
    return _filteredParticipants.where((p) =>
        p.name.toLowerCase().contains(query) ||
        p.email.toLowerCase().contains(query) ||
        p.phone.contains(query) ||
        p.className.toLowerCase().contains(query)
    ).toList();
  }

  List<PilatesParticipant> get _classFiltered {
    if (_selectedClass == 'Todas as Turmas') return _searchFiltered;
    return _searchFiltered.where((p) => p.className == _selectedClass).toList();
  }

  List<PilatesParticipant> get _finalFiltered => _classFiltered;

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

  void _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _dateController.text = '${picked.day}/${picked.month}/${picked.year}';
      });
    }
  }

  void _toggleAttendance(PilatesParticipant participant, AttendanceStatus status) {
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

  void _showAttendanceBottomSheet(PilatesParticipant participant) {
    final isCurrentlyPresent = _presentParticipants.contains(participant.id);
    final isCurrentlyAbsent = _absentParticipants.contains(participant.id);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.5,
        minChildSize: 0.3,
        maxChildSize: 0.8,
        builder: (context, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Marcar Frequência: ${participant.name}',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 24),

                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: participant.avatarColor.withValues(alpha: 0.1),
                        child: Text(
                          participant.name.isNotEmpty ? participant.name[0].toUpperCase() : '?',
                          style: TextStyle(
                            color: participant.avatarColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 24,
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
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              participant.className,
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                Text(
                  'Status atual: ${_getStatusLabel(participant.status)}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 16),

                _buildStatusOption(
                  context,
                  label: 'Presente',
                  icon: Icons.check_circle,
                  color: const Color(0xFF4A9C6A),
                  isSelected: !isCurrentlyAbsent,
                  onTap: () {
                    setState(() {
                      if (_presentParticipants.contains(participant.id)) {
                        _presentParticipants.remove(participant.id);
                      } else {
                        _absentParticipants.remove(participant.id);
                        _presentParticipants.add(participant.id);
                      }
                    });
                    Navigator.pop(context);
                  },
                ),
                _buildStatusOption(
                  context,
                  label: 'Ausente',
                  icon: Icons.cancel,
                  color: Colors.red,
                  isSelected: !isCurrentlyPresent,
                  onTap: () {
                    setState(() {
                      if (_absentParticipants.contains(participant.id)) {
                        _absentParticipants.remove(participant.id);
                      } else {
                        _presentParticipants.remove(participant.id);
                        _absentParticipants.add(participant.id);
                      }
                    });
                    Navigator.pop(context);
                  },
                ),
                _buildStatusOption(
                  context,
                  label: 'Justificada',
                  icon: Icons.verified,
                  color: Colors.blue,
                  isSelected: false,
                  onTap: () {
                    Navigator.pop(context);
                  },
                ),
                _buildStatusOption(
                  context,
                  label: 'Atrasada',
                  icon: Icons.access_time,
                  color: const Color(0xFF9C6A4A),
                  isSelected: false,
                  onTap: () {
                    Navigator.pop(context);
                  },
                ),
                const SizedBox(height: 24),

                SizedBox(
                  width: double.infinity,
                  child: CustomButton(
                    text: 'Salvar Frequência',
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Frequência salva com sucesso!'),
                          backgroundColor: Color(0xFF6A4A9C),
                        ),
                      );
                      Navigator.pop(context);
                    },
                    isOutlined: false,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusOption(
      BuildContext context, {
        required String label,
        required IconData icon,
        required Color color,
        required bool isSelected,
        required VoidCallback onTap,
      }) {
    final theme = Theme.of(context);
    final bool isThisOptionSelected = isSelected;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isThisOptionSelected
              ? color.withValues(alpha: 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: isThisOptionSelected
              ? Border.all(color: color.withValues(alpha: 0.3), width: 1.5)
              : null,
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (isThisOptionSelected)
              Icon(
                Icons.check,
                color: color,
                size: 20,
              ),
          ],
        ),
      ),
    );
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
        Text(
          'Frequência do Pilates',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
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
                child: Text(value),
              );
            }).toList(),
            onChanged: (String? newValue) {
              setState(() {
                _selectedClass = newValue!;
                _filteredParticipants = _classClassFilter(newValue);
              });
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
                  hintText: '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                ),
                onChanged: (value) {},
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

        _filteredParticipants.isEmpty
            ? const Center(child: Text('Nenhum participante encontrado'))
            : Expanded(
          child: ListView.separated(
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemCount: _filteredParticipants.length,
            itemBuilder: (context, index) {
              final participant = _filteredParticipants[index];
              final isPresent = _presentParticipants.contains(participant.id);
              final isAbsent = _absentParticipants.contains(participant.id);

              return ParticipantAttendanceCard(
                participant: participant,
                isPresent: isPresent,
                isAbsent: isAbsent,
                onTogglePresent: () =>
                    setState(() => _toggleAttendance(participant, AttendanceStatus.present)),
                onToggleAbsent: () =>
                    setState(() => _toggleAttendance(participant, AttendanceStatus.absent)),
              );
            },
          ),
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
                      child: Icon(Icons.fitness_center, color: primaryColor, size: 28),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Pilates FisioVida',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF2D2D2D),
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
                  onTap: () {},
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
        Text(
          'Frequência do Pilates',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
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
                  child: Text(value),
                );
              }).toList(),
              onChanged: (String? newValue) {
                setState(() {
                  _selectedClass = newValue!;
                });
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
                  onChanged: (value) {},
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

        _filteredParticipants.isEmpty
            ? const Center(child: Text('Nenhum participante encontrado'))
            : Expanded(
          child: ListView.separated(
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemCount: _filteredParticipants.length,
            itemBuilder: (context, index) {
              final participant = _filteredParticipants[index];
              final isPresent = _presentParticipants.contains(participant.id);
              final isAbsent = _absentParticipants.contains(participant.id);

              return ParticipantAttendanceCard(
                participant: participant,
                isPresent: isPresent,
                isAbsent: isAbsent,
                onTogglePresent: () =>
                    setState(() => _toggleAttendance(participant, AttendanceStatus.present)),
                onToggleAbsent: () =>
                    setState(() => _toggleAttendance(participant, AttendanceStatus.absent)),
              );
            },
          ),
        ),
      ],
    );
  }

  List<PilatesParticipant> _classClassFilter(String value) {
    if (value == 'Todas as Turmas') return _searchFiltered;
    return _searchFiltered.where((p) => p.className == value).toList();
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

    return InkWell(
      onTap: () {},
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
          border: Border.all(
            color: isPresent
                ? const Color(0xFF4A9C6A)
                : (isAbsent ? Colors.red : theme.colorScheme.outline.withValues(alpha: 0.3)),
            width: 2,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.1),
              child: Text(
                participant.name.isNotEmpty ? participant.name[0].toUpperCase() : '?',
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
                color: isPresent
                    ? const Color(0xFF4A9C6A).withValues(alpha: 0.1)
                    : (isAbsent ? Colors.red.withValues(alpha: 0.1) : theme.colorScheme.outline.withValues(alpha: 0.1)),
                borderRadius: BorderRadius.circular(20),
                border: isPresent
                    ? Border.all(color: const Color(0xFF4A9C6A), width: 1)
                    : (isAbsent ? Border.all(color: Colors.red, width: 1) : null),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isPresent ? Icons.check_circle : Icons.cancel,
                    size: 14,
                    color: isPresent ? const Color(0xFF4A9C6A) : Colors.red,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isPresent ? 'Presente' : 'Ausente',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isPresent ? const Color(0xFF4A9C6A) : Colors.red,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            PopupMenuButton<AttendanceStatus>(
              onSelected: (AttendanceStatus status) {},
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: AttendanceStatus.present,
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle, size: 18, color: Color(0xFF4A9C6A)),
                      const SizedBox(width: 8),
                      Text('Presente', style: TextStyle(fontSize: 12, color: Color(0xFF4A9C6A))),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: AttendanceStatus.absent,
                  child: Row(
                    children: [
                      const Icon(Icons.cancel, size: 18, color: Colors.red),
                      const SizedBox(width: 8),
                      Text('Ausente', style: TextStyle(fontSize: 12, color: Colors.red)),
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
                child: Icon(Icons.tune, color: theme.colorScheme.onSurface.withValues(alpha: 0.5), size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TabletMenuItem extends StatelessWidget {
  final String title;
  final VoidCallback onTap;

  const TabletMenuItem({
    super.key,
    required this.title,
    required this.onTap,
  });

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
            Icon(Icons.chevron_right, color: theme.colorScheme.onSurface.withValues(alpha: 0.4)),
          ],
        ),
      ),
    );
  }
}

enum AttendanceStatus { present, late, absent, justified }