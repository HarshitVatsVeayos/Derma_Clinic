// File: lib/core/data/graphql_client.dart
// Purpose: Centralizes AppSync GraphQL calls through AmplifyAPI so feature
// repositories never duplicate request/error parsing logic.
// Used by: lib/features/*/data/*_repository.dart ONLY (never by screens).
// Security note: Never logs GraphQL variables, patient names, tokens, or diagnoses.

import 'dart:convert';
import 'package:amplify_flutter/amplify_flutter.dart';

/// Shared helper for executing custom AppSync queries and mutations.
class AppSyncClient {
  /// Executes a GraphQL query against AppSync and returns the decoded JSON payload
  /// for [fieldName].
  ///
  /// Throws [Exception] with a user-safe message if AppSync returns GraphQL errors
  /// or a network failure occurs.
  Future<dynamic> query(
    String fieldName,
    String document, {
    Map<String, dynamic> variables = const {},
  }) async {
    final request = GraphQLRequest<String>(
      document: document,
      variables: variables,
    );
    final response = await Amplify.API.query(request: request).response;
    return _unwrapResponse(fieldName, response);
  }

  /// Executes a GraphQL mutation against AppSync and returns the decoded JSON payload
  /// for [fieldName].
  ///
  /// Throws [Exception] with a user-safe message if AppSync returns GraphQL errors.
  Future<dynamic> mutate(
    String fieldName,
    String document, {
    Map<String, dynamic> variables = const {},
  }) async {
    final request = GraphQLRequest<String>(
      document: document,
      variables: variables,
    );
    final response = await Amplify.API.mutate(request: request).response;
    return _unwrapResponse(fieldName, response);
  }

  /// Validates [response], extracts [fieldName], and decodes AWSJSON strings.
  dynamic _unwrapResponse(String fieldName, GraphQLResponse<String> response) {
    if (response.hasErrors) {
      final msg = response.errors.map((e) => e.message).join(' ');
      throw Exception(_friendlyServerError(msg));
    }
    final raw = response.data;
    if (raw == null) return null;

    final map = jsonDecode(raw) as Map<String, dynamic>;
    final value = map[fieldName];
    if (value is String) {
      return jsonDecode(value);
    }
    return value;
  }

  /// Converts raw Lambda/AppSync error strings into clean user-facing messages.
  String _friendlyServerError(String raw) {
    if (raw.contains('Unauthorized')) {
      return 'Your session has expired. Please sign in again.';
    }
    if (raw.contains('Forbidden')) {
      return 'You do not have permission to perform this action.';
    }
    if (raw.contains('ValidationError:')) {
      return raw.split('ValidationError:').last.trim();
    }
    if (raw.contains('NotFound:')) {
      return raw.split('NotFound:').last.trim();
    }
    if (raw.contains('Conflict:')) {
      return raw.split('Conflict:').last.trim();
    }
    return 'Request failed. Please check your connection and try again.';
  }
}
