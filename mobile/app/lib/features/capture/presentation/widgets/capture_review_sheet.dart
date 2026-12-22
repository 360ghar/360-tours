import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/api_dtos.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';
import 'property_picker.dart';

/// Post-capture: name the scan and hand it to stitching + upload.
///
/// Property preselect (a "Create 360 tour" deep link): the sheet starts on
/// [initialPropertyId]. While the property list loads, Save is disabled only
/// when [initialPropertyId] is set; without it, Save stays enabled (users
/// often capture offline). When the list loads without that id, or fails to
/// load, the tour stays unlinked and the sheet says so.
class CaptureReviewSheet extends ConsumerStatefulWidget {
  const CaptureReviewSheet({
    super.key,
    required this.framePaths,
    required this.missingCount,
    required this.lowQualityCount,
    this.intoAssetId,
    this.initialPropertyId,
    required this.onSave,
    this.onRetakeMissing,
  });

  final List<String> framePaths;

  /// Plan targets with no frame (skipped angles).
  final int missingCount;

  /// Frames accepted with the low-quality flag.
  final int lowQualityCount;

  /// When set, the scan becomes a room of this asset: no property picker.
  final String? intoAssetId;

  /// Property to link a new tour to; ignored for a room.
  final int? initialPropertyId;

  /// Gets the typed name (may be empty) and the linked property id.
  final Future<void> Function(String name, int? propertyId) onSave;

  final VoidCallback? onRetakeMissing;

  @override
  ConsumerState<CaptureReviewSheet> createState() => _CaptureReviewSheetState();
}

class _CaptureReviewSheetState extends ConsumerState<CaptureReviewSheet> {
  final _name = TextEditingController();
  bool _saving = false;
  late int? _propertyId = widget.intoAssetId == null
      ? widget.initialPropertyId
      : null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _picksProperty => widget.intoAssetId == null;

  /// True only before the first result of the property list. Riverpod
  /// retries a failed load (an `Exception`) with back-off; during a retry
  /// the value is loading again but [AsyncValue.hasError] stays true, so a
  /// retry counts as failed here, not as pending.
  static bool _firstLoadPending(AsyncValue<List<PropertySummaryDto>> list) =>
      !list.hasValue && !list.hasError;

  /// The property id that a save links, from the current list state. An id
  /// that is not in the loaded list, or any id after a load error, links
  /// nothing. Derived on each build and save, so a list that was already
  /// loaded when the sheet opened follows the same rule.
  int? _effectivePropertyId(AsyncValue<List<PropertySummaryDto>> list) {
    final id = _propertyId;
    if (!_picksProperty || id == null) return null;
    // A failed refresh keeps the old list as its value: the error wins.
    if (list.hasError) return null;
    if (list.hasValue) {
      return list.requireValue.any((p) => p.id == id) ? id : null;
    }
    return id;
  }

  /// True while the preselected id is still the choice but is not usable:
  /// the list loaded without it, or the list did not load.
  bool _preselectDropped(AsyncValue<List<PropertySummaryDto>> list) {
    final initial = widget.initialPropertyId;
    if (!_picksProperty || initial == null || _propertyId != initial) {
      return false;
    }
    if (list.hasError) return true;
    if (list.hasValue) {
      return !list.requireValue.any((p) => p.id == initial);
    }
    return false;
  }

  Future<void> _save() async {
    final propertyId = _picksProperty
        ? _effectivePropertyId(ref.read(myPropertiesProvider))
        : null;
    setState(() => _saving = true);
    try {
      await widget.onSave(_name.text, propertyId);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final frames = widget.framePaths;
    final missing = widget.missingCount;
    final lowQuality = widget.lowQualityCount;
    final AsyncValue<List<PropertySummaryDto>> list = _picksProperty
        ? ref.watch(myPropertiesProvider)
        : const AsyncData(<PropertySummaryDto>[]);
    final waitForList =
        _picksProperty &&
        widget.initialPropertyId != null &&
        _firstLoadPending(list);
    // An opaque light surface: both capture screens show the sheet on a
    // black page, and the theme's text and Save button are dark.
    return Material(
      color: AppColors.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Text(
                l.captureReviewShotsCaptured(frames.length),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l.captureReviewIntro,
                style: const TextStyle(color: AppColors.inkDim),
              ),
              if (missing > 0) ...[
                const SizedBox(height: 12),
                CaptureWarningChip(
                  icon: Icons.error_outline,
                  text: l.captureReviewSkipped(missing),
                ),
              ],
              if (lowQuality > 0) ...[
                const SizedBox(height: 8),
                CaptureWarningChip(
                  icon: Icons.warning_amber_rounded,
                  text: l.captureReviewLowQuality(lowQuality),
                ),
              ],
              if (missing == 0 && lowQuality == 0) ...[
                const SizedBox(height: 12),
                CaptureWarningChip(
                  icon: Icons.check_circle_outline,
                  iconColor: AppColors.success,
                  positive: true,
                  text: l.captureReviewAllGood(frames.length),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: 84,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: frames.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(frames[i]),
                      width: 84,
                      height: 84,
                      fit: BoxFit.cover,
                      // A frame file that is gone shows an empty tile, not an
                      // error.
                      errorBuilder: (_, _, _) => const SizedBox.square(
                        dimension: 84,
                        child: ColoredBox(color: AppColors.surface),
                      ),
                    ),
                  ),
                ),
              ),
              if (missing > 0 && widget.onRetakeMissing != null) ...[
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: widget.onRetakeMissing,
                  icon: const Icon(Icons.replay),
                  label: Text(l.captureReviewRetakeMissing(missing)),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                // The backend rejects a name over 255 code points, and `clampName`
                // counts the same way. `maxLength` counts grapheme clusters, so an
                // emoji-heavy name would pass it and be cut silently on save.
                inputFormatters: [
                  TextInputFormatter.withFunction(
                    (oldValue, newValue) =>
                        newValue.text.runes.length <= kMaxNameLength
                        ? newValue
                        : oldValue,
                  ),
                ],
                decoration: InputDecoration(
                  hintText: l.captureReviewNameHint,
                  counterText: '',
                ),
                onSubmitted: (_) {
                  if (!_saving && !waitForList) _save();
                },
              ),
              // A room joins a tour that already exists: only a new tour links.
              if (_picksProperty) ...[
                PropertyPicker(
                  value: _effectivePropertyId(list),
                  onChanged: (id) => setState(() => _propertyId = id),
                ),
                if (_preselectDropped(list))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      l.captureReviewPropertyNotInList,
                      style: const TextStyle(color: AppColors.inkDim),
                    ),
                  ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('capture-review-save'),
                  onPressed: _saving || waitForList ? null : _save,
                  child: Text(
                    _saving ? l.captureReviewSaving : l.captureReviewSave,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One-line status chip of the review sheet (skipped, low quality, all good).
class CaptureWarningChip extends StatelessWidget {
  const CaptureWarningChip({
    super.key,
    required this.icon,
    required this.text,
    this.iconColor,
    this.positive = false,
  });

  final IconData icon;
  final String text;
  final Color? iconColor;

  /// Positive (informational) chips use a neutral container instead of the
  /// error container.
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: positive
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6)
            : theme.colorScheme.errorContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: iconColor ?? theme.colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.inkDim,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
