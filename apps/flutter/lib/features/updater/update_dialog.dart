import 'package:flutter/material.dart';
import '../../core/theme.dart';
import 'github_updater_service.dart';
import 'update_coordinator.dart';

/// Non-blocking passive footer chip shown only once a verified update has been
/// staged silently in the background. Zero interrupting modal dialogs.
class UpdateReadyChip extends StatelessWidget {
  final InkThemeSpec themeSpec;
  final UpdateCoordinatorState state;
  final VoidCallback onRestart;

  const UpdateReadyChip({
    super.key,
    required this.themeSpec,
    required this.state,
    required this.onRestart,
  });

  @override
  Widget build(BuildContext context) {
    if (!state.isRestartReady || state.availableVersion == null) {
      return const SizedBox.shrink();
    }
    return Material(
      color: themeSpec.surface,
      borderRadius: BorderRadius.circular(20),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onRestart,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: themeSpec.accent.withAlpha(110)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.system_update_alt, size: 15, color: themeSpec.accent),
              const SizedBox(width: 6),
              Text(
                'Update v${state.availableVersion} ready — Restart',
                style: TextStyle(
                  color: themeSpec.heading,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Deprecated no-op shim retained only until app shell finishes migrating to
/// [UpdateCoordinator] + [UpdateReadyChip]. Never pops an interrupting modal.
@Deprecated('Use UpdateCoordinator and passive UpdateReadyChip instead.')
Future<void> showGitHubUpdateDialog({
  required BuildContext context,
  required InkThemeSpec themeSpec,
  required GitHubUpdaterService updaterService,
  required GitHubRelease release,
  ReleaseAsset? matchedAsset,
}) async {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.showSnackBar(
    SnackBar(
      content:
          Text('InkMD v${release.normalizedVersion} is staged in background.'),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 4),
    ),
  );
}
