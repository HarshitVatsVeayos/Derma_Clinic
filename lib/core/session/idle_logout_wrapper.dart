// File: lib/core/session/idle_logout_wrapper.dart
// Purpose: Tracks user pointer and keyboard activity and automatically signs out
// after 15 minutes of inactivity.
// Used by: lib/main.dart wrapping the authenticated app router.
// Security note: Protects clinic terminals from unattended open sessions.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/domain/auth_user.dart';
import '../../features/auth/presentation/auth_controller.dart';

/// Wraps [child] and resets a 15-minute inactivity timer on user interaction.
class IdleLogoutWrapper extends ConsumerStatefulWidget {
  const IdleLogoutWrapper({
    super.key,
    required this.child,
    this.idleDuration = const Duration(minutes: 15),
  });

  final Widget child;
  final Duration idleDuration;

  @override
  ConsumerState<IdleLogoutWrapper> createState() => _IdleLogoutWrapperState();
}

class _IdleLogoutWrapperState extends ConsumerState<IdleLogoutWrapper> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _resetTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Restarts the 15-minute idle countdown whenever the user interacts.
  void _resetTimer() {
    _timer?.cancel();
    _timer = Timer(widget.idleDuration, _handleIdleTimeout);
  }

  /// Signs out if the user is still authenticated when the idle timer fires.
  void _handleIdleTimeout() {
    final auth = ref.read(authControllerProvider);
    if (auth.status == AuthStatus.authenticated) {
      ref
          .read(authControllerProvider.notifier)
          .signOut(
            reason: 'Signed out automatically after 15 minutes of inactivity.',
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetTimer(),
      onPointerMove: (_) => _resetTimer(),
      child: Focus(
        onKeyEvent: (_, __) {
          _resetTimer();
          return KeyEventResult.ignored;
        },
        child: widget.child,
      ),
    );
  }
}
