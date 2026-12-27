// File: lib/core/network/connectivity_provider.dart
// Purpose: Exposes live network connectivity status so every screen can show
// an explicit offline state when the device has no internet connection.
// Used by: lib/core/widgets/state_views.dart and feature pages.
// Security note: No sensitive data is read or logged.

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Streams whether the device currently has any network interface (Wi-Fi/mobile/ethernet).
final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  final initial = await connectivity.checkConnectivity();
  yield !initial.contains(ConnectivityResult.none);

  await for (final results in connectivity.onConnectivityChanged) {
    yield !results.contains(ConnectivityResult.none);
  }
});
