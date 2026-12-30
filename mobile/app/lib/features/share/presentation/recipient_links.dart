import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../core/api/api_client.dart';
import '../../../core/models/models.dart';
import '../../../core/models/recipient_link.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../assets/presentation/asset_providers.dart';

/// A fresh request ID belongs to one explicit share action. Retain it on
/// transport failure so a lost response cannot mint a second recipient URL.
class RecipientLinks extends ConsumerStatefulWidget {
  const RecipientLinks({super.key, required this.asset});
  final ScanAsset asset;
  @override
  ConsumerState<RecipientLinks> createState() => _RecipientLinksState();
}

class _RecipientLinksState extends ConsumerState<RecipientLinks> {
  String? requestId;
  bool busy = false;
  List<RecipientLink>? links;
  bool get current =>
      mounted &&
      ref.read(authRepositoryProvider).currentUser?.id == widget.asset.ownerId;
  Future<void> run({bool send = false, String? revoke}) async {
    if (busy || !current) return;
    final asset = widget.asset;
    final tour = asset.remoteTourId!;
    final api = ref.read(backendApiProvider);
    setState(() => busy = true);
    try {
      await forApiOwner(asset.ownerId, () async {
        if (send) {
          final latest = await ref
              .read(assetRepositoryProvider)
              .getAsset(asset.id);
          if (!current ||
              latest == null ||
              latest.ownerId != asset.ownerId ||
              latest.remoteTourId != tour) {
            return;
          }
          await ref.read(uploadQueueProvider).verifyShare(latest);
          if (!current) return;
          requestId ??= const Uuid().v4();
          final link = await api.createRecipientLink(tour, requestId!);
          if (!current) return;
          requestId = null;
          final uri = Uri(
            scheme: 'whatsapp',
            host: 'send',
            queryParameters: {'text': link.url},
          );
          bool opened = false;
          try {
            opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
          } on Exception {
            opened = false;
          }
          if (!opened && current) {
            final result = await SharePlus.instance.share(
              ShareParams(text: link.url),
            );
            if (mounted &&
                current &&
                result.status == ShareResultStatus.unavailable) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    AppLocalizations.of(context).cloudShareUnavailable,
                  ),
                ),
              );
            }
          }
        } else if (revoke != null) {
          await api.revokeRecipientLink(tour, revoke);
          if (!current) return;
          setState(() => links = links?.where((l) => l.id != revoke).toList());
        }
        if (!current) return;
        final rows = await api.recipientLinks(tour);
        if (current) {
          setState(
            () => links = rows.where((l) => l.revokedAt == null).toList(),
          );
        }
      });
    } on Object {
      if (mounted && current) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not update links. Refresh before trying again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(activeOwnerIdProvider) != widget.asset.ownerId) {
      return const SizedBox.shrink();
    }
    const dim = TextStyle(color: AppColors.inkDim, fontSize: 13);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Links for one recipient', style: dim),
          const SizedBox(height: 6),
          const Text('Opens are counted per link, including forwards.'),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: busy ? null : () => run(send: true),
            icon: const Icon(Icons.send, size: 18),
            label: const Text('Send a new link on WhatsApp'),
          ),
          for (final link in links ?? const <RecipientLink>[])
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_sentAt(context, link.createdAt.toLocal())),
                        Text(
                          link.opens == 1 ? '1 open' : '${link.opens} opens',
                          style: dim,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => run(revoke: link.id),
                    child: const Text('Revoke'),
                  ),
                ],
              ),
            ),
          if (links?.isEmpty == true)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('No active recipient links', style: dim),
            ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: busy ? null : () => run(),
            child: const Text('Refresh recipient links'),
          ),
        ],
      ),
    );
  }

  String _sentAt(BuildContext context, DateTime at) {
    final l = MaterialLocalizations.of(context);
    final time = l.formatTimeOfDay(TimeOfDay.fromDateTime(at));
    return '${l.formatShortDate(at)}, $time';
  }
}
