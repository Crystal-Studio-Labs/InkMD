import 'package:flutter/material.dart';
import '../../core/theme.dart';
import 'github_updater_service.dart';

/// Deprecated passive status shim replacing the legacy interactive download
/// modal (`Install APK` / `Launch Setup Wizard` buttons removed in v1.0.4).
@Deprecated('Updates now stage silently via UpdateCoordinator.')
Future<void> showDownloadProgressModal({
  required BuildContext context,
  required InkThemeSpec themeSpec,
  required GitHubUpdaterService updaterService,
  required GitHubRelease release,
  required ReleaseAsset asset,
}) async {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.showSnackBar(
    SnackBar(
      content: Text(
        'Downloading InkMD v${release.normalizedVersion} silently in the background.',
      ),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
    ),
  );
}
