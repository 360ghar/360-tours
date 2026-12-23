import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/permissions/media_consent.dart';
import '../../../core/providers.dart';
import '../../../l10n/app_localizations.dart';
import '../data/capture_providers.dart';

/// An account change drops the old subtree, preview and consent together.
final _owners = StreamProvider.autoDispose<String?>(
  (ref) => ref
      .watch(authRepositoryProvider)
      .authStateChanges()
      .map((user) => user?.id)
      .distinct(),
);

class CaptureAccess extends ConsumerWidget {
  const CaptureAccess({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(_owners);
    final owner = ref.watch(authRepositoryProvider).currentUser?.id;
    if (owner == null || owner.trim().isEmpty) return const SizedBox.shrink();
    return _Access(key: ValueKey(owner), child: child);
  }
}

class _Access extends ConsumerStatefulWidget {
  const _Access({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<_Access> createState() => _AccessState();
}

enum _Stage { checking, oldCapture, consent, accepted, error }

class _AccessState extends ConsumerState<_Access> {
  _Stage stage = _Stage.checking;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check({bool remove = false}) async {
    if (stage != _Stage.checking) setState(() => stage = _Stage.checking);
    try {
      final sessions = ref.read(captureSessionStoreProvider);
      if (remove) {
        await sessions.removeOwnerless(ref.read(capturesRootProvider));
      }
      final old = await sessions.hasOwnerless();
      if (mounted) {
        setState(() => stage = old ? _Stage.oldCapture : _Stage.consent);
      }
    } on Object {
      if (mounted) setState(() => stage = _Stage.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    void leave() {
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop();
      } else {
        GoRouter.maybeOf(context)?.go('/');
      }
    }

    return switch (stage) {
      _Stage.checking => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      _Stage.oldCapture => MediaConsent(
        title: l.captureOwnerlessTitle,
        paragraphs: [l.captureOwnerlessBody],
        acceptLabel: l.captureOwnerlessRemove,
        declineLabel: l.captureOwnerlessKeep,
        destructive: true,
        accept: () => _check(remove: true),
        decline: () => setState(() => stage = _Stage.consent),
      ),
      _Stage.error => MediaConsent(
        title: l.captureOwnerlessError,
        paragraphs: const [],
        accept: _check,
        acceptLabel: l.captureRetry,
        decline: leave,
      ),
      _Stage.consent => MediaConsent(
        title: l.captureConsentTitle,
        paragraphs: [
          l.captureConsentRights,
          l.captureConsentUpload,
          l.captureConsentPrivacy,
        ],
        accept: () => setState(() => stage = _Stage.accepted),
        decline: leave,
      ),
      _Stage.accepted => widget.child,
    };
  }
}
