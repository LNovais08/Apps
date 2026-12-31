import 'package:app_flutter/models/pilates_enrollment.dart';

enum PilatesAttendanceStatus { present, absent, late, justified }

extension PilatesAttendanceStatusLabel on PilatesAttendanceStatus {
  String get label => switch (this) {
    PilatesAttendanceStatus.present => 'Presente',
    PilatesAttendanceStatus.absent => 'Ausente',
    PilatesAttendanceStatus.late => 'Atraso',
    PilatesAttendanceStatus.justified => 'Justificada',
  };
}

class PilatesAttendancePerson {
  const PilatesAttendancePerson({
    required this.id,
    required this.kind,
    required this.personId,
    required this.name,
    required this.status,
  });

  final String id;
  final PilatesPersonKind kind;
  final String personId;
  final String name;
  final PilatesAttendanceStatus? status;

  factory PilatesAttendancePerson.fromJson(Map<String, dynamic> json) {
    if (json case {
      'id': final String id,
      'kind': final String kind,
      'person_id': final String personId,
      'reference_name': final String name,
      'status': final Object? rawStatus,
    }) {
      final parsedKind = PilatesPersonKind.values.asNameMap()[kind];
      final status = PilatesAttendanceStatus.values.asNameMap()[rawStatus];
      if (parsedKind != null && (rawStatus == null || status != null)) {
        return PilatesAttendancePerson(
          id: id,
          kind: parsedKind,
          personId: personId,
          name: name,
          status: status,
        );
      }
    }
    throw const FormatException('Dados de frequência inválidos.');
  }
}

class PilatesLesson {
  const PilatesLesson({
    required this.id,
    required this.classId,
    required this.className,
    required this.archived,
    required this.date,
    required this.time,
    required this.offsetMinutes,
    required this.people,
  });

  final String id;
  final String classId;
  final String className;
  final bool archived;
  final String date;
  final String? time;
  final int offsetMinutes;
  final List<PilatesAttendancePerson> people;

  int get present => people
      .where(
        (p) =>
            p.status == PilatesAttendanceStatus.present ||
            p.status == PilatesAttendanceStatus.late,
      )
      .length;
  int get absent => people
      .where(
        (p) =>
            p.status == PilatesAttendanceStatus.absent ||
            p.status == PilatesAttendanceStatus.justified,
      )
      .length;
  int get late =>
      people.where((p) => p.status == PilatesAttendanceStatus.late).length;
  int get justified =>
      people.where((p) => p.status == PilatesAttendanceStatus.justified).length;
  int get pending => people.where((p) => p.status == null).length;

  factory PilatesLesson.fromJson(Map<String, dynamic> json) {
    if (json case {
      'id': final String id,
      'class_id': final String classId,
      'class_name': final String className,
      'archived': final bool archived,
      'lesson_date': final String date,
      'lesson_time': final String? time,
      'utc_offset_minutes': final int offsetMinutes,
      'people': final List<dynamic> people,
    }) {
      return PilatesLesson(
        id: id,
        classId: classId,
        className: className,
        archived: archived,
        date: date,
        time: time,
        offsetMinutes: offsetMinutes,
        people: people.map((item) {
          if (item is! Map<String, dynamic>) {
            throw const FormatException('Dados de frequência inválidos.');
          }
          return PilatesAttendancePerson.fromJson(item);
        }).toList(),
      );
    }
    throw const FormatException('Dados de aula inválidos.');
  }
}

class PilatesAttendanceHistory {
  const PilatesAttendanceHistory({
    required this.lessonId,
    required this.className,
    required this.date,
    required this.time,
    required this.person,
  });

  final String lessonId;
  final String className;
  final String date;
  final String? time;
  final PilatesAttendancePerson person;

  factory PilatesAttendanceHistory.fromJson(Map<String, dynamic> json) {
    if (json case {
      'lesson_id': final String lessonId,
      'class_name': final String className,
      'lesson_date': final String date,
      'lesson_time': final String? time,
    }) {
      return PilatesAttendanceHistory(
        lessonId: lessonId,
        className: className,
        date: date,
        time: time,
        person: PilatesAttendancePerson.fromJson(json),
      );
    }

    throw const FormatException('Histórico de frequência inválido.');
  }
}

class PilatesAttendanceChange {
  const PilatesAttendanceChange({
    required this.status,
    required this.recordedAt,
  });

  final PilatesAttendanceStatus status;
  final DateTime recordedAt;

  factory PilatesAttendanceChange.fromJson(Map<String, dynamic> json) {
    if (json case {
      'status': final String rawStatus,
      'recorded_at': final String recordedAt,
    }) {
      final status = PilatesAttendanceStatus.values.asNameMap()[rawStatus];
      final timestamp = DateTime.tryParse(recordedAt);
      if (status != null && timestamp != null && timestamp.isUtc) {
        return PilatesAttendanceChange(status: status, recordedAt: timestamp);
      }
    }
    throw const FormatException('Histórico de alterações inválido.');
  }
}
