// File: lib/features/photos/data/photo_repository.dart
// Purpose: Repository for listing patient photo metadata, requesting 5-minute S3
// presigned upload/view URLs, and uploading processed JPEG/PNG bytes to S3.
// Used by: photos_page.dart.
// Security note: Never logs presigned URLs or patient names; server verifies Photo consent.

import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/data/graphql_client.dart';

/// Metadata for a clinical photo stored in private S3.
class PhotoRecord {
  const PhotoRecord({
    required this.id,
    required this.patientId,
    required this.category,
    required this.capturedDate,
    this.visitId,
    this.lesionPinId,
  });

  final String id;
  final String patientId;
  final String category;
  final String capturedDate;
  final String? visitId;
  final String? lesionPinId;

  factory PhotoRecord.fromJson(Map<String, dynamic> json) {
    return PhotoRecord(
      id: (json['id'] ?? '').toString(),
      patientId: (json['patientId'] ?? '').toString(),
      category: (json['category'] ?? 'General').toString(),
      capturedDate: (json['capturedDate'] ?? '').toString(),
      visitId: json['visitId']?.toString(),
      lesionPinId: json['lesionPinId']?.toString(),
    );
  }
}

/// Provides [PhotoRepository] to Photos UI.
final photoRepositoryProvider = Provider<PhotoRepository>((ref) {
  return PhotoRepository(AppSyncClient());
});

/// Handles clinical photo presigned URL requests, listing, and S3 upload/download.
class PhotoRepository {
  PhotoRepository(this._client);
  final AppSyncClient _client;

  /// Lists photo metadata for [patientId] (requires active Photo consent on server).
  Future<List<PhotoRecord>> fetchPatientPhotos(String patientId) async {
    const doc = r'''
      query FetchPhotos($patientId: String!) {
        fetchPatientPhotos(patientId: $patientId)
      }
    ''';
    final data = await _client.query(
      'fetchPatientPhotos',
      doc,
      variables: {'patientId': patientId},
    );
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(PhotoRecord.fromJson)
        .toList();
  }

  /// Requests a 5-minute presigned PUT URL (server checks role, clinic, consent, JPEG/PNG <= 5 MB)
  /// and uploads [bytes] directly to S3, linked to [visitId] and [lesionPinId].
  Future<String> uploadPhoto({
    required String patientId,
    String? visitId,
    String? lesionPinId,
    required String category,
    required String contentType,
    required Uint8List bytes,
  }) async {
    const doc = r'''
      mutation ReqUpload(
        $patientId: String!,
        $visitId: String,
        $lesionPinId: String,
        $category: String,
        $contentType: String!,
        $fileSizeBytes: Int!
      ) {
        requestPhotoUploadUrl(
          patientId: $patientId,
          visitId: $visitId,
          lesionPinId: $lesionPinId,
          category: $category,
          contentType: $contentType,
          fileSizeBytes: $fileSizeBytes
        )
      }
    ''';
    final data =
        await _client.mutate(
              'requestPhotoUploadUrl',
              doc,
              variables: {
                'patientId': patientId,
                'visitId': visitId,
                'lesionPinId': lesionPinId,
                'category': category,
                'contentType': contentType,
                'fileSizeBytes': bytes.length,
              },
            )
            as Map<String, dynamic>;

    final url = data['url'] as String;
    final photoId = data['photoId'] as String;

    final putRes = await http.put(
      Uri.parse(url),
      headers: {'Content-Type': contentType},
      body: bytes,
    );
    if (putRes.statusCode < 200 || putRes.statusCode >= 300) {
      throw Exception('Photo upload to storage failed (${putRes.statusCode}).');
    }
    return photoId;
  }

  /// Requests a 5-minute presigned GET URL for viewing [photoId].
  Future<String> getViewUrl(String photoId) async {
    const doc = r'''
      query ViewPhoto($photoId: String!) {
        getPhotoViewUrl(photoId: $photoId)
      }
    ''';
    final data = await _client.query(
      'getPhotoViewUrl',
      doc,
      variables: {'photoId': photoId},
    );
    return (data as Map<String, dynamic>)['url'] as String;
  }
}
