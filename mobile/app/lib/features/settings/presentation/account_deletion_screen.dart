import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import 'account_deletion_controller.dart';

/// `/settings/delete-account`: what deletion does, a confirm step, progress,
/// and an error with retry (ExecPlan `ws7-store-readiness.md`, W2). The text
/// promises nothing about published tours (Decision Log "confirm text").
class AccountDeletionScreen extends ConsumerWidget {
  const AccountDeletionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(accountDeletionControllerProvider);
    final busy = state.phase == AccountDeletionPhase.deleting;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.accountDeleteTitle),
          automaticallyImplyLeading: !busy,
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: switch (state.phase) {
              AccountDeletionPhase.deleting => [_Progress(l)],
              AccountDeletionPhase.done => [_Done(l)],
              AccountDeletionPhase.idle || AccountDeletionPhase.failed =>
                _explanation(context, ref, l, state),
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _explanation(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
    AccountDeletionState state,
  ) {
    final failed = state.phase == AccountDeletionPhase.failed;
    final controller = ref.read(accountDeletionControllerProvider.notifier);
    return [
      Text(l.accountDeleteIntro, style: const TextStyle(fontSize: 16)),
      const SizedBox(height: 12),
      for (final line in [
        l.accountDeleteAllApps,
        l.accountDeleteSignIn,
        l.accountDeletePersonalDetails,
        l.accountDeleteLocalCaptures,
      ])
        _Bullet(line),
      const SizedBox(height: 12),
      Text(
        l.accountDeleteCannotUndo,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      if (failed) ...[
        const SizedBox(height: 20),
        _ErrorCard(
          message: accountDeletionErrorText(l, state.error),
          kept: l.accountDeleteErrorKept,
        ),
      ],
      const SizedBox(height: 28),
      FilledButton(
        key: const Key('account-delete-button'),
        style: FilledButton.styleFrom(backgroundColor: AppColors.dangerStrong),
        // The user confirmed before the first try; a retry does not ask again.
        onPressed: failed
            ? controller.deleteAccount
            : () async {
                if (await _confirm(context, l)) {
                  await controller.deleteAccount();
                }
              },
        child: Text(failed ? l.accountDeleteRetry : l.accountDeleteButton),
      ),
    ];
  }

  Future<bool> _confirm(BuildContext context, AppLocalizations l) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceRaised,
        title: Text(l.accountDeleteConfirmTitle),
        content: Text(l.accountDeleteConfirmBody),
        actions: [
          TextButton(
            key: const Key('account-delete-cancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.accountDeleteCancel),
          ),
          TextButton(
            key: const Key('account-delete-confirm'),
            style: TextButton.styleFrom(foregroundColor: AppColors.dangerStrong),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.accountDeleteConfirmAction),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }
}

/// The text for a failed deletion: 503 (the server asks for a retry), no
/// response, or any other error. Server text is never shown.
String accountDeletionErrorText(AppLocalizations l, ApiException? error) {
  if (error?.statusCode == 503) return l.accountDeleteErrorUnavailable;
  if (error?.isNetwork ?? false) return l.accountDeleteErrorOffline;
  return l.accountDeleteErrorFailed;
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('•  ', style: TextStyle(color: AppColors.inkDim)),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.kept});

  final String message;
  final String kept;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.danger.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: const TextStyle(color: AppColors.dangerStrong)),
        const SizedBox(height: 6),
        Text(kept, style: const TextStyle(color: AppColors.inkDim)),
      ],
    ),
  );
}

class _Progress extends StatelessWidget {
  const _Progress(this.l);

  final AppLocalizations l;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 80),
    child: Column(
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(l.accountDeleteProgress),
      ],
    ),
  );
}

/// Normally visible only for a moment: the sign-out makes the router open
/// the sign-in screen. The button is for a sign-out that failed.
class _Done extends ConsumerWidget {
  const _Done(this.l);

  final AppLocalizations l;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(top: 80),
    child: Column(
      children: [
        const Icon(Icons.check_circle_outline, size: 48),
        const SizedBox(height: 16),
        Text(l.accountDeleteDone, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        TextButton(
          key: const Key('account-delete-sign-out'),
          onPressed: () async {
            try {
              await ref.read(authRepositoryProvider).signOut();
            } on Object catch (e) {
              debugPrint('Sign-out failed: $e');
            }
          },
          child: Text(l.accountDeleteSignOut),
        ),
      ],
    ),
  );
}
