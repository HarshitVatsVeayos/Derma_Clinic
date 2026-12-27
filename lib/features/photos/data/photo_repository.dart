// File: lib/features/photos/data/photo_repository.dart
// Purpose: Repository for requesting 5-minute S3 presigned upload/view URLs
// via AppSync (never touching S3 credentials directly in Flutter).
// Used by: photos_page.dart.
// Security note: Never logs presigned URLs or patient names.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'dart:typed_data';
import '../../../core/data/graphql_client.dart';

/// Provides [PhotoRepository] to Photos UI.
final photoRepositoryProvider = Provider<PhotoRepository>((ref) {
  return PhotoRepository(AppSyncClient());
});

/// Handles clinical photo presigned URL requests and S3 upload/download.
class PhotoRepository {
  PhotoRepository(this._client);
  final AppSyncClient _client;

  /// Requests a 5-minute presigned PUT URL (server checks role, clinic, consent, JPEG/PNG <= 5 MB)
  /// and uploads [bytes] directly to S3.
  Future<String> uploadPhoto({
    required String patientId,
    required String category,
    required String contentType,
    required Uint8List bytes,
  }) async {
    const doc = r'''
      mutation ReqUpload(
        $patientId: String!,
        $category: String,
        $contentType: String!,
        $fileSizeBytes: Int!
      ) {
        requestPhotoUploadUrl(
          patientId: $patientId,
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
      headers: {
        'Content-Type': contentType,
        'x-amz-server-side-encryption': 'AES256',
      },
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
