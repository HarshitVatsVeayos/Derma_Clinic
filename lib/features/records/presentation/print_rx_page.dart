// File: lib/features/records/presentation/print_rx_page.dart
// Purpose: Printable prescription view for Doctor and Reception on Finalised visits.
// Supports separated withoutPhotos vs Doctor-only withPhotos S3 PDFs, unchanged
// reprints, approved letterhead layout, and 7-day stub link dispatch.
// Used by: app_router.dart (/print-rx).
// Security note: Reception never accesses withPhotos; Billing has zero access.

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../consultation/data/consultation_repository.dart';
import '../../consultation/domain/consultation_models.dart';
import '../../letterhead/data/letterhead_repository.dart';
import '../../letterhead/domain/letterhead_models.dart';
import '../data/pdf_generator.dart';

/// Fetches a printable prescription by [visitId] from the server.
final printableRxProvider =
    FutureProvider.family<PrintablePrescription, String>((ref, visitId) {
      return ref
          .watch(consultationRepositoryProvider)
          .getPrintablePrescription(visitId);
    });

/// Printable prescription screen.
class PrintRxPage extends ConsumerStatefulWidget {
  const PrintRxPage({super.key, this.initialVisitId});
  final String? initialVisitId;

  @override
  ConsumerState<PrintRxPage> createState() => _PrintRxPageState();
}

class _PrintRxPageState extends ConsumerState<PrintRxPage> {
  final _visitIdCtrl = TextEditingController();
  String? _activeVisitId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _activeVisitId = widget.initialVisitId;
    if (_activeVisitId != null) _visitIdCtrl.text = _activeVisitId!;
  }

  @override
  void dispose() {
    _visitIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _printVariant(
    PrintablePrescription rx, {
    required bool withPhotos,
  }) async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(letterheadRepositoryProvider);
      final variant = withPhotos ? 'withPhotos' : 'withoutPhotos';
      final pdfRef = await repo.getPrintPdfUrl(
        visitId: rx.visitId,
        variant: variant,
      );

      Uint8List? pdfBytes;
      if (pdfRef.mode == 'get') {
        // Reprint unchanged from stored immutable S3 object.
        pdfBytes = await repo.downloadBytes(pdfRef.url);
      }

      if (pdfBytes == null) {
        final templates = await repo.listTemplates();
        final approved = templates.where((t) => t.isApproved).firstOrNull;
        final lhBytes = approved?.viewUrl != null
            ? await repo.downloadBytes(approved!.viewUrl!)
            : null;
        pdfBytes = await PdfGenerator.buildPrescriptionPdf(
          rx,
          layoutSpec: approved?.layoutSpec ?? const LetterheadLayoutSpec(),
          letterheadBytes: lhBytes,
        );
        if (pdfRef.mode == 'put') {
          await repo.uploadPdfBytes(pdfRef.url, pdfBytes);
        }
      }

      await PdfGenerator.printOrSave(pdfBytes, 'rx_${rx.visitId}_$variant.pdf');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send7DayLink(PrintablePrescription rx) async {
    setState(() => _busy = true);
    try {
      final status = await ref
          .read(letterheadRepositoryProvider)
          .sendPatientRxLink(visitId: rx.visitId, channel: 'WhatsApp');
      _msg('7-day plain Rx link queued via stub sender ($status).');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final isDoctor =
        ref.watch(authControllerProvider).user?.role == StaffRole.doctor;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Print prescription',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const Text(
          'Finalised visits only • Immutable S3 reprints • Every view is recorded in AuditLog',
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _visitIdCtrl,
                decoration: const InputDecoration(
                  labelText: 'Finalised Visit ID',
                ),
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton(
              onPressed: () {
                final id = _visitIdCtrl.text.trim();
                if (id.isNotEmpty) setState(() => _activeVisitId = id);
              },
              child: const Text('Load Rx'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_activeVisitId == null || _activeVisitId!.isEmpty)
          const EmptyView(
            message:
                'Enter a finalised Visit ID to view and print its prescription.',
          )
        else
          ref
              .watch(printableRxProvider(_activeVisitId!))
              .when(
                loading: () => const LoadingView(
                  message: 'Loading finalised prescription...',
                ),
                error: (err, _) => ErrorView(
                  message: err.toString().replaceFirst('Exception: ', ''),
                  onRetry: () =>
                      ref.invalidate(printableRxProvider(_activeVisitId!)),
                ),
                data: (rx) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rx.clinicName,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${rx.doctorName} (${rx.doctorQualification}) • Reg: ${rx.doctorRegistrationNo}',
                        ),
                        Text(rx.clinicAddress),
                        const Divider(height: 24),
                        Text(
                          'Patient: ${rx.patientName}, ${rx.patientAge} ${rx.patientSex} • Allergies: ${rx.patientAllergies}',
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Diagnosis: ${rx.diagnosis}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 10),
                        if (rx.medicines.isEmpty)
                          const Text('No medicines prescribed.')
                        else
                          ...rx.medicines.map(
                            (m) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                '• ${m.medicine} — ${m.plainLanguagePreview}',
                              ),
                            ),
                          ),
                        const SizedBox(height: 10),
                        Text(
                          'Follow-up: ${rx.followUpDate.isEmpty ? 'Not planned' : rx.followUpDate}',
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _printVariant(rx, withPhotos: false),
                              icon: const Icon(Icons.print_outlined),
                              label: const Text('Print without photos'),
                            ),
                            if (isDoctor)
                              OutlinedButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _printVariant(rx, withPhotos: true),
                                icon: const Icon(Icons.photo_library_outlined),
                                label: const Text('Print with photos (Doctor)'),
                              ),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : () => _send7DayLink(rx),
                              icon: const Icon(Icons.link_outlined),
                              label: const Text('Send 7-day link (stub)'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ],
    );
  }
}
