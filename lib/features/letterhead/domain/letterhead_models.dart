// File: lib/features/letterhead/domain/letterhead_models.dart
// Purpose: Domain models for Clinic LetterheadTemplate versions and A4
// LetterheadLayoutSpec margins/header/footer areas (preventing text overlap).
// Used by: letterhead_repository.dart, letterhead_page.dart, pdf_generator.dart.
// Security note: Contains clinic layout metadata only; no PHI.

/// A4 margin and header/footer reservation in millimetres.
class LetterheadLayoutSpec {
  const LetterheadLayoutSpec({
    this.headerHeightMm = 32,
    this.footerHeightMm = 18,
    this.marginLeftMm = 14,
    this.marginRightMm = 14,
    this.marginTopMm = 12,
    this.marginBottomMm = 12,
    this.previewOpacity = 0.45,
  });

  final double headerHeightMm;
  final double footerHeightMm;
  final double marginLeftMm;
  final double marginRightMm;
  final double marginTopMm;
  final double marginBottomMm;

  /// Saved overlay opacity (0.0 to 1.0) for the A4 preview comparison dialog.
  final double previewOpacity;

  Map<String, dynamic> toJson() => {
    'headerHeightMm': headerHeightMm,
    'footerHeightMm': footerHeightMm,
    'marginLeftMm': marginLeftMm,
    'marginRightMm': marginRightMm,
    'marginTopMm': marginTopMm,
    'marginBottomMm': marginBottomMm,
    'previewOpacity': previewOpacity.clamp(0.0, 1.0),
  };

  factory LetterheadLayoutSpec.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const LetterheadLayoutSpec();
    final rawOpacity = (json['previewOpacity'] as num?)?.toDouble() ?? 0.45;
    return LetterheadLayoutSpec(
      headerHeightMm: (json['headerHeightMm'] as num?)?.toDouble() ?? 32,
      footerHeightMm: (json['footerHeightMm'] as num?)?.toDouble() ?? 18,
      marginLeftMm: (json['marginLeftMm'] as num?)?.toDouble() ?? 14,
      marginRightMm: (json['marginRightMm'] as num?)?.toDouble() ?? 14,
      marginTopMm: (json['marginTopMm'] as num?)?.toDouble() ?? 12,
      marginBottomMm: (json['marginBottomMm'] as num?)?.toDouble() ?? 12,
      previewOpacity: rawOpacity.clamp(0.0, 1.0),
    );
  }
}

/// Versioned clinic letterhead template stored in S3.
class LetterheadTemplate {
  const LetterheadTemplate({
    required this.id,
    required this.clinicId,
    required this.version,
    required this.status,
    required this.s3Key,
    required this.layoutSpec,
    this.viewUrl,
    this.approvedAt,
  });

  final String id;
  final String clinicId;
  final int version;
  final String status; // 'awaiting_approval', 'approved', 'archived'
  final String s3Key;
  final LetterheadLayoutSpec layoutSpec;
  final String? viewUrl;
  final String? approvedAt;

  bool get isApproved => status == 'approved';

  factory LetterheadTemplate.fromJson(Map<String, dynamic> json) {
    return LetterheadTemplate(
      id: (json['id'] ?? '').toString(),
      clinicId: (json['clinicId'] ?? '').toString(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      status: (json['status'] ?? 'awaiting_approval').toString(),
      s3Key: (json['s3Key'] ?? '').toString(),
      layoutSpec: LetterheadLayoutSpec.fromJson(
        json['layoutSpec'] as Map<String, dynamic>?,
      ),
      viewUrl: json['viewUrl']?.toString(),
      approvedAt: json['approvedAt']?.toString(),
    );
  }
}
