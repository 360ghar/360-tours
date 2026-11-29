import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/models/api_dtos.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';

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
    final properties = ref.watch(myPropertiesProvider);
    return properties.when(
      loading: () => _field(const [], loading: true),
      error: (_, _) => const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text(
          'Could not load your properties. The tour stays unlinked.',
          style: TextStyle(color: AppColors.inkDim),
        ),
      ),
      data: (list) => list.isEmpty ? const SizedBox.shrink() : _field(list),
    );
  }

  Widget _field(List<PropertySummaryDto> list, {bool loading = false}) =>
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: DropdownButtonFormField<int?>(
          key: const Key('property-picker'),
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Linked property',
            hintText: loading ? 'Loading properties…' : null,
          ),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('Unlinked')),
            for (final p in list)
              DropdownMenuItem<int?>(
                value: p.id,
                child: Text(p.title, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: loading ? null : onChanged,
        ),
      );
}
