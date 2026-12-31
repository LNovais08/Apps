import 'package:material_ui/material_ui.dart';

enum ParticipantStatus { active, inactive, pending }

class PilatesParticipant {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String className;
  final String plan;
  final ParticipantStatus status;
  final Color avatarColor;
  final DateTime joinDate;
  final DateTime? lastAttendance;
  final DateTime? birthDate;
  final String? address;
  final String? notes;

  const PilatesParticipant({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.className,
    required this.plan,
    required this.status,
    required this.avatarColor,
    required this.joinDate,
    this.lastAttendance,
    this.birthDate,
    this.address,
    this.notes,
  });

  factory PilatesParticipant.fromJson(Map<String, dynamic> json) {
    if (json case {
      'id': final String id,
      'name': final String name,
      'email': final String email,
      'phone': final String phone,
      'class_name': final String className,
      'plan': final String plan,
      'status': final String status,
      'avatar_color': final int color,
      'join_date': final String joinDate,
    }) {
      final parsedStatus = ParticipantStatus.values.asNameMap()[status];
      if (parsedStatus == null) {
        throw const FormatException('Situação inválida.');
      }
      return PilatesParticipant(
        id: id,
        name: name,
        email: email,
        phone: phone,
        className: className,
        plan: plan,
        status: parsedStatus,
        avatarColor: Color(color),
        joinDate: DateTime.parse(joinDate),
      );
    }
    throw const FormatException('Dados de participante inválidos.');
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'email': email,
    'phone': phone,
    'class_name': className,
    'plan': plan,
    'status': status.name,
    'avatar_color': avatarColor.toARGB32(),
  };

  String get statusLabel {
    switch (status) {
      case ParticipantStatus.active:
        return 'Ativo';
      case ParticipantStatus.inactive:
        return 'Inativo';
      case ParticipantStatus.pending:
        return 'Pendente';
    }
  }

  Color get statusColor {
    switch (status) {
      case ParticipantStatus.active:
        return const Color(0xFF4A9C6A);
      case ParticipantStatus.inactive:
        return Colors.grey;
      case ParticipantStatus.pending:
        return const Color(0xFF9C6A4A);
    }
  }

  String get formattedJoinDate {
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
    return '${joinDate.day} de ${months[joinDate.month - 1]} de ${joinDate.year}';
  }

  String get formattedLastAttendance {
    if (lastAttendance == null) return 'Nunca';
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
    final now = DateTime.now();
    final diff = now.difference(lastAttendance!).inDays;
    if (diff == 0) return 'Hoje';
    if (diff == 1) return 'Ontem';
    if (diff < 7) return '$diff dias atrás';
    return '${lastAttendance!.day} de ${months[lastAttendance!.month - 1]}';
  }

