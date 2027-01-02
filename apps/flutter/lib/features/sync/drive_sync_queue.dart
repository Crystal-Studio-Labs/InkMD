import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/notification_service.dart';
import '../vault/ink_document.dart';
import 'google_drive_sync.dart';

enum SyncBadgeState {
  disconnected,
  idle,
  syncing,
  synced,
  pending,
  error,
}

/// Coalesced debounced instant auto-sync queue for Google Drive.
///
/// - Routine local edits trigger quiet [SyncMode.pushOnly] passes after a
///   2.5s debounce (zero toast spam, never pulls over the active editor).
/// - Launch, resume, and manual sync run full [SyncMode.twoWay] sync.
/// - Mid-sync edits keep the badge [SyncBadgeState.pending] and schedule a
///   follow-up push immediately after the in-flight pass completes.
class DriveSyncQueue extends ChangeNotifier {
  static const String autoSyncPrefsKey = 'inkmd_drive_auto_sync';

  final GoogleDriveSyncService driveService;
  final Duration debounceDuration;
  final Future<List<InkDocument>> Function() getDocuments;
  final Future<void> Function(
    SyncResult result,
    List<InkDocument> snapshotDocs,
  ) onSyncApplied;
  final NotificationService? notifications;
  final void Function(String conflictCopyId)? onOpenConflictCopy;
  final VoidCallback? onReconnectRequested;

  Timer? _debounceTimer;
  SyncBadgeState _badgeState = SyncBadgeState.disconnected;
  bool _isSyncing = false;
  bool _rerunRequested = false;
  bool _pendingFullPull = false;
  bool _autoSyncEnabled = true;
  bool _disposed = false;
  int _pendingCount = 0;
  DateTime? _lastSyncedAt;
  String? _lastError;
  String? _lastStatus;
  final Set<String> _dirtyDocIds = <String>{};
  final Map<String, int> _docDirtyVersions = <String, int>{};

  DriveSyncQueue({
    required this.driveService,
    required this.getDocuments,
    required this.onSyncApplied,
    this.debounceDuration = const Duration(milliseconds: 2500),
    this.notifications,
    this.onOpenConflictCopy,
    this.onReconnectRequested,
  }) {
    _lastSyncedAt = driveService.lastSyncedAt;
    _badgeState = driveService.isConnected
        ? SyncBadgeState.idle
        : SyncBadgeState.disconnected;
  }

  SyncBadgeState get badgeState => _badgeState;
  bool get isSyncing => _isSyncing;
  bool get autoSyncEnabled => _autoSyncEnabled;
  int get pendingCount => _pendingCount;
  Set<String> get dirtyDocIds => Set<String>.unmodifiable(_dirtyDocIds);
  DateTime? get lastSyncedAt => _lastSyncedAt ?? driveService.lastSyncedAt;
  String? get connectedEmail => driveService.connectedEmail;
  String? get lastError => _lastError ?? driveService.lastError;
  String? get lastStatus => _lastStatus ?? driveService.lastStatus;

