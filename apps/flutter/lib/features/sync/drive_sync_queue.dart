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
/// Batches rapid local saves into a single background sync pass (1.5–2s window),
/// tracks offline pending counts, and exposes live badge state for the header.
class DriveSyncQueue extends ChangeNotifier {
  static const String autoSyncPrefsKey = 'inkmd_drive_auto_sync';

  final GoogleDriveSyncService driveService;
  final Duration debounceDuration;
  final Future<List<InkDocument>> Function() getDocuments;
  final Future<void> Function(SyncResult result) onSyncApplied;
  final NotificationService? notifications;

  Timer? _debounceTimer;
  SyncBadgeState _badgeState = SyncBadgeState.disconnected;
  bool _isSyncing = false;
  bool _rerunRequested = false;
  bool _autoSyncEnabled = true;
  bool _disposed = false;
  int _pendingCount = 0;
  DateTime? _lastSyncedAt;
  String? _lastError;
  String? _lastStatus;
  final Set<String> _dirtyDocIds = <String>{};

  DriveSyncQueue({
    required this.driveService,
    required this.getDocuments,
    required this.onSyncApplied,
    this.debounceDuration = const Duration(milliseconds: 1800),
    this.notifications,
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
    } else if (_pendingCount > 0) {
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

  /// Schedules a coalesced debounced sync after a local save.
  void scheduleSaveSync({String? docId}) {
    if (_disposed) return;
    if (docId != null && docId.isNotEmpty) {
      _dirtyDocIds.add(docId);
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
      unawaited(flushNow(interactive: false, showNotification: true));
    });
  }

  /// Flushes any pending sync immediately.
  Future<SyncResult?> flushNow({
    bool interactive = false,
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
      return null;
    }

    _isSyncing = true;
    _lastError = null;
    _badgeState = SyncBadgeState.syncing;
    _safeNotify();

    SyncResult? result;
    try {
      final docs = await getDocuments();
      result = await driveService.runTwoWaySyncWithAutoRefresh(docs);
      if (result == null) {
        _lastStatus = driveService.lastStatus ?? 'Sign-in cancelled';
        _badgeState = driveService.isConnected
            ? (_pendingCount > 0 ? SyncBadgeState.pending : SyncBadgeState.idle)
            : SyncBadgeState.disconnected;
        return null;
      }

      await onSyncApplied(result);
      _lastSyncedAt = result.syncedAt;
      _lastStatus = result.summary;

      if (result.failed > 0) {
        _pendingCount = result.failed;
        _lastError = result.errors.isNotEmpty ? result.errors.first : null;
        _badgeState = SyncBadgeState.error;
        if (showNotification) {
          notifications?.notifyDrive(
            title: 'Drive Sync Incomplete',
            message: result.summary,
            severity: NotificationSeverity.warning,
          );
        }
      } else {
        _dirtyDocIds.clear();
        _pendingCount = 0;
        _badgeState = SyncBadgeState.synced;
        if (showNotification &&
            (interactive ||
                result.pushed > 0 ||
                result.pulled > 0 ||
                result.deleted > 0 ||
                result.conflicts > 0)) {
          notifications?.notifyDrive(
            title: result.conflicts > 0
                ? 'Drive Synced (Conflict Copy Saved)'
                : 'Google Drive Synced',
            message: result.summary,
            severity: result.conflicts > 0
                ? NotificationSeverity.warning
                : NotificationSeverity.success,
          );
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
      _badgeState = isOffline ? SyncBadgeState.pending : SyncBadgeState.error;
      if (showNotification && (interactive || !isOffline)) {
        notifications?.notifyDrive(
          title:
              isOffline ? 'Offline — Sync Queued' : 'Google Drive Sync Failed',
          message: isOffline
              ? 'Changes saved locally and will sync when back online.'
              : message,
          severity: isOffline
              ? NotificationSeverity.info
              : NotificationSeverity.error,
        );
      }
      return null;
    } finally {
      _isSyncing = false;
      final rerun = _rerunRequested &&
          !_disposed &&
          driveService.isConnected &&
          _autoSyncEnabled;
      _rerunRequested = false;
      _safeNotify();
      if (rerun) {
        _debounceTimer?.cancel();
        _debounceTimer = Timer(debounceDuration, () {
          unawaited(flushNow(interactive: false, showNotification: true));
        });
      }
    }
  }

  /// Clears queue timers and resets badge state after explicit disconnect.
  Future<void> disconnect() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _rerunRequested = false;
    _dirtyDocIds.clear();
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
