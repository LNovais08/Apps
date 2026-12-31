import 'package:material_ui/material_ui.dart';
import 'package:app_flutter/models/pilates_enrollment.dart';

class PilatesClass {
  final String id;
  final String name;
  final String schedule;
  final String instructor;
  final int capacity;
  final Color color;
  final bool archived;
  final int participantCount;
  final int waitingCount;
  final PilatesEnrollmentStatus? enrollmentStatus;

  const PilatesClass({
    required this.id,
    required this.name,
    required this.schedule,
    required this.instructor,
    required this.capacity,
    required this.color,
    this.archived = false,
    this.participantCount = 0,
    this.waitingCount = 0,
    this.enrollmentStatus,
  });

  factory PilatesClass.fromJson(Map<String, dynamic> json) {
    if (json case {
      'id': final String id,
      'name': final String name,
      'schedule': final String schedule,
      'instructor': final String instructor,
      'capacity': final int capacity,
      'color': final int color,
      'archived': final bool archived,
      'participant_count': final int participantCount,
      'waiting_count': final int waitingCount,
    }) {
      final rawStatus = json['enrollment_status'];
      final enrollmentStatus = rawStatus == null
          ? null
          : PilatesEnrollmentStatus.values.asNameMap()[rawStatus];
      if (rawStatus != null && enrollmentStatus == null) {
        throw const FormatException('Situação de inscrição inválida.');
      }
      return PilatesClass(
        id: id,
        name: name,
        schedule: schedule,
        instructor: instructor,
        capacity: capacity,
        color: Color(color),
        archived: archived,
        participantCount: participantCount,
        waitingCount: waitingCount,
        enrollmentStatus: enrollmentStatus,
      );
    }
    throw const FormatException('Dados de turma inválidos.');
  }

  Map<String, Object> toJson() => {
    'name': name,
    'schedule': schedule,
    'instructor': instructor,
    'capacity': capacity,
    'color': color.toARGB32(),
  };
}
