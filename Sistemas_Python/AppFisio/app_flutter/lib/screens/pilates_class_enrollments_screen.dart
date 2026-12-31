import 'package:app_flutter/models/pilates_class.dart';
import 'package:app_flutter/models/pilates_enrollment.dart';
import 'package:app_flutter/services/api_client.dart';
import 'package:app_flutter/widgets/form_submission.dart';
import 'package:material_ui/material_ui.dart';

class PilatesClassEnrollmentsScreen extends StatefulWidget {
  const PilatesClassEnrollmentsScreen({super.key, required this.classId});

  final String classId;

  @override
  State<PilatesClassEnrollmentsScreen> createState() =>
      _PilatesClassEnrollmentsScreenState();
}

class _PilatesClassEnrollmentsScreenState
    extends State<PilatesClassEnrollmentsScreen> {
  PilatesClass? _group;
  List<PilatesEnrollment> _enrollments = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final group = await ApiClient.instance.getPilatesClass(widget.classId);
      final enrollments = await ApiClient.instance.listPilatesEnrollments(
        widget.classId,
      );
      if (!mounted) return;
      setState(() {
        _group = group;
        _enrollments = enrollments;
        _loading = false;
      });
    } on SessionExpiredException {
      if (mounted) returnToLogin(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _addPerson() async {
    setState(() => _busy = true);
    try {
      final participants = await ApiClient.instance.listPilatesParticipants();
      final patients = await ApiClient.instance.listPatients();
      if (!mounted) return;
      final options =
          <({PilatesPersonKind kind, String id, String name})>[
                for (final participant in participants)
                  (
                    kind: PilatesPersonKind.participant,
                    id: participant.id,
                    name: participant.name,
                  ),
                for (final patient in patients)
                  (
                    kind: PilatesPersonKind.patient,
                    id: patient.id,
                    name: patient.name,
                  ),
              ]
              .where(
                (person) => !_enrollments.any(
                  (entry) =>
                      entry.kind == person.kind && entry.personId == person.id,
                ),
              )
              .toList();
      final selected =
          await showDialog<({PilatesPersonKind kind, String id, String name})>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Inscrever pessoa'),
              content: SizedBox(
                width: double.maxFinite,
                child: options.isEmpty
                    ? const Text('Nenhuma pessoa disponível para inscrição.')
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final person in options)
                              ListTile(
                                title: Text(person.name),
                                subtitle: Text(
                                  person.kind == PilatesPersonKind.patient
                                      ? 'Paciente de fisioterapia'
                                      : 'Participante de Pilates',
                                ),
                                onTap: () => Navigator.pop(context, person),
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
              ],
            ),
          );
      if (!mounted || selected == null) return;
      final status = await ApiClient.instance.enrollPilatesPerson(
        widget.classId,
        selected.kind,
        selected.id,
      );
      if (!mounted) return;
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                status == PilatesEnrollmentStatus.waiting
                    ? 'Pessoa adicionada à lista de espera.'
                    : 'Inscrição confirmada.',
              ),
            ),
          );
      }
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

  Future<void> _remove(PilatesEnrollment entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover inscrição?'),
        content: Text(
          'Remover ${entry.name} desta turma? Uma vaga liberada será preenchida pela lista de espera.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _busy = true);
    try {
      await ApiClient.instance.removePilatesEnrollment(
        widget.classId,
        entry.kind,
        entry.personId,
      );
      if (mounted) await _load();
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
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final canEnroll =
        group != null && !group.archived && !_loading && _error == null;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F0F7),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFBFF),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 60,
        leadingWidth: 56,
        leading: const BackButton(),
        titleSpacing: 2,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'INSCRIÇÕES DA TURMA',
              style: TextStyle(
                color: primary,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
            Text(
              group?.name ?? 'Inscrições',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF17131A),
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFE2D8E9)),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    TextButton(
                      onPressed: _load,
                      child: const Text('Tentar novamente'),
                    ),
                  ],
                ),
              ),
            )
          : group == null
          ? const SizedBox.shrink()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                  children: [
                    _AvailabilityCard(group: group),
                    if (group.archived)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text(
                          'Turma arquivada: inscrições não podem ser alteradas.',
                        ),
                      ),
                    for (final status in PilatesEnrollmentStatus.values) ...[
                      const SizedBox(height: 20),
                      _EnrollmentSection(
                        status: status,
                        entries: _enrollments
                            .where((entry) => entry.status == status)
                            .toList(),
                        canRemove: !group.archived && !_busy,
                        archived: group.archived,
                        onRemove: _remove,
                      ),
                    ],
                  ],
                ),
              ),
            ),
      bottomNavigationBar: canEnroll
          ? Container(
              decoration: const BoxDecoration(
                color: Color(0xFFFFFBFF),
                border: Border(top: BorderSide(color: Color(0xFFE2D8E9))),
              ),
              child: SafeArea(
                top: false,
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _busy ? null : _addPerson,
                          icon: const Icon(Icons.person_add_alt_1, size: 18),
                          label: const Text('Inscrever'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

class _AvailabilityCard extends StatelessWidget {
  const _AvailabilityCard({required this.group});

  final PilatesClass group;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final available = (group.capacity - group.participantCount).clamp(
      0,
      group.capacity,
    );
    final isAvailable = !group.archived && available > 0;
    final badgeColor = group.archived
        ? const Color(0xFF5F5960)
        : isAvailable
        ? const Color(0xFF147022)
        : const Color(0xFFA42D36);
    final badgeBackground = group.archived
        ? const Color(0xFFE5E1E6)
        : isAvailable
        ? const Color(0xFFE0F1E0)
        : const Color(0xFFFCE6E8);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEDE5F4),
        border: Border.all(color: const Color(0xFFDFD0E8)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Vagas disponíveis',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBackground,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 6, color: badgeColor),
                    const SizedBox(width: 4),
                    Text(
                      group.archived
                          ? 'Arquivada'
                          : isAvailable
                          ? 'Disponível'
                          : 'Indisponível',
                      style: TextStyle(
                        color: badgeColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Semantics(
            label: 'Vagas disponíveis: $available de ${group.capacity}',
            child: ExcludeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '$available',
                    style: TextStyle(
                      fontSize: 32,
                      height: 1,
                      color: primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'de ${group.capacity}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 5),
          if (group.capacity <= 20)
            Row(
              children: [
                for (var index = 0; index < group.capacity; index++) ...[
                  if (index > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: index < available
                            ? primary
                            : const Color(0xFFD1BEDC),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ],
              ],
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 4,
                value: available / group.capacity,
                color: primary,
                backgroundColor: const Color(0xFFD1BEDC),
              ),
            ),
        ],
      ),
    );
  }
}

class _EnrollmentSection extends StatelessWidget {
  const _EnrollmentSection({
    required this.status,
    required this.entries,
    required this.canRemove,
    required this.archived,
    required this.onRemove,
  });

  final PilatesEnrollmentStatus status;
  final List<PilatesEnrollment> entries;
  final bool canRemove;
  final bool archived;
  final ValueChanged<PilatesEnrollment> onRemove;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final waiting = status == PilatesEnrollmentStatus.waiting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                waiting ? 'Lista de espera' : 'Inscrições confirmadas',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Container(
              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFEBDEF2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${entries.length}',
                style: TextStyle(
                  color: primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: const Color(0xFFF9F5FA),
              border: Border.all(color: const Color(0xFFE0D4E7)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                _EnrollmentIcon(
                  icon: waiting ? Icons.access_time : Icons.person_outline,
                  color: primary,
                ),
                const SizedBox(height: 10),
                Text(
                  waiting
                      ? 'Nenhuma pessoa na lista de espera.'
                      : 'Nenhuma inscrição confirmada.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          )
        else
          for (var index = 0; index < entries.length; index++)
            Padding(
              padding: EdgeInsets.only(
                bottom: index == entries.length - 1 ? 0 : 8,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBFF),
                  border: Border.all(color: const Color(0xFFE0D4E7)),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    _EnrollmentIcon(icon: Icons.person_outline, color: primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entries[index].name,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            entries[index].kind == PilatesPersonKind.patient
                                ? 'Paciente de fisioterapia'
                                : 'Participante de Pilates',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xFF514858),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!archived)
                      IconButton(
                        tooltip: 'Remover inscrição',
                        onPressed: canRemove
                            ? () => onRemove(entries[index])
                            : null,
                        iconSize: 32,
                        style: IconButton.styleFrom(
                          foregroundColor: const Color(0xFF211628),
                          padding: const EdgeInsets.all(8),
                        ),
                        icon: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF9F5FA),
                            border: Border.all(color: const Color(0xFFE0D4E7)),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Center(
                            child: Icon(Icons.person_remove_outlined, size: 18),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _EnrollmentIcon extends StatelessWidget {
  const _EnrollmentIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: const Color(0xFFEDE2F4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 18, color: color),
    );
  }
}
