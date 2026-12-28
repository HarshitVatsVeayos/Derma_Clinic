// File: lib/features/records/data/pdf_generator.dart
// Purpose: Generates cross-platform PDF documents (Android, iOS, Windows, macOS, Web)
// for Prescriptions and GST-aware Tax Invoices using package:pdf and package:printing.
// Used by: print_rx_page.dart and records_page.dart.
// Security note: Uses integer paise formatting and prints only server-returned data.

import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../consultation/domain/consultation_models.dart';
import '../domain/billing_models.dart';

/// Builds and prints/shares PDF documents for Prescription and Tax Invoice.
class PdfGenerator {
  PdfGenerator._();

  static pw.ThemeData? _cachedTheme;

  /// Loads bundled NotoSans regular and bold fonts so the ₹ symbol renders cleanly.
  static Future<pw.ThemeData> loadNotoTheme() async {
    if (_cachedTheme != null) return _cachedTheme!;
    final regularData = await rootBundle.load(
      'assets/fonts/NotoSans-Regular.ttf',
    );
    final boldData = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final regular = pw.Font.ttf(regularData);
    final bold = pw.Font.ttf(boldData);
    _cachedTheme = pw.ThemeData.withFont(base: regular, bold: bold);
    return _cachedTheme!;
  }

  /// Builds a Prescription PDF document from [rx].
  static Future<Uint8List> buildPrescriptionPdf(
    PrintablePrescription rx, {
    pw.ThemeData? theme,
  }) async {
    final resolvedTheme = theme ?? await loadNotoTheme();
    final doc = pw.Document(theme: resolvedTheme);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              rx.clinicName,
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              '${rx.doctorName} (${rx.doctorQualification}) • Reg: ${rx.doctorRegistrationNo}',
            ),
            pw.Text(rx.clinicAddress),
            pw.Divider(height: 20),
            pw.Text(
              'Patient: ${rx.patientName}, ${rx.patientAge} ${rx.patientSex}',
            ),
            pw.Text(
              'Allergies: ${rx.patientAllergies} • Date: ${rx.visitDate}',
            ),
            pw.SizedBox(height: 12),
            pw.Text(
              'Diagnosis: ${rx.diagnosis}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 12),
            pw.Text(
              'Rx (Medicines):',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            if (rx.medicines.isEmpty)
              pw.Text('None prescribed.')
            else
              pw.TableHelper.fromTextArray(
                headers: const ['Medicine', 'Dose and duration'],
                data: rx.medicines
                    .map((m) => [m.medicine, m.doseAndDuration])
                    .toList(),
              ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Follow-up: ${rx.followUpDate.isEmpty ? 'Not planned' : rx.followUpDate}',
            ),
            pw.Spacer(),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text('Signature: ${rx.doctorName}'),
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  /// Builds a Tax Invoice PDF document using integer paise and clinic GST settings.
  static Future<Uint8List> buildInvoicePdf({
    required ClinicBillingSettings clinic,
    required String patientName,
    required String date,
    required List<Bill> bills,
    pw.ThemeData? theme,
  }) async {
    final resolvedTheme = theme ?? await loadNotoTheme();
    final totalPaise = bills.fold<int>(0, (s, b) => s + b.amountPaise);
    final paidPaise = bills.fold<int>(0, (s, b) => s + b.paidAmountPaise);
    final duePaise = totalPaise - paidPaise;
    final gst = MoneyCalculator.computeGstBreakdown(
      totalPaise,
      clinic.gstPercent,
    );

    final doc = pw.Document(theme: resolvedTheme);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              '${clinic.name} — Tax Invoice',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(clinic.address),
            pw.Text(
              'GSTIN: ${clinic.gstin.isEmpty ? 'Not set' : clinic.gstin}',
            ),
            pw.Divider(height: 20),
            pw.Text('Billed to: $patientName • Date: $date'),
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              headers: const ['Type', 'Item', 'Amount', 'Paid', 'Balance'],
              data: bills
                  .map(
                    (b) => [
                      b.billType,
                      b.itemDescription,
                      formatPaise(b.amountPaise),
                      formatPaise(b.paidAmountPaise),
                      formatPaise(b.balancePaise),
                    ],
                  )
                  .toList(),
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Taxable: ${formatPaise(gst.taxablePaise)}  |  '
              'CGST: ${formatPaise(gst.cgstPaise)}  |  '
              'SGST: ${formatPaise(gst.sgstPaise)}  (${clinic.gstPercent}% GST)',
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              'Total: ${formatPaise(totalPaise)}  •  Paid: ${formatPaise(paidPaise)}  •  Due: ${formatPaise(duePaise)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            if (clinic.upiId.isNotEmpty) ...[
              pw.SizedBox(height: 8),
              pw.Text('Pay by UPI: ${clinic.upiId}'),
            ],
          ],
        ),
      ),
    );
    return doc.save();
  }

  /// Opens the native print / save PDF dialog across Android, iOS, Windows, macOS, and Web.
  static Future<void> printOrSave(Uint8List pdfBytes, String filename) async {
    await Printing.layoutPdf(name: filename, onLayout: (_) async => pdfBytes);
  }
}
