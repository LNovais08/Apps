import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/models/patient.dart';
import 'package:app_flutter/screens/new_session_screen.dart';
import 'package:app_flutter/screens/patient_detail_screen.dart';
import 'package:app_flutter/widgets/patient_card.dart';
import 'package:app_flutter/widgets/custom_text_field.dart';
import 'package:app_flutter/utils/validators.dart';
import 'package:app_flutter/models/session.dart';

enum _PatientSheetAction { edit, startSession }

class PatientsScreen extends StatefulWidget {
  final ValueChanged<Session> onSessionCreated;

  const PatientsScreen({super.key, required this.onSessionCreated});

  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedFilter = 'Todos';

  final List<Patient> _allPatients = [
    Patient(
      id: '1',
      name: 'Ana Silva',
      specialty: 'Fisioterapia Ortopédica',
      lastSession: DateTime.now().subtract(const Duration(days: 2)),
      avatarColor: const Color(0xFF6A4A9C),
      phone: '(11) 99999-1111',
      email: 'ana.silva@email.com',
      birthDate: DateTime(1985, 5, 15),
    ),
    Patient(
      id: '2',
      name: 'Carlos Santos',
      specialty: 'Fisioterapia Neurológica',
      lastSession: DateTime.now().subtract(const Duration(days: 5)),
      avatarColor: const Color(0xFF4A9C6A),
      phone: '(11) 99999-2222',
      email: 'carlos.santos@email.com',
      birthDate: DateTime(1978, 11, 22),
    ),
    Patient(
      id: '3',
      name: 'Maria Oliveira',
      specialty: 'Fisioterapia Respiratória',
      lastSession: DateTime.now().subtract(const Duration(days: 1)),
      avatarColor: const Color(0xFF9C6A4A),
      phone: '(11) 99999-3333',
      email: 'maria.oliveira@email.com',
      birthDate: DateTime(1992, 3, 8),
    ),
    Patient(
      id: '4',
      name: 'João Pereira',
      specialty: 'Fisioterapia Esportiva',
      lastSession: DateTime.now().subtract(const Duration(days: 10)),
      avatarColor: const Color(0xFF4A6A9C),
      phone: '(11) 99999-4444',
      email: 'joao.pereira@email.com',
      birthDate: DateTime(1990, 7, 30),
    ),
    Patient(
      id: '5',
      name: 'Fernanda Costa',
      specialty: 'Fisioterapia Pélvica',
      lastSession: DateTime.now().subtract(const Duration(days: 3)),
      avatarColor: const Color(0xFF9C4A8A),
      phone: '(11) 99999-5555',
      email: 'fernanda.costa@email.com',
      birthDate: DateTime(1988, 9, 12),
    ),
    Patient(
      id: '6',
      name: 'Roberto Lima',
      specialty: 'Fisioterapia Ortopédica',
      lastSession: DateTime.now().subtract(const Duration(days: 7)),
      avatarColor: const Color(0xFF6A4A9C),
      phone: '(11) 99999-6666',
      email: 'roberto.lima@email.com',
      birthDate: DateTime(1975, 12, 3),
    ),
    Patient(
      id: '7',
      name: 'Patrícia Alves',
      specialty: 'Fisioterapia Neurológica',
      lastSession: DateTime.now().subtract(const Duration(days: 14)),
      avatarColor: const Color(0xFF4A9C6A),
      phone: '(11) 99999-7777',
      email: 'patricia.alves@email.com',
      birthDate: DateTime(1995, 1, 18),
    ),
    Patient(
      id: '8',
      name: 'Ricardo Mendes',
      specialty: 'Fisioterapia Respiratória',
      lastSession: DateTime.now().subtract(const Duration(days: 4)),
      avatarColor: const Color(0xFF9C6A4A),
      phone: '(11) 99999-8888',
      email: 'ricardo.mendes@email.com',
      birthDate: DateTime(1982, 6, 25),
    ),
  ];

  List<Patient> get _filteredPatients {
    var filtered = _allPatients;

    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where(
            (p) =>
                p.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                p.specialty.toLowerCase().contains(_searchQuery.toLowerCase()),
          )
          .toList();
    }

    if (_selectedFilter != 'Todos') {
      filtered = filtered
          .where((p) => p.specialty.contains(_selectedFilter))
          .toList();
    }

