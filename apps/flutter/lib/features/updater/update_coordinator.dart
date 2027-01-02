import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'github_updater_service.dart';

/// Lifecycle state of the zero-button background auto-updater.
enum UpdateStage {
  idle,
  checking,
  downloading,
  staged,
  restartReady,
  error,
}

enum UpdateNoticeKind {
  downloading,
  staged,
  restartReady,
  packageManagerNotice,
  playManaged,
  error,
}

/// Structured notification event emitted by [UpdateCoordinator] so the app
/// shell can forward updates to `NotificationService` without modal dialogs.
class UpdateNoticeEvent {
  final UpdateNoticeKind kind;
  final String title;
  final String message;
  final String? version;
  final bool isSilent;
  final bool canRestart;

  const UpdateNoticeEvent({
    required this.kind,
    required this.title,
    required this.message,
    this.version,
    this.isSilent = false,
    this.canRestart = false,
  });
}

/// Immutable snapshot of background updater state for passive UI labels
/// (Settings, About, footer restart chip).
class UpdateCoordinatorState {
  final UpdateStage stage;
  final String currentVersion;
  final String? availableVersion;
  final String? releaseNotes;
  final double progress;
  final int receivedBytes;
  final int totalBytes;
  final File? stagedFile;
  final String? stagedSha256;
  final int? stagedSizeBytes;
  final LinuxInstallType linuxInstallType;
  final String distributionFlavor;
  final bool signatureVerified;
  final bool isManagedExternally;
  final DateTime? lastCheckedAt;
  final String? errorMessage;

  const UpdateCoordinatorState({
    required this.stage,
    required this.currentVersion,
    this.availableVersion,
    this.releaseNotes,
    this.progress = 0,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.stagedFile,
    this.stagedSha256,
    this.stagedSizeBytes,
    this.linuxInstallType = LinuxInstallType.unknown,
    this.distributionFlavor = 'direct',
    this.signatureVerified = false,
    this.isManagedExternally = false,
    this.lastCheckedAt,
    this.errorMessage,
  });

  bool get isRestartReady =>
      stage == UpdateStage.restartReady && stagedFile != null;

  bool get isBusy =>
      stage == UpdateStage.checking || stage == UpdateStage.downloading;

  String get passiveStatusLabel {
    if (isManagedExternally) {
      if (distributionFlavor == 'play') {
        return 'Updates managed by Google Play';
      }
      if (linuxInstallType == LinuxInstallType.deb) {
        return availableVersion != null
            ? 'v$availableVersion available via package manager'
            : 'Updates managed by apt/dpkg';
      }
    }
    return switch (stage) {
      UpdateStage.idle => 'Auto-updates enabled',
      UpdateStage.checking => 'Checking in background…',
      UpdateStage.downloading =>
        'Downloading v${availableVersion ?? ''} (${(progress * 100).clamp(0, 100).round()}%)',
      UpdateStage.staged => 'v${availableVersion ?? ''} verified & staged',
      UpdateStage.restartReady =>
        'v${availableVersion ?? ''} staged — restarts on next launch',
      UpdateStage.error => 'Auto-updates enabled',
    };
  }

