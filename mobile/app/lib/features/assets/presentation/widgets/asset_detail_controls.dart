import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Honest, step-specific progress: real byte/percent data when the backend
/// or dio provides it, otherwise an indeterminate bar with the step message.
class AssetProgressCard extends StatelessWidget {
  const AssetProgressCard({
    super.key,
    required this.label,
    required this.fraction,
    required this.detail,
  });

  final String label;
  final double fraction;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                detail,
                style: const TextStyle(color: AppColors.inkDim, fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: fraction > 0 && fraction < 1 ? fraction : null,
            backgroundColor: AppColors.surface,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
          ),
        ],
      ),
    );
  }
}

class AssetBanner extends StatelessWidget {
  const AssetBanner({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.actions,
    this.detail,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? detail;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(
              detail!,
              style: const TextStyle(color: AppColors.inkDim, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ),
    );
  }
}

class AssetAction extends StatelessWidget {
  const AssetAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
    this.disabledHint,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;
  final String? disabledHint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: enabled ? onTap : null,
        enabled: enabled,
        tileColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: Icon(
          icon,
          color: enabled ? AppColors.ink : AppColors.inkFaint,
          size: 24,
        ),
        title: Text(
          label,
          style: TextStyle(
            color: enabled ? AppColors.ink : AppColors.inkFaint,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
        subtitle: enabled || disabledHint == null
            ? null
            : Text(
                disabledHint!,
                style: const TextStyle(
                  color: AppColors.inkFaint,
                  fontSize: 12.5,
                ),
              ),
        trailing: Icon(
          Icons.chevron_right,
          color: enabled ? AppColors.inkDim : AppColors.inkFaint,
        ),
      ),
    );
  }
}
