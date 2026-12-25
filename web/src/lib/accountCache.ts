import { queryClient } from './queryClientInstance';
import { purgeAccountStorage } from './accountStorage';

/**
 * Drop everything cached for the signed-in account: the TanStack Query cache
 * (server data of that account) and the account-scoped browser storage. Call it
 * on sign-out and when the signed-in account changes.
 *
 * Queries with `meta.public` hold nothing of the account and stay: a page that
 * waits for a removed query can wait for ever.
 */
export function purgeAccountCaches(): void {
  queryClient.removeQueries({ predicate: query => !query.meta?.public });
  queryClient.getMutationCache().clear();
  purgeAccountStorage();
}
