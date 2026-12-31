import 'dart:typed_data';

import 'package:app_flutter/models/patient.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

String buildPatientRecordText(Patient patient) {
  final lines = <String>[
    'Prontuário do paciente',
    'Nome: ${patient.name}',
    'Especialidade: ${patient.specialty}',
  ];

  final birthDate = patient.birthDate;
  if (birthDate != null) {
    lines.add(
      'Data de nascimento: ${birthDate.day.toString().padLeft(2, '0')}/'
      '${birthDate.month.toString().padLeft(2, '0')}/${birthDate.year}',
    );
  }
  if (patient.phone?.isNotEmpty == true) {
    lines.add('Telefone: ${patient.phone}');
  }
  if (patient.email?.isNotEmpty == true) {
    lines.add('E-mail: ${patient.email}');
  }
  if (patient.address?.isNotEmpty == true) {
    lines.add('Endereço: ${patient.address}');
  }

  lines
    ..add('')
    ..add('Anamnese / histórico clínico:')
    ..add(
      patient.notes?.trim().isNotEmpty == true
          ? patient.notes!.trim()
          : 'Nenhuma anamnese registrada.',
    );
  return lines.join('\n');
}

Future<Uint8List> buildPatientRecordPdf(
  Patient patient,
  PdfPageFormat format,
) async {
  final document = pw.Document();
  final lines = buildPatientRecordText(patient).split('\n');

  document.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(48),
      build: (context) => [
        pw.Header(level: 0, child: pw.Text(lines.first)),
        pw.Text(
          lines.skip(1).join('\n'),
          style: const pw.TextStyle(fontSize: 11),
        ),
      ],
    ),
  );

  return document.save();
}
