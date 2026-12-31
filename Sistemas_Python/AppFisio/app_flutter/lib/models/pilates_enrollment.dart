enum PilatesPersonKind { participant, patient }

enum PilatesEnrollmentStatus { confirmed, waiting }

class PilatesEnrollment {
  const PilatesEnrollment({
    required this.kind,
    required this.personId,
    required this.name,
    required this.status,
  });

  final PilatesPersonKind kind;
  final String personId;
  final String name;
  final PilatesEnrollmentStatus status;

  factory PilatesEnrollment.fromJson(Map<String, dynamic> json) {
    if (json case {
      'kind': final String kind,
      'person_id': final String personId,
      'name': final String name,
      'status': final String status,
    }) {
      final parsedKind = PilatesPersonKind.values.asNameMap()[kind];
      final parsedStatus = PilatesEnrollmentStatus.values.asNameMap()[status];
      if (parsedKind != null && parsedStatus != null) {
        return PilatesEnrollment(
          kind: parsedKind,
          personId: personId,
          name: name,
          status: parsedStatus,
        );
      }
    }
    throw const FormatException('Dados de inscrição inválidos.');
  }
}
