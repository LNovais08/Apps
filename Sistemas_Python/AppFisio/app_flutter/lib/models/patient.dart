import 'package:material_ui/material_ui.dart';

class Patient {
  final String id;
  final String name;
  final String specialty;
  final DateTime lastSession;
  final Color avatarColor;
  final String? phone;
  final String? email;
  final DateTime? birthDate;
  final String? address;
  final String? notes;

  const Patient({
    required this.id,
    required this.name,
    required this.specialty,
    required this.lastSession,
    required this.avatarColor,
    this.phone,
    this.email,
    this.birthDate,
    this.address,
    this.notes,
  });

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
          notes == other.notes;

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
      );

  @override
  String toString() => 'Patient(id: $id, name: $name, specialty: $specialty)';
}