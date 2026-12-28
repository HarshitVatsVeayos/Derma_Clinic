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
import '../../../core/widgets/white_paper_preview.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../consultation/data/consultation_repository.dart';
import '../../consultation/domain/consultation_models.dart';
import '../../consultation/presentation/cards/consultation_photos_card.dart';
import '../../letterhead/data/letterhead_repository.dart';
import '../../letterhead/domain/letterhead_models.dart';
import '../../photos/data/photo_repository.dart';
import '../data/pdf_generator.dart';

/// Fetches printable prescription by [visitId] from the server.
final printableRxProvider =
    FutureProvider.family<PrintablePrescription, String>((ref, visitId) {
      return ref
          .watch(consultationRepositoryProvider)
          .getPrintablePrescription(visitId);
    });

/// Doctor-only visit lookup used on Print Rx to resolve patientId for clinical photos.
final _visitForPrintProvider = FutureProvider.family<Visit?, String>((
  ref,
  visitId,
) {
  return ref.watch(consultationRepositoryProvider).fetchVisit(visitId);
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
  final Set<String> _excludedPhotoIds = {};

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
    List<PhotoRecord> selectedPhotos = const [],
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

        final labeledPhotos =
            <({String category, String date, Uint8List bytes})>[];
        if (withPhotos && selectedPhotos.isNotEmpty) {
          final photoRepo = ref.read(photoRepositoryProvider);
          for (final p in selectedPhotos) {
            final url = await photoRepo.getViewUrl(p.id);
            final bytes = await repo.downloadBytes(url);
            if (bytes != null) {
              labeledPhotos.add((
                category: p.category,
                date: p.capturedDate,
                bytes: bytes,
              ));
            }
          }
        }

        pdfBytes = await PdfGenerator.buildPrescriptionPdf(
          rx,
          layoutSpec: approved?.layoutSpec ?? const LetterheadLayoutSpec(),
          letterheadBytes: lhBytes,
          labeledPhotos: labeledPhotos,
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
                data: (rx) => WhitePaperPreview(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rx.clinicName,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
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
                      if (isDoctor) ...[
                        Builder(
                          builder: (ctx) {
                            final visit = ref
                                .watch(_visitForPrintProvider(rx.visitId))
                                .valueOrNull;
                            final allPhotos = visit == null
                                ? const <PhotoRecord>[]
                                : (ref
                                          .watch(
                                            visitPhotosProvider(
                                              visit.patientId,
                                            ),
                                          )
                                          .valueOrNull ??
                                      const <PhotoRecord>[]);
                            final visitPhotos = allPhotos
                                .where((p) => p.visitId == rx.visitId)
                                .toList();
                            final selected = visitPhotos
                                .where((p) => !_excludedPhotoIds.contains(p.id))
                                .toList();
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (visitPhotos.isNotEmpty) ...[
                                  Text(
                                    'Clinical Photos for Doctor-only PDF (${selected.length}/${visitPhotos.length} selected)',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    children: visitPhotos.map((p) {
                                      final checked = !_excludedPhotoIds
                                          .contains(p.id);
                                      return FilterChip(
                                        label: Text(
                                          '${p.category} (${p.capturedDate})',
                                        ),
                                        selected: checked,
                                        onSelected: (v) => setState(() {
                                          if (v) {
                                            _excludedPhotoIds.remove(p.id);
                                          } else {
                                            _excludedPhotoIds.add(p.id);
                                          }
                                        }),
                                      );
                                    }).toList(),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  children: [
                                    ElevatedButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _printVariant(
                                              rx,
                                              withPhotos: false,
                                            ),
                                      icon: const Icon(Icons.print_outlined),
                                      label: const Text('Print without photos'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _printVariant(
                                              rx,
                                              withPhotos: true,
                                              selectedPhotos: selected,
                                            ),
                                      icon: const Icon(
                                        Icons.photo_library_outlined,
                                      ),
                                      label: Text(
                                        selected.isEmpty
                                            ? 'Print with photos (Doctor)'
                                            : 'Print with ${selected.length} photo(s) (Doctor)',
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _send7DayLink(rx),
                                      icon: const Icon(Icons.link_outlined),
                                      label: const Text(
                                        'Send 7-day link (stub)',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                      ] else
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
      ],
    );
  }
}
