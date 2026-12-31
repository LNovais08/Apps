import 'package:material_ui/material_ui.dart';

class Patient {
  final String id;
  final String name;
  final String specialty;
  final DateTime? lastSession;
  final Color avatarColor;
  final String? phone;
  final String? email;
  final DateTime? birthDate;
  final String? address;
  final String? notes;
  final bool archived;

  const Patient({
    required this.id,
    required this.name,
    required this.specialty,
    this.lastSession,
    required this.avatarColor,
    this.phone,
    this.email,
    this.birthDate,
    this.address,
    this.notes,
    this.archived = false,
  });

  factory Patient.fromJson(Map<String, dynamic> json) {
    if (json case {
      'id': final String id,
      'name': final String name,
      'specialty': final String specialty,
      'avatar_color': final int avatarColor,
    }) {
      final birthDate = json['birth_date'];
      final lastSession = json['last_session'];
      return Patient(
        id: id,
        name: name,
        specialty: specialty,
        avatarColor: Color(avatarColor),
        phone: json['phone'] as String?,
        email: json['email'] as String?,
        birthDate: birthDate is String ? DateTime.parse(birthDate) : null,
        address: json['address'] as String?,
        notes: json['notes'] as String?,
        lastSession: lastSession is String ? DateTime.parse(lastSession) : null,
        archived: json['archived'] == true,
      );
    }
    throw const FormatException('Dados de paciente inválidos.');
  }

  /// Campos persistidos pela API; textos vazios são enviados como nulos.
  Map<String, Object?> toJson() {
    String? optional(String? value) =>
        value == null || value.trim().isEmpty ? null : value.trim();
    final date = birthDate;

    return {
      'name': name,
      'specialty': specialty,
      'phone': optional(phone),
      'email': optional(email),
      'birth_date': date == null
          ? null
          : '${date.year.toString().padLeft(4, '0')}-'
                '${date.month.toString().padLeft(2, '0')}-'
                '${date.day.toString().padLeft(2, '0')}',
      'address': optional(address),
      'notes': optional(notes),
      'avatar_color': avatarColor.toARGB32(),
    };
  }

  /// Somente os campos que diferem de [original], para preservar os demais.
  Map<String, Object?> changesFrom(Patient original) {
    final previous = original.toJson();
    return {
      for (final entry in toJson().entries)
        if (entry.value != previous[entry.key]) entry.key: entry.value,
    };
  }

  Patient copyWith({
    String? id,
    String? name,
    String? specialty,
    DateTime? lastSession,
    Color? avatarColor,
    String? phone,
    String? email,
    DateTime? birthDate,
    String? address,
    String? notes,
    bool? archived,
  }) {
    return Patient(
      id: id ?? this.id,
      name: name ?? this.name,
      specialty: specialty ?? this.specialty,
      lastSession: lastSession ?? this.lastSession,
      avatarColor: avatarColor ?? this.avatarColor,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      birthDate: birthDate ?? this.birthDate,
      address: address ?? this.address,
      notes: notes ?? this.notes,
      archived: archived ?? this.archived,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Patient &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          specialty == other.specialty &&
          lastSession == other.lastSession &&
          avatarColor == other.avatarColor &&
          phone == other.phone &&
          email == other.email &&
          birthDate == other.birthDate &&
          address == other.address &&
          notes == other.notes &&
          archived == other.archived;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    specialty,
    lastSession,
    avatarColor,
    phone,
    email,
    birthDate,
    address,
    notes,
    archived,
  );

  @override
  String toString() => 'Patient(id: $id, name: $name, specialty: $specialty)';
}
