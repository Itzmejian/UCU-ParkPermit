import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../core/date_format.dart';
import '../core/office_info.dart';
import '../models/application_draft.dart';
import '../models/application_store.dart';
import '../models/mock_application.dart';
import '../models/permit_status.dart';
import '../models/profile_store.dart';

const PdfColor _navy = PdfColor.fromInt(0xFF1D3E7C);
const PdfColor _gold = PdfColor.fromInt(0xFFF5B83D);
const PdfColor _goldDark = PdfColor.fromInt(0xFF7A5200);
const PdfColor _muted = PdfColor.fromInt(0xFF5F6472);
const PdfColor _fill = PdfColor.fromInt(0xFFEEF1FF);
const PdfColor _border = PdfColor.fromInt(0xFFC9D3EA);

Future<Uint8List?> _logo() async {
  try {
    return (await rootBundle.load('assets/images/ucu_logo.png')).buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

pw.Widget _header(Uint8List? logo, String title) {
  return pw.Container(
    padding: const pw.EdgeInsets.all(16),
    decoration: const pw.BoxDecoration(
      color: _navy,
      borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
    ),
    child: pw.Row(
      children: [
        if (logo != null)
          pw.Container(
            width: 54,
            height: 54,
            padding: const pw.EdgeInsets.all(5),
            decoration: const pw.BoxDecoration(color: PdfColors.white, shape: pw.BoxShape.circle),
            child: pw.Image(pw.MemoryImage(logo)),
          ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('URDANETA CITY UNIVERSITY',
                  style: pw.TextStyle(fontSize: 9, color: _gold, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
              pw.Text('ParkPermit',
                  style: pw.TextStyle(fontSize: 22, color: PdfColors.white, fontWeight: pw.FontWeight.bold)),
              pw.Text(title, style: const pw.TextStyle(fontSize: 12, color: PdfColors.white)),
            ],
          ),
        ),
      ],
    ),
  );
}

pw.Widget _row(String label, String value) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(width: 130, child: pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: _muted))),
        pw.Expanded(
          child: pw.Text(value.trim().isEmpty ? '-' : value,
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        ),
      ],
    ),
  );
}

pw.Widget _section(String title, List<pw.Widget> children) {
  return pw.Container(
    margin: const pw.EdgeInsets.only(top: 12),
    padding: const pw.EdgeInsets.all(12),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _border),
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(title.toUpperCase(),
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _goldDark, letterSpacing: 1)),
        pw.SizedBox(height: 6),
        ...children,
      ],
    ),
  );
}

pw.Widget _footer(String note) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _gold),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
        ),
        child: pw.Text(note, style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _goldDark)),
      ),
      pw.SizedBox(height: 10),
      pw.Text('$kOfficeName  |  $kOfficeLocation  |  $kOfficeHours',
          textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 9, color: _muted)),
      pw.Text('Generated on ${formatLongDate(DateTime.now())}  |  UCU ParkPermit',
          textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8, color: _muted)),
    ],
  );
}