    return filtered;
  }

  List<String> get _specialties {
    final specialties = _allPatients.map((p) => p.specialty).toSet().toList();
    specialties.sort();
    return ['Todos', ...specialties];
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showAddPatientSheet() async {
    final patient = await showModalBottomSheet<Patient>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AddPatientBottomSheet(
        specialties: _specialties.where((item) => item != 'Todos').toList(),
      ),
    );
    if (patient == null || !mounted) return;

    setState(() {
      _allPatients.insert(0, patient);
      _selectedFilter = 'Todos';
      _searchQuery = '';
      _searchController.clear();
    });
  }

  Future<void> _editPatient(Patient patient) async {
    final updatedPatient = await showModalBottomSheet<Patient>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AddPatientBottomSheet(
        specialties: _specialties.where((item) => item != 'Todos').toList(),
        patient: patient,
      ),
    );
    if (updatedPatient == null || !mounted) return;

    final index = _allPatients.indexWhere((item) => item.id == patient.id);
    if (index == -1) {
      throw StateError('Paciente não encontrado para edição.');
    }

    setState(() => _allPatients[index] = updatedPatient);
  }

  void _updatePatient(Patient updatedPatient) {
    final index = _allPatients.indexWhere(
      (patient) => patient.id == updatedPatient.id,
    );
    if (index == -1) {
      throw StateError('Paciente não encontrado para atualização.');
    }

    setState(() => _allPatients[index] = updatedPatient);
  }

  void _deletePatient(Patient patient) {
    final index = _allPatients.indexWhere((item) => item.id == patient.id);
    if (index == -1) {
      throw StateError('Paciente não encontrado para exclusão.');
    }

    setState(() {
      _allPatients.removeAt(index);
      _selectedFilter = 'Todos';
      _searchQuery = '';
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Pacientes',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.add, color: primaryColor, size: 28),
                        tooltip: 'Novo paciente',
                        onPressed: _showAddPatientSheet,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Busca
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Buscar paciente...',
                      prefixIcon: Icon(
                        Icons.search,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: Icon(
                                Icons.clear,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                    onChanged: (value) => setState(() => _searchQuery = value),
                  ),
                  const SizedBox(height: 12),

                  // Filtros
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _specialties.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final specialty = _specialties[index];
                        final isSelected = _selectedFilter == specialty;
                        return FilterChip(
                          label: Text(specialty),
                          selected: isSelected,
                          onSelected: (_) =>
                              setState(() => _selectedFilter = specialty),
                          selectedColor: primaryColor.withValues(alpha: 0.15),
                          checkmarkColor: primaryColor,
                          labelStyle: TextStyle(
                            color: isSelected
                                ? primaryColor
                                : theme.colorScheme.onSurface.withValues(
                                    alpha: 0.7,
                                  ),
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                          side: BorderSide(
                            color: isSelected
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

            // Lista de pacientes
            Expanded(
              child: _filteredPatients.isEmpty
                  ? _EmptyPatientsState(
                      hasSearch: _searchQuery.isNotEmpty,
                      onClearSearch: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _filteredPatients.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final patient = _filteredPatients[index];
                        return PatientCard(
                          patient: patient,
                          onTap: () async {
                            await _showPatientBottomSheet(context, patient);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPatientBottomSheet(
    BuildContext screenContext,
    Patient patient,
  ) async {
    final theme = Theme.of(screenContext);
    final primaryColor = theme.colorScheme.primary;

    final action = await showModalBottomSheet<_PatientSheetAction>(
      context: screenContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Handle
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: patient.avatarColor.withValues(
                        alpha: 0.1,
                      ),
                      child: Text(
                        patient.name.isNotEmpty
                            ? patient.name[0].toUpperCase()
                            : '?',
                        style: TextStyle(
                          color: patient.avatarColor,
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
                            patient.name,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            patient.specialty,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.edit, color: primaryColor),
                      tooltip: 'Editar paciente',
                      onPressed: () =>
                          Navigator.pop(context, _PatientSheetAction.edit),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Conteúdo
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _InfoRow(
                        icon: Icons.phone,
                        label: 'Telefone',
                        value: patient.phone ?? 'Não informado',
                      ),
                      _InfoRow(
                        icon: Icons.email,
                        label: 'E-mail',
                        value: patient.email ?? 'Não informado',
                      ),
                      if (patient.birthDate != null)
                        _InfoRow(
                          icon: Icons.cake,
                          label: 'Data de nascimento',
                          value:
                              '${patient.birthDate!.day.toString().padLeft(2, '0')}/${patient.birthDate!.month.toString().padLeft(2, '0')}/${patient.birthDate!.year}',
                        ),
                      if (patient.address != null &&
                          patient.address!.isNotEmpty)
                        _InfoRow(
                          icon: Icons.location_on,
                          label: 'Endereço',
                          value: patient.address!,
                        ),
                      const SizedBox(height: 24),
                      Text(
                        'Últimas sessões',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Placeholder para sessões
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: theme.scaffoldBackgroundColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(
                            'Histórico de sessões será carregado aqui',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Actions
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute(
                            builder: (_) => PatientDetailScreen(
                              patient: patient,
                              onPatientUpdated: _updatePatient,
                              onPatientDeleted: _deletePatient,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.info_outline),
                      label: const Text('Ver Detalhes do Paciente'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(context);
                              Navigator.of(context, rootNavigator: true).push(
                                MaterialPageRoute(
                                  builder: (_) => NewSessionScreen(
                                    preSelectedPatient: patient,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.add),
                            label: const Text('Nova Sessão'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(
                                context,
                                _PatientSheetAction.startSession,
                              );
                            },
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Iniciar Sessão'),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted) return;
    if (action == _PatientSheetAction.edit) {
      await _editPatient(patient);
    } else if (action == _PatientSheetAction.startSession) {
      await _startPatientSession(patient);
    }
  }

  Future<void> _startPatientSession(Patient patient) async {
    final session = await Navigator.of(context).push<Session>(
      MaterialPageRoute(
        builder: (_) => NewSessionScreen(
          preSelectedPatient: patient,
          startImmediately: true,
        ),
      ),
    );
    if (!mounted || session == null) return;
    widget.onSessionCreated(session);
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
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
  }
}

class _EmptyPatientsState extends StatelessWidget {
  final bool hasSearch;
  final VoidCallback? onClearSearch;

  const _EmptyPatientsState({this.hasSearch = false, this.onClearSearch});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasSearch ? Icons.search_off : Icons.people_outline,
                size: 48,
                color: primaryColor,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              hasSearch
                  ? 'Nenhum paciente encontrado'
                  : 'Nenhum paciente cadastrado',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              hasSearch
                  ? 'Tente alterar os termos da busca ou limpe os filtros'
                  : 'Toque no + para adicionar o primeiro paciente',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
              textAlign: TextAlign.center,
            ),
            if (hasSearch && onClearSearch != null) ...[
              const SizedBox(height: 24),
              TextButton.icon(
                onPressed: onClearSearch,
                icon: Icon(Icons.clear, color: primaryColor),
                label: Text(
                  'Limpar busca',
                  style: TextStyle(
                    color: primaryColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AddPatientBottomSheet extends StatefulWidget {
  final List<String> specialties;
  final Patient? patient;

  const _AddPatientBottomSheet({required this.specialties, this.patient});

  @override
  State<_AddPatientBottomSheet> createState() => _AddPatientBottomSheetState();
}

class _AddPatientBottomSheetState extends State<_AddPatientBottomSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  late String _selectedSpecialty;
  DateTime? _birthDate;

  @override
  void initState() {
    super.initState();
    final patient = widget.patient;
    _nameController.text = patient?.name ?? '';
    _phoneController.text = patient?.phone ?? '';
    _emailController.text = patient?.email ?? '';
    _selectedSpecialty = patient?.specialty ?? widget.specialties.first;
    _birthDate = patient?.birthDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.patient == null ? 'Novo paciente' : 'Editar paciente',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              CustomTextField(
                controller: _nameController,
                label: 'Nome completo',
                hintText: 'Ex.: Ana Paula Ferreira',
                prefixIcon: const Icon(Icons.person_outline),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Informe o nome'
                    : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _selectedSpecialty,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Especialidade'),
                items: widget.specialties
                    .map(
                      (specialty) => DropdownMenuItem(
                        value: specialty,
                        child: Text(specialty),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedSpecialty = value);
                  }
                },
              ),
              const SizedBox(height: 16),
              CustomTextField(
                controller: _phoneController,
                label: 'Telefone (opcional)',
                hintText: '(11) 99999-9999',
                keyboardType: TextInputType.phone,
                prefixIcon: const Icon(Icons.phone_outlined),
              ),
              const SizedBox(height: 16),
              CustomTextField(
                controller: _emailController,
                label: 'E-mail (opcional)',
                hintText: 'paciente@email.com',
                keyboardType: TextInputType.emailAddress,
                prefixIcon: const Icon(Icons.email_outlined),
                validator: (value) {
                  if (value == null ||
                      value.trim().isEmpty ||
                      isValidEmail(value)) {
                    return null;
                  }
                  return 'E-mail inválido';
                },
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _selectBirthDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  _birthDate == null
                      ? 'Data de nascimento (opcional)'
                      : 'Nascimento: ${_formatDate(_birthDate!)}',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryColor,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
              if (_birthDate != null)
                TextButton(
                  onPressed: () => setState(() => _birthDate = null),
                  child: const Text('Remover data de nascimento'),
                ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _savePatient,
                icon: Icon(
                  widget.patient == null
                      ? Icons.person_add_alt_1
                      : Icons.save_outlined,
                ),
                label: Text(
                  widget.patient == null
                      ? 'Salvar paciente'
                      : 'Salvar alterações',
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _selectBirthDate() async {
    final now = DateTime.now();
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? now,
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (selectedDate != null) {
      setState(() => _birthDate = selectedDate);
    }
  }

  void _savePatient() {
    if (!_formKey.currentState!.validate()) return;

    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();
    final existingPatient = widget.patient;
    Navigator.of(context).pop(
      Patient(
        id:
            existingPatient?.id ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        name: _nameController.text.trim(),
        specialty: _selectedSpecialty,
        lastSession: existingPatient?.lastSession,
        avatarColor:
            existingPatient?.avatarColor ??
            Theme.of(context).colorScheme.primary,
        phone: phone.isEmpty ? null : phone,
        email: email.isEmpty ? null : email,
        birthDate: _birthDate,
        address: existingPatient?.address,
        notes: existingPatient?.notes,
      ),
    );
  }

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/'
      '${date.year}';
}
