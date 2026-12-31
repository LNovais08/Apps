import 'package:material_ui/material_ui.dart';

import 'patient.dart';

enum SessionType {
  evaluation('Avaliação', Color(0xFF6A4A9C)),
  reevaluation('Reavaliação', Color(0xFF9C6A4A)),
  treatment('Tratamento', Color(0xFF4A9C6A)),
  followUp('Acompanhamento', Color(0xFF4A6A9C));

  const SessionType(this.label, this.color);
  final String label;
  final Color color;
}

enum SessionStatus {
  scheduled('Agendada', Color(0xFF6A4A9C)),
  inProgress('Em andamento', Color(0xFF4A9C6A)),
  completed('Concluída', Color(0xFF9C6A4A)),
  cancelled('Cancelada', Color(0xFFE53E3E)),
  noShow('Faltou', Color(0xFFE53E3E));

  const SessionStatus(this.label, this.color);
  final String label;
  final Color color;
}

class Session {
  final String id;
  final Patient patient;
  final DateTime startTime;
  final DateTime endTime;
  final SessionType type;
  final SessionStatus status;
  final String room;
  final String? notes;
  final String? therapistId;

  const Session({
    required this.id,
    required this.patient,
    required this.startTime,
    required this.endTime,
    required this.type,
    required this.status,
    required this.room,
    this.notes,
    this.therapistId,
  });

  factory Session.fromJson(Map<String, dynamic> json) {
    if (json case {
      'id': final String id,
      'patient': final Map<String, dynamic> patient,
      'start_time': final String startTime,
      'end_time': final String endTime,
      'type': final String type,
      'status': final String status,
    }) {
      return Session(
        id: id,
        patient: Patient.fromJson(patient),
        startTime: DateTime.parse(startTime),
        endTime: DateTime.parse(endTime),
        type: SessionType.values.asNameMap()[type] ?? _invalid(),
        status: SessionStatus.values.asNameMap()[status] ?? _invalid(),
        room: json['room'] as String? ?? '',
        notes: json['notes'] as String?,
      );
    }
    _invalid();
  }

  static Never _invalid() =>
      throw const FormatException('Dados de sessão inválidos.');

  /// Campos editáveis; o paciente é definido somente na criação.
  Map<String, Object?> toJson() => {
    'start_time': startTime.toIso8601String(),
    'end_time': endTime.toIso8601String(),
    'type': type.name,
    'status': status.name,
    'room': room,
    'notes': notes,
  };

  Duration get duration => endTime.difference(startTime);

  String get timeRange {
    final start =
        '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
    final end =
        '${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}';
    return '$start - $end';
  }

  Session copyWith({
    String? id,
    Patient? patient,
    DateTime? startTime,
    DateTime? endTime,
    SessionType? type,
    SessionStatus? status,
    String? room,
    String? notes,
    String? therapistId,
  }) {
    return Session(
      id: id ?? this.id,
      patient: patient ?? this.patient,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      type: type ?? this.type,
      status: status ?? this.status,
      room: room ?? this.room,
      notes: notes ?? this.notes,
      therapistId: therapistId ?? this.therapistId,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Session &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          patient == other.patient &&
          startTime == other.startTime &&
          endTime == other.endTime &&
          type == other.type &&
          status == other.status &&
          room == other.room &&
          notes == other.notes &&
          therapistId == other.therapistId;

  @override
  int get hashCode => Object.hash(
    id,
    patient,
    startTime,
    endTime,
    type,
    status,
    room,
    notes,
    therapistId,
  );

  @override
  String toString() =>
      'Session(id: $id, patient: ${patient.name}, time: $timeRange)';
}