/// The permit certificate of the vehicle the user is looking at.
Future<Uint8List> buildPermitCertificate() async {
  final store = ApplicationStore.instance;
  final p = ProfileStore.instance;
  final app = MockApplication.resolve(store.status);
  final logo = await _logo();
  final doc = pw.Document(title: 'Permit Certificate ${app.permitNo}', author: 'UCU ParkPermit');
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _header(logo, 'Parking Permit Certificate'),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: const pw.BoxDecoration(
              color: _fill,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('PERMIT NUMBER', style: const pw.TextStyle(fontSize: 9, color: _muted)),
                      pw.Text(app.permitNo,
                          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: _navy)),
                      pw.SizedBox(height: 6),
                      pw.Text('Valid until ${app.validUntil}',
                          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ),
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: app.permitNo,
                  width: 90,
                  height: 90,
                ),
              ],
            ),
          ),
          _section('Permit holder', [
            _row('Name', p.fullName),
            _row(p.isStudent ? 'Student ID' : 'Employee ID', p.idNumber),
            _row('User type', p.roleLabel),
            _row(p.isStudent ? 'Course' : 'Office', p.isStudent ? p.program : p.department),
          ]),
          _section('Vehicle', [
            _row('Plate number', app.plate),
            _row('Vehicle type', app.vehicleType),
            _row('Make / Model', app.vehicleName),
          ]),
          _section('Permit', [
            _row('Parking zone', app.zone),
            _row('Valid from', app.validFrom ?? '-'),
            _row('Valid until', app.validUntil),
            _row('Reference no.', app.referenceNo),
          ]),
          pw.Spacer(),
          _footer('This certificate shows the details of your parking permit. The guard at the gate checks the QR sticker '
              'on your vehicle, not this paper. The permit can only be used for the vehicle named above.'),
        ],
      ),
    ),
  );
  return doc.save();
}

/// A copy of the user's data in the app (Data Privacy Act, right to access).
Future<Uint8List> buildMyData() async {
  final store = ApplicationStore.instance;
  final p = ProfileStore.instance;
  final logo = await _logo();
  final doc = pw.Document(title: 'My data in UCU ParkPermit', author: 'UCU ParkPermit');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (ctx) => [
        _header(logo, 'Copy of My Data'),
        _section('Profile', [
          _row('Name', p.fullName),
          _row('Email', p.email),
          _row('User type', p.roleLabel),
          _row(p.isStudent ? 'Student ID' : 'Employee ID', p.idNumber),
          _row(p.isStudent ? 'Course' : 'Office', p.isStudent ? p.program : p.department),
          if (p.isStudent) _row('Year level', p.yearLevel),
          _row('Mobile', p.phoneDisplay),
          _row('Address', p.addressLine),
        ]),
        for (final v in store.vehicles)
          _section('Vehicle: ${v.plate}', [
            _row('Type', v.type.label),
            _row('Make / Model', v.makeModel),
            _row('Color', v.draft.color),
            _row('Model year', v.draft.modelYear),
            _row('Status', v.status.label),
            _row('Reference no.', v.referenceNo),
            if (v.permitNo != null) _row('Permit number', v.permitNo!),
            if (v.validUntil != null) _row('Valid until', formatLongDate(v.validUntil!)),
          ]),
        if (store.submittedList.isNotEmpty)
          _section('Applications', [
            for (final a in store.submittedList)
              _row(a.referenceNo, '${a.isRenewal ? 'Renewal' : 'New application'}, ${formatLongDate(a.submittedAt)}'),
          ]),
        pw.SizedBox(height: 16),
        _footer('This is a copy of the information UCU ParkPermit keeps about you. To correct it, use Edit Profile or '
            'Request Update in the app, or contact the Security Office.'),
      ],
    ),
  );
  return doc.save();
}

Future<void> _open(BuildContext context, String name, Future<Uint8List> Function() build, String what) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    SnackBar(content: Text('Preparing your $what...'), duration: const Duration(seconds: 2)),
  );
  try {
    final bytes = await build();
    await Printing.layoutPdf(name: name, onLayout: (_) async => bytes);
  } catch (_) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not make the $what. Please try again.')),
    );
  }
}

/// Opens the phone's print screen, where the certificate can be printed or saved as PDF.
Future<void> printPermitCertificate(BuildContext context) {
  final app = MockApplication.resolve(ApplicationStore.instance.status);
  return _open(context, 'UCU-ParkPermit-Certificate-${app.permitNo}.pdf', buildPermitCertificate, 'permit certificate');
}

/// Opens the phone's print screen with a copy of the user's data.
Future<void> printMyData(BuildContext context) {
  return _open(context, 'UCU-ParkPermit-My-Data.pdf', buildMyData, 'copy of your data');
}