  Future<void> loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _autoSyncEnabled = prefs.getBool(autoSyncPrefsKey) ?? true;
    } catch (_) {
      _autoSyncEnabled = true;
    }
    refreshBadgeFromService();
  }

  Future<void> setAutoSyncEnabled(bool enabled) async {
    _autoSyncEnabled = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(autoSyncPrefsKey, enabled);
    } catch (_) {}
    if (enabled && _pendingCount > 0 && driveService.isConnected) {
      scheduleSaveSync();
    }
    _safeNotify();
  }

  void refreshBadgeFromService() {
    _lastSyncedAt = driveService.lastSyncedAt;
    if (_isSyncing) {
      _badgeState = SyncBadgeState.syncing;
    } else if (!driveService.isConnected) {
      _badgeState = SyncBadgeState.disconnected;
    } else if (_pendingCount > 0 || _dirtyDocIds.isNotEmpty) {
      _badgeState = SyncBadgeState.pending;
    } else if (_lastSyncedAt != null) {
      _badgeState = SyncBadgeState.synced;
    } else {
      _badgeState = SyncBadgeState.idle;
    }
    _safeNotify();
  }

  void markPendingOffline(int count) {
    _pendingCount = count < 0 ? 0 : count;
    if (driveService.isConnected && !_isSyncing) {
      _badgeState = _pendingCount > 0
          ? SyncBadgeState.pending
          : (_lastSyncedAt != null
              ? SyncBadgeState.synced
              : SyncBadgeState.idle);
    }
    _safeNotify();
  }

  /// Schedules a coalesced debounced [SyncMode.pushOnly] sync after a local save.
  void scheduleSaveSync({String? docId}) {
    if (_disposed) return;
    if (docId != null && docId.isNotEmpty) {
      _dirtyDocIds.add(docId);
      _docDirtyVersions[docId] = (_docDirtyVersions[docId] ?? 0) + 1;
      _pendingCount = _dirtyDocIds.length;
    } else if (_pendingCount == 0) {
      _pendingCount = 1;
    }

    if (!driveService.isConnected) {
      _badgeState = SyncBadgeState.disconnected;
      _safeNotify();
      return;
    }

    if (!_autoSyncEnabled) {
      _badgeState = SyncBadgeState.pending;
      _safeNotify();
      return;
    }

    if (_isSyncing) {
      _rerunRequested = true;
      return;
    }

    _badgeState = SyncBadgeState.pending;
    _safeNotify();

    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      unawaited(
        flushNow(
          interactive: false,
          mode: SyncMode.pushOnly,
          showNotification: true,
        ),
      );
    });
  }

  /// Flushes pending sync work immediately.
  ///
  /// Defaults to [SyncMode.twoWay] for manual Sync, app launch, and resume.
  Future<SyncResult?> flushNow({
    bool interactive = false,
    SyncMode mode = SyncMode.twoWay,
    bool showNotification = true,
  }) async {
    if (_disposed) return null;
    _debounceTimer?.cancel();
    _debounceTimer = null;

    if (!interactive && !driveService.isConnected) {
      _badgeState = SyncBadgeState.disconnected;
      _safeNotify();
      return null;
    }

    if (_isSyncing) {
      _rerunRequested = true;
      if (mode == SyncMode.twoWay) {
        _pendingFullPull = true;
      }
      return null;
    }

    final wasConnected = driveService.isConnected;
    final targetIdsSnapshot = Set<String>.from(_dirtyDocIds);
    final versionsAtStart = Map<String, int>.from(_docDirtyVersions);

    _isSyncing = true;
    _lastError = null;
    _badgeState = SyncBadgeState.syncing;
    _safeNotify();

    SyncResult? result;
    try {
      final snapshotDocs = await getDocuments();
      result = await driveService.runTwoWaySyncWithAutoRefresh(
        snapshotDocs,
        mode: mode,
        targetDocIds: mode == SyncMode.pushOnly && targetIdsSnapshot.isNotEmpty
            ? targetIdsSnapshot
            : null,
      );

      if (result == null) {
        final serviceError = driveService.lastError;
        final authExpired = wasConnected && !driveService.isConnected ||
            isDriveAuthExpiredError(serviceError);
        if (authExpired) {
          _lastError = serviceError ?? 'Google Drive session expired.';
          _lastStatus = 'Drive session expired';
          _badgeState = SyncBadgeState.error;
          if (showNotification) {
            notifications?.notifyAuthExpired(
              onReconnect: onReconnectRequested,
            );
          }
        } else {
          _lastStatus = driveService.lastStatus ?? 'Sign-in cancelled';
          _badgeState = driveService.isConnected
              ? (_pendingCount > 0 || _dirtyDocIds.isNotEmpty
                  ? SyncBadgeState.pending
                  : SyncBadgeState.idle)
              : SyncBadgeState.disconnected;
        }
        return null;
      }

      await onSyncApplied(result, snapshotDocs);
      _lastSyncedAt = result.syncedAt;
      _lastStatus = result.summary;

      if (result.failed > 0) {
        final firstErr = result.errors.isNotEmpty ? result.errors.first : null;
        _lastError = firstErr;
        _pendingCount = result.failed > _dirtyDocIds.length
            ? result.failed
            : _dirtyDocIds.length;
        _badgeState = SyncBadgeState.error;
        if (showNotification) {
          if (isDriveAuthExpiredError(firstErr)) {
            notifications?.notifyAuthExpired(
              onReconnect: onReconnectRequested,
            );
          } else {
            notifications?.notifyDrive(
              title: 'Drive Sync Incomplete',
              message: result.summary,
              severity: NotificationSeverity.warning,
            );
          }
        }
      } else {
        // Clear only doc IDs that were NOT edited again while this sync ran.
        final idsToCheck =
            mode == SyncMode.twoWay ? _dirtyDocIds.toList() : targetIdsSnapshot;
        for (final id in idsToCheck) {
          if (_docDirtyVersions[id] == versionsAtStart[id]) {
            _dirtyDocIds.remove(id);
            _docDirtyVersions.remove(id);
          }
        }

        final hasRemainingDirty = _dirtyDocIds.isNotEmpty || _rerunRequested;
        if (hasRemainingDirty) {
          _pendingCount = _dirtyDocIds.isNotEmpty ? _dirtyDocIds.length : 1;
          _badgeState = SyncBadgeState.pending;
        } else {
          _pendingCount = 0;
          _badgeState = SyncBadgeState.synced;
        }

        // Quiet / smart tiered notifications:
        // - Routine push / up-to-date: header pill only (ZERO toast!)
        // - Conflict copy created: warning toast with 'Open Copy' action
        // - Pulled changes from another device: 1 compact toast (3s)
        if (showNotification) {
          if (result.conflicts > 0) {
            final copyId = result.conflictCopyId ??
                (result.conflictCopies.isNotEmpty
                    ? result.conflictCopies.first.id
                    : null);
            notifications?.notifyConflictCopy(
              count: result.conflicts,
              message: result.conflicts == 1
                  ? 'Saved remote version as a conflict copy. Your local edits are safe.'
                  : 'Saved ${result.conflicts} conflict copies. Your local edits are safe.',
              onOpenCopy: copyId != null && onOpenConflictCopy != null
                  ? () => onOpenConflictCopy!(copyId)
                  : null,
            );
          } else if (result.pulled > 0) {
            notifications?.notifyPulledNotes(count: result.pulled);
          }
        }
      }
      return result;
    } catch (e) {
      final message = e.toString().replaceFirst('Bad state: ', '');
      _lastError = message;
      final isOffline = e is SocketException ||
          e is TimeoutException ||
          message.toLowerCase().contains('failed host lookup') ||
          message.toLowerCase().contains('network is unreachable') ||
          message.toLowerCase().contains('socketexception');
      final isAuthExpired = isDriveAuthExpiredError(e);

      _badgeState = isOffline ? SyncBadgeState.pending : SyncBadgeState.error;
      if (showNotification) {
        if (isAuthExpired) {
          notifications?.notifyAuthExpired(
            onReconnect: onReconnectRequested,
          );
        } else if (isOffline && interactive) {
          notifications?.notifyDrive(
            title: 'Offline — Sync Queued',
            message: 'Changes saved locally and will sync when back online.',
            severity: NotificationSeverity.info,
          );
        } else if (!isOffline) {
          notifications?.notifyDrive(
            title: 'Google Drive Sync Failed',
            message: message,
            severity: NotificationSeverity.error,
          );
        }
      }
      return null;
    } finally {
      _isSyncing = false;
      final shouldRerun = (_rerunRequested || _dirtyDocIds.isNotEmpty) &&
          !_disposed &&
          driveService.isConnected &&
          _autoSyncEnabled &&
          result?.failed != null &&
          result!.failed == 0;
      final nextMode = _pendingFullPull ? SyncMode.twoWay : SyncMode.pushOnly;
      _rerunRequested = false;
      _pendingFullPull = false;
      if (shouldRerun && _badgeState != SyncBadgeState.error) {
        _badgeState = SyncBadgeState.pending;
      }
      _safeNotify();
      if (shouldRerun) {
        _debounceTimer?.cancel();
        _debounceTimer = Timer(debounceDuration, () {
          unawaited(
            flushNow(
              interactive: false,
              mode: nextMode,
              showNotification: true,
            ),
          );
        });
      }
    }
  }

  /// Clears queue timers and resets badge state after explicit disconnect.
  Future<void> disconnect() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _rerunRequested = false;
    _pendingFullPull = false;
    _dirtyDocIds.clear();
    _docDirtyVersions.clear();
    _pendingCount = 0;
    _lastSyncedAt = null;
    _lastError = null;
    await driveService.disconnect();
    _lastStatus = driveService.lastStatus;
    _badgeState = SyncBadgeState.disconnected;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    super.dispose();
  }
}
