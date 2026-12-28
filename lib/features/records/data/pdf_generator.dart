// File: lib/features/records/data/pdf_generator.dart
// Purpose: Generates multi-page A4 PDF documents (Android, iOS, Windows, macOS, Web)
// with bundled NotoSans, optional clinic letterhead margin reservation (no overlap),
// and Doctor-only clinical photo appendix pages.
// Used by: print_rx_page.dart, records_page.dart, and unit tests.
// Security note: Uses integer paise formatting; skips corrupt images without failing.

import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../consultation/domain/consultation_models.dart';
import '../../letterhead/domain/letterhead_models.dart';
import '../domain/billing_models.dart';

/// Builds and prints/shares multi-page PDF documents for Prescription and Tax Invoice.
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

  /// Builds a multi-page A4 Prescription PDF from [rx].
  /// Reserves [layoutSpec] header/footer/margins so text never overlaps [letterheadBytes].
  /// When [photoBytesList] is provided (Doctor-only withPhotos), appends photo pages.
  static Future<Uint8List> buildPrescriptionPdf(
    PrintablePrescription rx, {
    pw.ThemeData? theme,
    LetterheadLayoutSpec layoutSpec = const LetterheadLayoutSpec(),
    Uint8List? letterheadBytes,
    List<Uint8List> photoBytesList = const [],
    List<({String category, String date, Uint8List bytes})> labeledPhotos =
        const [],
  }) async {
    final resolvedTheme = theme ?? await loadNotoTheme();
    final doc = pw.Document(theme: resolvedTheme);

    pw.MemoryImage? lhImage;
    if (letterheadBytes != null && letterheadBytes.isNotEmpty) {
      try {
        lhImage = pw.MemoryImage(letterheadBytes);
      } catch (_) {
        lhImage = null;
      }
    }

    final margin = pw.EdgeInsets.fromLTRB(
      layoutSpec.marginLeftMm * PdfPageFormat.mm,
      (layoutSpec.marginTopMm +
              (lhImage != null ? layoutSpec.headerHeightMm : 0)) *
          PdfPageFormat.mm,
      layoutSpec.marginRightMm * PdfPageFormat.mm,
      (layoutSpec.marginBottomMm +
              (lhImage != null ? layoutSpec.footerHeightMm : 0)) *
          PdfPageFormat.mm,
    );

    final pageTheme = pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: margin,
      buildBackground: lhImage == null
          ? null
          : (_) => pw.FullPage(
              ignoreMargins: true,
              child: pw.Image(lhImage!, fit: pw.BoxFit.contain),
            ),
    );

    doc.addPage(
      pw.MultiPage(
        pageTheme: pageTheme,
        build: (_) => [
          if (lhImage == null) ...[
            pw.Text(
              rx.clinicName,
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              '${rx.doctorName} (${rx.doctorQualification}) • Reg: ${rx.doctorRegistrationNo}',
            ),
            pw.Text(rx.clinicAddress),
            pw.Divider(height: 18),
          ],
          pw.Text(
            'Patient: ${rx.patientName}, ${rx.patientAge} ${rx.patientSex}',
          ),
          pw.Text('Allergies: ${rx.patientAllergies} • Date: ${rx.visitDate}'),
          pw.SizedBox(height: 10),
          pw.Text(
            'Diagnosis: ${rx.diagnosis}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 10),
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
                  .map((m) => [m.medicine, m.plainLanguagePreview])
                  .toList(),
            ),
          pw.SizedBox(height: 12),
          pw.Text(
            'Follow-up: ${rx.followUpDate.isEmpty ? 'Not planned' : rx.followUpDate}',
          ),
          pw.SizedBox(height: 24),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text('Signature: ${rx.doctorName}'),
          ),
        ],
      ),
    );

    // Doctor-only clinical photo appendix grouped by Before / After / General.
    final effectivePhotos = labeledPhotos.isNotEmpty
        ? labeledPhotos
        : photoBytesList
              .map((b) => (category: 'Clinical', date: rx.visitDate, bytes: b))
              .toList();

    if (effectivePhotos.isNotEmpty) {
      final validWidgets = <pw.Widget>[
        pw.Text(
          'Clinical Photos Appendix (Confidential — Doctor Only)',
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 10),
      ];
      final categories = ['Before', 'After', 'General', 'Clinical'];
      for (final cat in categories) {
        final group = effectivePhotos.where((p) => p.category == cat).toList();
        if (group.isEmpty) continue;
        validWidgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6, bottom: 6),
            child: pw.Text(
              '$cat Photos (${group.length})',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
          ),
        );
        for (int i = 0; i < group.length; i++) {
          final item = group[i];
          try {
            final img = pw.MemoryImage(item.bytes);
            validWidgets.add(
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 12),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('$cat Photo #${i + 1} • ${item.date}'),
                    pw.SizedBox(height: 4),
                    pw.ConstrainedBox(
                      constraints: const pw.BoxConstraints(maxHeight: 220),
                      child: pw.Image(img, fit: pw.BoxFit.contain),
                    ),
                  ],
                ),
              ),
            );
          } catch (_) {
            validWidgets.add(
              pw.Text('$cat Photo #${i + 1}: unreadable image skipped.'),
            );
          }
        }
      }
      doc.addPage(
        pw.MultiPage(pageTheme: pageTheme, build: (_) => validWidgets),
      );
    }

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
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) => [
          pw.Text(
            '${clinic.name} — Tax Invoice',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(clinic.address),
          pw.Text('GSTIN: ${clinic.gstin.isEmpty ? 'Not set' : clinic.gstin}'),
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
    );
    return doc.save();
  }

  /// Opens the native print / save PDF dialog across Android, iOS, Windows, macOS, and Web.
  static Future<void> printOrSave(Uint8List pdfBytes, String filename) async {
    await Printing.layoutPdf(name: filename, onLayout: (_) async => pdfBytes);
  }
}
