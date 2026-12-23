import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// The permission calls the app makes, behind an interface so tests can
/// fake them (ExecPlan `ws7-store-readiness.md`, W2).
abstract class PermissionGate {
  Future<PermissionStatus> status(Permission permission);
  Future<PermissionStatus> request(Permission permission);
}

/// [PermissionGate] over `permission_handler`.
class PluginPermissionGate implements PermissionGate {
  const PluginPermissionGate();

  @override
  Future<PermissionStatus> status(Permission permission) => permission.status;

  @override
  Future<PermissionStatus> request(Permission permission) =>
      permission.request();
}

final permissionGateProvider = Provider<PermissionGate>(
  (ref) => const PluginPermissionGate(),
);

/// Asks for the camera. True when the app may use it.
///
/// Android: when the camera is not granted, a [PermissionRationaleDialog]
/// (ARB `permissionCameraRationale`) shows before the system prompt.
/// "Not now" returns false with no system prompt. An Android status check
/// cannot tell "never asked" from "denied for good" (both are `denied`), so
/// the dialog shows for each request; a request that Android answers with
/// no prompt returns false. Other platforms ask at once: on iOS the system
/// prompt carries the `Info.plist` text.
Future<bool> requestCameraWithRationale(
  BuildContext context,
  PermissionGate gate,
) => _request(context, gate, Permission.camera);

Future<bool> requestLocationWithRationale(
  BuildContext context,
  PermissionGate gate,
) => _request(context, gate, Permission.locationWhenInUse);

Future<bool> _request(
  BuildContext context,
  PermissionGate gate,
  Permission permission,
) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    final status = await gate.status(permission);
    if (status.isGranted || status.isLimited) return true;
    if (status.isRestricted) return false;
    if (!context.mounted) return false;
    final l = AppLocalizations.of(context);
    final proceed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PermissionRationaleDialog(
        title: permission == Permission.camera
            ? l.permissionRationaleTitle
            : l.permissionLocationTitle,
        message: permission == Permission.camera
            ? l.permissionCameraRationale
            : l.permissionLocationRationale,
      ),
    );
    if (proceed != true || !context.mounted) return false;
  }
  final result = await gate.request(permission);
  return result.isGranted || result.isLimited;
}

/// Why the app needs a permission, before the system prompt. Pops true for
/// "Continue" and false for "Not now".
class PermissionRationaleDialog extends StatelessWidget {
  const PermissionRationaleDialog({
    super.key,
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      backgroundColor: AppColors.surfaceRaised,
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          key: const Key('permission-rationale-not-now'),
          onPressed: () => Navigator.pop(context, false),
          child: Text(l.permissionRationaleNotNow),
        ),
        TextButton(
          key: const Key('permission-rationale-continue'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(l.permissionRationaleContinue),
        ),
      ],
    );
  }
}
