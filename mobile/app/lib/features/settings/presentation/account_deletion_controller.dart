import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/providers.dart';
import '../data/local_account_purge.dart';

enum AccountDeletionPhase { idle, deleting, failed, done }

/// State of the account deletion screen. [error] is set in
/// [AccountDeletionPhase.failed] only; the screen maps it to text.
@immutable
class AccountDeletionState {
  const AccountDeletionState({
    this.phase = AccountDeletionPhase.idle,
    this.error,
  });

  final AccountDeletionPhase phase;
  final ApiException? error;
}

final accountDeletionControllerProvider =
    NotifierProvider.autoDispose<
      AccountDeletionController,
      AccountDeletionState
    >(AccountDeletionController.new);

/// Deletes the signed-in account (ExecPlan `ws7-store-readiness.md`,
/// Decision Log "deletion order"):
/// 1. `DELETE /users/me`. On any error the session and the local data stay.
/// 2. On 204: [LocalAccountPurge.purge] (no backend call), then
///    [AccountDeletionPhase.done], then `signOut` (an error is logged).
///
/// The sign-out makes the router leave the screen and dispose this
/// controller, and a 401 elsewhere can do the same earlier. So every
/// dependency is read before the first `await`, the purge and the sign-out
/// always run, and only the state writes check `ref.mounted`.
class AccountDeletionController extends Notifier<AccountDeletionState> {
  @override
  AccountDeletionState build() => const AccountDeletionState();

  Future<void> deleteAccount() async {
    final phase = state.phase;
    if (phase == AccountDeletionPhase.deleting ||
        phase == AccountDeletionPhase.done) {
      return;
    }
    final auth = ref.read(authRepositoryProvider);
    final user = auth.currentUser;
    if (user == null) return; // the router shows sign-in
    final api = ref.read(backendApiProvider);
    final purge = ref.read(localAccountPurgeProvider);

    state = const AccountDeletionState(phase: AccountDeletionPhase.deleting);
    try {
      await api.deleteMyAccount();
    } on Object catch (e) {
      debugPrint('Account deletion failed: $e');
      if (ref.mounted) {
        state = AccountDeletionState(
          phase: AccountDeletionPhase.failed,
          error: e is ApiException ? e : ApiException(message: '$e'),
        );
      }
      return;
    }
    // The account is gone on the server: delete the local data.
    await purge.purge(user.id);
    if (ref.mounted) {
      state = const AccountDeletionState(phase: AccountDeletionPhase.done);
    }
    // The session can expire during the DELETE and another account can
    // sign in: sign out only the deleted account.
    if (auth.currentUser?.id != user.id) return;
    try {
      await auth.signOut();
    } on Object catch (e) {
      debugPrint('Sign-out after account deletion failed: $e');
    }
  }
}
