// File: lib/features/letterhead/data/letterhead_repository.dart
// Purpose: Repository for letterhead upload, versions, layout updates, approval,
// separated S3 print PDF store/reprint URLs, and 7-day stub links.
// Used by: letterhead_page.dart and print_rx_page.dart.
// Security note: Never logs presigned URLs; Billing has zero access on server.

import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/data/graphql_client.dart';
import '../domain/letterhead_models.dart';

/// Provides [LetterheadRepository] to Letterhead & Print Rx screens.
final letterheadRepositoryProvider = Provider<LetterheadRepository>((ref) {
  return LetterheadRepository(AppSyncClient());
});

/// Handles LetterheadTemplate, separated S3 print PDFs, and 7-day stub links.
class LetterheadRepository {
  LetterheadRepository(this._client);
  final AppSyncClient _client;

  Future<List<LetterheadTemplate>> listTemplates() async {
    const doc = 'query ListLH { fetchLetterheadTemplates }';
    final data = await _client.query('fetchLetterheadTemplates', doc);
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(LetterheadTemplate.fromJson)
        .toList();
  }

  Future<void> uploadAndCreateTemplate({
    required Uint8List bytes,
    required String contentType,
  }) async {
    const doc = r'''
      mutation ReqLH($contentType: String!, $fileSizeBytes: Int!) {
        requestLetterheadUploadUrl(contentType: $contentType, fileSizeBytes: $fileSizeBytes)
      }
    ''';
    final res =
        await _client.mutate(
              'requestLetterheadUploadUrl',
              doc,
              variables: {
                'contentType': contentType,
                'fileSizeBytes': bytes.length,
              },
            )
            as Map<String, dynamic>;
    final uploadUrl = res['uploadUrl'] as String;
    final putRes = await http.put(
      Uri.parse(uploadUrl),
      headers: {'Content-Type': contentType},
      body: bytes,
    );
    if (putRes.statusCode < 200 || putRes.statusCode >= 300) {
      throw Exception('Letterhead upload failed (${putRes.statusCode}).');
    }
  }

  Future<void> updateLayout(
    String templateId,
    LetterheadLayoutSpec spec,
  ) async {
    const doc = r'''
      mutation UpdLH($templateId: String!, $layoutSpec: AWSJSON!) {
        updateLetterheadLayout(templateId: $templateId, layoutSpec: $layoutSpec)
      }
    ''';
    await _client.mutate(
      'updateLetterheadLayout',
      doc,
      variables: {
        'templateId': templateId,
        'layoutSpec': jsonEncode(spec.toJson()),
      },
    );
  }

  Future<void> approveTemplate(String templateId) async {
    const doc = r'''
      mutation AppLH($templateId: String!) {
        approveLetterheadTemplate(templateId: $templateId)
      }
    ''';
    await _client.mutate(
      'approveLetterheadTemplate',
      doc,
      variables: {'templateId': templateId},
    );
  }

  /// Gets either a 'get' URL for an existing immutable print PDF or a 'put' URL to store it once.
  Future<({String mode, String url, String s3Key})> getPrintPdfUrl({
    required String visitId,
    required String variant,
  }) async {
    const doc = r'''
      mutation GetPrintPdf($visitId: String!, $variant: String!) {
        getPrintPdfUrl(visitId: $visitId, variant: $variant)
      }
    ''';
    final res =
        await _client.mutate(
              'getPrintPdfUrl',
              doc,
              variables: {'visitId': visitId, 'variant': variant},
            )
            as Map<String, dynamic>;
    return (
      mode: (res['mode'] ?? 'put').toString(),
      url: (res['url'] ?? '').toString(),
      s3Key: (res['s3Key'] ?? '').toString(),
    );
  }

  Future<void> uploadPdfBytes(String url, Uint8List bytes) async {
    final putRes = await http.put(
      Uri.parse(url),
      headers: {'Content-Type': 'application/pdf'},
      body: bytes,
    );
    if (putRes.statusCode < 200 || putRes.statusCode >= 300) {
      throw Exception('Failed to store PDF (${putRes.statusCode}).');
    }
  }

  Future<Uint8List?> downloadBytes(String url) async {
    if (url.isEmpty) return null;
    final res = await http.get(Uri.parse(url));
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return res.bodyBytes;
    }
    return null;
  }

  /// Dispatches a 7-day withoutPhotos Rx link via the server stub sender.
  Future<String> sendPatientRxLink({
    required String visitId,
    String channel = 'WhatsApp',
  }) async {
    const doc = r'''
      mutation SendRxLink($visitId: String!, $channel: String!) {
        sendPatientRxLink(visitId: $visitId, channel: $channel)
      }
    ''';
    final res =
        await _client.mutate(
              'sendPatientRxLink',
              doc,
              variables: {'visitId': visitId, 'channel': channel},
            )
            as Map<String, dynamic>;
    final log = res['messageLog'] as Map<String, dynamic>?;
    return (log?['status'] ?? 'sent').toString();
  }
}
