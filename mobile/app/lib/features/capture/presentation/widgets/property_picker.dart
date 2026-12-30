import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/api_dtos.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';

/// The caller's listings (`GET /properties/me`, all pages).
final myPropertiesProvider =
    FutureProvider.autoDispose<List<PropertySummaryDto>>(
      (ref) => ref.watch(backendApiProvider).getMyProperties(),
    );

/// Optional listing for a new tour. Reports the picked id, or null for
/// "Unlinked". Hidden when the user owns no listing.
class PropertyPicker extends ConsumerWidget {
  const PropertyPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final properties = ref.watch(myPropertiesProvider);
    return properties.when(
      loading: () => _field(l, const [], loading: true),
      error: (_, _) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          l.capturePropertyLoadFailed,
          style: const TextStyle(color: AppColors.inkDim),
        ),
      ),
      data: (list) => list.isEmpty ? const SizedBox.shrink() : _field(l, list),
    );
  }

  Widget _field(
    AppLocalizations l,
    List<PropertySummaryDto> list, {
    bool loading = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 16),
    // One node, so a screen reader reads the label with the dropdown.
    child: MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Above the field: a floating label would straddle the edge of the
          // borderless fill.
          Text(
            l.capturePropertyLabel,
            style: const TextStyle(color: AppColors.inkDim, fontSize: 13),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<int?>(
            key: const Key('property-picker'),
            // The dropdown asserts that its value is one of its items: an id that
            // is not in the list (or any id while the list loads) shows as null.
            initialValue: list.any((p) => p.id == value) ? value : null,
            isExpanded: true,
            decoration: InputDecoration(
              hintText: loading ? l.capturePropertyLoading : null,
            ),
            items: [
              // While loading, no item: the dropdown then shows the loading hint
              // (with an "Unlinked" item it would show that item instead).
              if (!loading)
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text(l.capturePropertyUnlinked),
                ),
              for (final p in list)
                DropdownMenuItem<int?>(
                  value: p.id,
                  child: Text(p.title, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: loading ? null : onChanged,
          ),
        ],
      ),
    ),
  );
}