  // Factory para criar participantes mock
  static List<PilatesParticipant> getMockParticipants() {
    return [
      PilatesParticipant(
        id: '1',
        name: 'Ana Paula Ferreira',
        email: 'ana.ferreira@email.com',
        phone: '(11) 98888-1111',
        className: 'Pilates Solo Iniciante',
        plan: 'Mensal 3x/semana',
        status: ParticipantStatus.active,
        avatarColor: const Color(0xFF6A4A9C),
        joinDate: DateTime.now().subtract(const Duration(days: 120)),
        lastAttendance: DateTime.now().subtract(const Duration(days: 1)),
        birthDate: DateTime(1990, 5, 15),
        address: 'Rua das Flores, 123 - São Paulo/SP',
        notes: 'Aluna dedicada, progredindo bem nos exercícios de solo.',
      ),
      PilatesParticipant(
        id: '2',
        name: 'Carlos Eduardo Lima',
        email: 'carlos.lima@email.com',
        phone: '(11) 98888-2222',
        className: 'Pilates Aparelhos Intermediário',
        plan: 'Mensal 2x/semana',
        status: ParticipantStatus.active,
        avatarColor: const Color(0xFF4A9C6A),
        joinDate: DateTime.now().subtract(const Duration(days: 200)),
        lastAttendance: DateTime.now().subtract(const Duration(days: 2)),
        birthDate: DateTime(1985, 8, 22),
        address: 'Av. Paulista, 456 - São Paulo/SP',
        notes: 'Foco em fortalecimento de core e postura.',
      ),
      PilatesParticipant(
        id: '3',
        name: 'Mariana Santos',
        email: 'mariana.santos@email.com',
        phone: '(11) 98888-3333',
        className: 'Pilates Gestante',
        plan: 'Avulso',
        status: ParticipantStatus.pending,
        avatarColor: const Color(0xFF9C6A4A),
        joinDate: DateTime.now().subtract(const Duration(days: 30)),
        lastAttendance: DateTime.now().subtract(const Duration(days: 5)),
        birthDate: DateTime(1992, 12, 10),
        address: 'Rua Augusta, 789 - São Paulo/SP',
        notes: 'Gestante de 6 meses, acompanhamento especializado.',
      ),
      PilatesParticipant(
        id: '4',
        name: 'Roberto Alves',
        email: 'roberto.alves@email.com',
        phone: '(11) 98888-4444',
        className: 'Pilates Reabilitação Lombar',
        plan: 'Trimestral',
        status: ParticipantStatus.active,
        avatarColor: const Color(0xFF4A6A9C),
        joinDate: DateTime.now().subtract(const Duration(days: 90)),
        lastAttendance: DateTime.now().subtract(const Duration(days: 3)),
        birthDate: DateTime(1978, 3, 18),
        address: 'Rua Oscar Freire, 321 - São Paulo/SP',
        notes: 'Recuperação de hérnia de disco L4-L5. Evitar flexão extrema.',
      ),
      PilatesParticipant(
        id: '5',
        name: 'Juliana Costa',
        email: 'juliana.costa@email.com',
        phone: '(11) 98888-5555',
        className: 'Pilates Solo Iniciante',
        plan: 'Mensal 3x/semana',
        status: ParticipantStatus.inactive,
        avatarColor: const Color(0xFF9C4A8A),
        joinDate: DateTime.now().subtract(const Duration(days: 180)),
        lastAttendance: DateTime.now().subtract(const Duration(days: 45)),
        birthDate: DateTime(1995, 11, 30),
        address: 'Alameda Santos, 654 - São Paulo/SP',
        notes: 'Pausa temporária por viagem de trabalho.',
      ),
      PilatesParticipant(
        id: '6',
        name: 'Fernanda Lima',
        email: 'fernanda.lima@email.com',
        phone: '(11) 98888-6666',
        className: 'Pilates Solo Iniciante',
        plan: 'Mensal 2x/semana',
        status: ParticipantStatus.active,
        avatarColor: const Color(0xFF6A9C4A),
        joinDate: DateTime.now().subtract(const Duration(days: 60)),
        lastAttendance: DateTime.now().subtract(const Duration(days: 1)),
        birthDate: DateTime(1988, 7, 25),
        address: 'Rua Haddock Lobo, 987 - São Paulo/SP',
        notes: '',
      ),
      PilatesParticipant(
        id: '7',
        name: 'Pedro Henrique',
        email: 'pedro.henrique@email.com',
        phone: '(11) 98888-7777',
        className: 'Pilates Aparelhos Intermediário',
        plan: 'Mensal 3x/semana',
        status: ParticipantStatus.active,
        avatarColor: const Color(0xFF9C4A6A),
        joinDate: DateTime.now().subtract(const Duration(days: 150)),
        lastAttendance: DateTime.now().subtract(const Duration(days: 2)),
        birthDate: DateTime(1993, 2, 14),
        address: 'Rua Peixoto Gomide, 147 - São Paulo/SP',
        notes: 'Atleta amador, foco em performance.',
      ),
      PilatesParticipant(
        id: '8',
        name: 'Sofia Ribeiro',
        email: 'sofia.ribeiro@email.com',
        phone: '(11) 98888-8888',
        className: 'Pilates Reabilitação Lombar',
        plan: 'Mensal 2x/semana',
        status: ParticipantStatus.active,
        avatarColor: const Color(0xFF4A8A9C),
        joinDate: DateTime.now().subtract(const Duration(days: 45)),
        lastAttendance: DateTime.now().subtract(const Duration(days: 3)),
        birthDate: DateTime(1982, 9, 8),
        address: 'Rua Bela Cintra, 258 - São Paulo/SP',
        notes: 'Pós-operatório de coluna cervical.',
      ),
      PilatesParticipant(
        id: '9',
        name: 'Lucas Martins',
        email: 'lucas.martins@email.com',
        phone: '(11) 98888-9999',
        className: 'Pilates Avançado',
        plan: 'Trimestral',
        status: ParticipantStatus.active,
        avatarColor: const Color(0xFF8A4A9C),
        joinDate: DateTime.now().subtract(const Duration(days: 300)),
        lastAttendance: DateTime.now().subtract(const Duration(days: 1)),
        birthDate: DateTime(1991, 4, 3),
        address: 'Rua Joaquim Eugênio de Lima, 369 - São Paulo/SP',
        notes: 'Praticante avançado, auxilia como monitor eventual.',
      ),
      PilatesParticipant(
        id: '10',
        name: 'Camila Oliveira',
        email: 'camila.oliveira@email.com',
        phone: '(11) 98888-0000',
        className: 'Pilates Gestante',
        plan: 'Mensal 2x/semana',
        status: ParticipantStatus.pending,
        avatarColor: const Color(0xFF9C8A4A),
        joinDate: DateTime.now().subtract(const Duration(days: 15)),
        lastAttendance: null,
        birthDate: DateTime(1994, 1, 20),
        address: 'Rua da Consolação, 741 - São Paulo/SP',
        notes: 'Nova aluna, aguardando liberação médica.',
      ),
    ];
  }
}