  UpdateCoordinatorState copyWith({
    UpdateStage? stage,
    String? currentVersion,
    String? availableVersion,
    bool clearAvailableVersion = false,
    String? releaseNotes,
    double? progress,
    int? receivedBytes,
    int? totalBytes,
    File? stagedFile,
    bool clearStagedFile = false,
    String? stagedSha256,
    int? stagedSizeBytes,
    LinuxInstallType? linuxInstallType,
    String? distributionFlavor,
    bool? signatureVerified,
    bool? isManagedExternally,
    DateTime? lastCheckedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return UpdateCoordinatorState(
      stage: stage ?? this.stage,
      currentVersion: currentVersion ?? this.currentVersion,
      availableVersion: clearAvailableVersion
          ? null
          : (availableVersion ?? this.availableVersion),
      releaseNotes: releaseNotes ?? this.releaseNotes,
      progress: progress ?? this.progress,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      stagedFile: clearStagedFile ? null : (stagedFile ?? this.stagedFile),
      stagedSha256:
          clearStagedFile ? null : (stagedSha256 ?? this.stagedSha256),
      stagedSizeBytes:
          clearStagedFile ? null : (stagedSizeBytes ?? this.stagedSizeBytes),
      linuxInstallType: linuxInstallType ?? this.linuxInstallType,
      distributionFlavor: distributionFlavor ?? this.distributionFlavor,
      signatureVerified: signatureVerified ?? this.signatureVerified,
      isManagedExternally: isManagedExternally ?? this.isManagedExternally,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Zero-button headless auto-update coordinator.
///
/// Checks on launch (delayed [initialDelay]) and periodically ([checkInterval])
/// using ETag/304 conditional requests against the signed `update.json` CDN
/// manifest. Silently downloads and cryptographically verifies updates into
/// app-private cache, exposing [stateNotifier] and [notices] without ever
/// showing interrupting modal dialogs.
class UpdateCoordinator extends ChangeNotifier {
  static const Duration defaultInitialDelay = Duration(seconds: 10);
  static const Duration defaultCheckInterval = Duration(hours: 24);

  final GitHubUpdaterService _service;
  final Duration initialDelay;
  final Duration checkInterval;
  final VoidCallback? onRequestExit;

  late final ValueNotifier<UpdateCoordinatorState> stateNotifier;
  final StreamController<UpdateNoticeEvent> _noticeController =
      StreamController<UpdateNoticeEvent>.broadcast();

  Timer? _initialTimer;
  Timer? _periodicTimer;
  CancelToken? _activeCancelToken;
  bool _started = false;
  bool _disposed = false;
  bool _checkInFlight = false;

  UpdateCoordinator({
    GitHubUpdaterService? service,
    String initialVersion = '1.0.4',
    this.initialDelay = defaultInitialDelay,
    this.checkInterval = defaultCheckInterval,
    this.onRequestExit,
  }) : _service = service ?? GitHubUpdaterService() {
    stateNotifier = ValueNotifier<UpdateCoordinatorState>(
      UpdateCoordinatorState(
        stage: UpdateStage.idle,
        currentVersion: normalizeVersionTag(initialVersion),
      ),
    );
  }

  UpdateCoordinatorState get state => stateNotifier.value;

  Stream<UpdateNoticeEvent> get notices => _noticeController.stream;

  GitHubUpdaterService get service => _service;

  void _setState(UpdateCoordinatorState next) {
    if (_disposed) return;
    stateNotifier.value = next;
    notifyListeners();
  }

  void _emitNotice(UpdateNoticeEvent event) {
    if (_disposed || _noticeController.isClosed) return;
    _noticeController.add(event);
  }

  /// Starts background pruning and delayed periodic update checks.
  Future<void> start() async {
    if (_started || _disposed || kIsWeb) return;
    _started = true;

    final currentVersion = await _service.getCurrentVersion();
    final flavor = await _service.getDistributionFlavor();
    final linuxType = await _service.detectLinuxInstallType();
    final lastChecked = await _service.getLastCheckedTime();

    _setState(
      state.copyWith(
        currentVersion: currentVersion,
        distributionFlavor: flavor,
        linuxInstallType: linuxType,
        lastCheckedAt: lastChecked,
        isManagedExternally:
            (_service.currentPlatform == TargetPlatform.android &&
                    flavor == 'play') ||
                linuxType == LinuxInstallType.deb,
      ),
    );

    unawaited(_service.pruneStaleUpdates());

    _initialTimer = Timer(initialDelay, () {
      unawaited(runBackgroundCheck());
    });
    _periodicTimer = Timer.periodic(checkInterval, (_) {
      unawaited(runBackgroundCheck());
    });
  }

  /// Executes a silent background check and, if a newer verified release
  /// matches this platform & install type, downloads and stages it cleanly.
  Future<void> runBackgroundCheck({bool force = false}) async {
    if (_disposed || _checkInFlight || kIsWeb) return;
    if (state.isRestartReady && !force) return;

    _checkInFlight = true;
    final token = CancelToken();
    _activeCancelToken = token;

    _setState(
      state.copyWith(
        stage: UpdateStage.checking,
        clearError: true,
      ),
    );

    try {
      final result = await _service.checkForUpdates(
        force: force,
        currentVersion: state.currentVersion,
        cancelToken: token,
      );

      if (_disposed || token.isCancelled) return;

      if (result.outcome == UpdateCheckOutcome.managedExternally) {
        final isPlay = result.distributionFlavor == 'play';
        _setState(
          state.copyWith(
            stage: UpdateStage.idle,
            availableVersion: result.release?.normalizedVersion,
            linuxInstallType: result.linuxInstallType,
            distributionFlavor: result.distributionFlavor,
            isManagedExternally: true,
            lastCheckedAt: result.checkedAt,
            clearError: true,
          ),
        );
        if (isPlay) {
          _emitNotice(
            const UpdateNoticeEvent(
              kind: UpdateNoticeKind.playManaged,
              title: 'Google Play Updates',
              message: 'InkMD updates automatically through Google Play.',
              isSilent: true,
            ),
          );
        } else if (result.linuxInstallType == LinuxInstallType.deb &&
            result.release != null) {
          _emitNotice(
            UpdateNoticeEvent(
              kind: UpdateNoticeKind.packageManagerNotice,
              title: 'Update Available via APT',
              message:
                  'InkMD v${result.release!.normalizedVersion} is available. Update using your system package manager.',
              version: result.release!.normalizedVersion,
            ),
          );
        }
        return;
      }

      if (result.outcome == UpdateCheckOutcome.error) {
        // Silent on transient check failures so background polling never nags.
        _setState(
          state.copyWith(
            stage: UpdateStage.error,
            errorMessage: result.errorMessage,
          ),
        );
        _emitNotice(
          UpdateNoticeEvent(
            kind: UpdateNoticeKind.error,
            title: 'Update Check Failed',
            message: result.errorMessage ?? 'Unable to reach update server.',
            isSilent: true,
          ),
        );
        return;
      }

      if (result.outcome != UpdateCheckOutcome.updateAvailable ||
          result.release == null ||
          result.matchedAsset == null) {
        _setState(
          state.copyWith(
            stage: UpdateStage.idle,
            lastCheckedAt: result.checkedAt,
            linuxInstallType: result.linuxInstallType,
            distributionFlavor: result.distributionFlavor,
            clearError: true,
          ),
        );
        return;
      }

      final release = result.release!;
      final asset = result.matchedAsset!;

      _setState(
        state.copyWith(
          stage: UpdateStage.downloading,
          availableVersion: release.normalizedVersion,
          releaseNotes: release.body,
          progress: 0,
          receivedBytes: 0,
          totalBytes: asset.sizeBytes,
          signatureVerified: result.signatureVerified,
          linuxInstallType: result.linuxInstallType,
          distributionFlavor: result.distributionFlavor,
          lastCheckedAt: result.checkedAt,
          clearError: true,
        ),
      );
      _emitNotice(
        UpdateNoticeEvent(
          kind: UpdateNoticeKind.downloading,
          title: 'Downloading Update',
          message:
              'Fetching InkMD v${release.normalizedVersion} in background…',
          version: release.normalizedVersion,
          isSilent: true,
        ),
      );

      final verified = await _service.downloadAndStageAsset(
        release: release,
        asset: asset,
        cancelToken: token,
        onStage: (dlStage) {
          if (_disposed || token.isCancelled) return;
          if (dlStage == UpdateDownloadStage.verifiedAndReady) {
            _setState(state.copyWith(stage: UpdateStage.staged, progress: 1.0));
          }
        },
        onProgress: (progress) {
          if (_disposed || token.isCancelled) return;
          _setState(
            state.copyWith(
              stage: UpdateStage.downloading,
              progress: progress.ratio,
              receivedBytes: progress.receivedBytes,
              totalBytes: progress.totalBytes,
            ),
          );
        },
      );

      if (_disposed || token.isCancelled) return;

      _setState(
        state.copyWith(
          stage: UpdateStage.restartReady,
          progress: 1.0,
          receivedBytes: verified.sizeBytes,
          totalBytes: verified.sizeBytes,
          stagedFile: verified.file,
          stagedSha256: verified.sha256Hex,
          stagedSizeBytes: verified.sizeBytes,
          signatureVerified: verified.signatureVerified,
          clearError: true,
        ),
      );

      _emitNotice(
        UpdateNoticeEvent(
          kind: UpdateNoticeKind.restartReady,
          title: 'Update Ready',
          message:
              'InkMD v${release.normalizedVersion} is ready — restart to apply.',
          version: release.normalizedVersion,
          canRestart: true,
        ),
      );
    } on DownloadCancelledException {
      if (!_disposed) {
        _setState(state.copyWith(stage: UpdateStage.idle, clearError: true));
      }
    } catch (e) {
      if (!_disposed) {
        _setState(
          state.copyWith(
            stage: UpdateStage.error,
            errorMessage: e.toString().replaceFirst('Bad state: ', ''),
          ),
        );
        _emitNotice(
          UpdateNoticeEvent(
            kind: UpdateNoticeKind.error,
            title: 'Update Staging Failed',
            message: e.toString().replaceFirst('Bad state: ', ''),
            isSilent: true,
          ),
        );
      }
    } finally {
      if (identical(_activeCancelToken, token)) {
        _activeCancelToken = null;
      }
      _checkInFlight = false;
    }
  }

  /// Applies the already-verified staged update after a final TOCTOU SHA-256
  /// re-check. On desktop, triggers [onRequestExit] after launching the atomic
  /// swap or silent installer waiter.
  Future<bool> applyStagedUpdateAndRestart() async {
    final file = state.stagedFile;
    final sha = state.stagedSha256;
    if (file == null || sha == null) return false;

    try {
      if (_service.currentPlatform == TargetPlatform.android) {
        return await _service.launchAndroidInstaller(
          file,
          expectedSha256: sha,
          expectedSizeBytes: state.stagedSizeBytes,
        );
      }

      final launched = await _service.launchDesktopInstaller(
        file,
        expectedSha256: sha,
        expectedSizeBytes: state.stagedSizeBytes,
      );
      if (launched) {
        onRequestExit?.call();
      }
      return launched;
    } catch (e) {
      _setState(
        state.copyWith(
          stage: UpdateStage.error,
          errorMessage: e.toString().replaceFirst('Bad state: ', ''),
        ),
      );
      return false;
    }
  }

  /// Convenience hook for desktop window close events: silently installs a
  /// verified staged update when the user quits InkMD.
  Future<void> applyOnAppExitIfReady() async {
    if (!state.isRestartReady) return;
    if (_service.currentPlatform == TargetPlatform.android) return;
    await applyStagedUpdateAndRestart();
  }

  @override
  void dispose() {
    _disposed = true;
    _initialTimer?.cancel();
    _periodicTimer?.cancel();
    _activeCancelToken?.cancel();
    unawaited(_noticeController.close());
    stateNotifier.dispose();
    super.dispose();
  }
}
