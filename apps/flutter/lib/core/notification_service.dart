import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum NotificationCategory {
  driveSync,
  appUpdate,
  system,
}

enum NotificationSeverity {
  info,
  success,
  warning,
  error,
}

class InkNotification {
  final String id;
  final NotificationCategory category;
  final NotificationSeverity severity;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;
  final DateTime createdAt;

  const InkNotification({
    required this.id,
    required this.category,
    required this.severity,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.duration = const Duration(milliseconds: 3500),
    required this.createdAt,
  });
}

typedef OsNotificationDispatcher = Future<void> Function(
  InkNotification notification,
);

/// Unified non-blocking notification hub with per-category coalescing,
/// persisted user preference toggles, and optional Linux OS alerts.
class NotificationService extends ChangeNotifier {
  static const String notifyDriveSyncKey = 'inkmd_notify_drive_sync';
  static const String notifyAppUpdatesKey = 'inkmd_notify_app_updates';
  static const String notifyOsAlertsKey = 'inkmd_notify_os_alerts';

  final OsNotificationDispatcher? _osDispatcher;
  final StreamController<InkNotification> _streamController =
      StreamController<InkNotification>.broadcast();

  final List<InkNotification> _active = [];
  final Map<String, Timer> _dismissTimers = {};

  bool _notifyDriveSync = true;
  bool _notifyAppUpdates = true;
  bool _notifyOsAlerts = false;
  bool _isWindowFocused = true;
  int _counter = 0;
  bool _disposed = false;

  NotificationService({
    OsNotificationDispatcher? osDispatcher,
    bool initialDriveSync = true,
    bool initialAppUpdates = true,
    bool initialOsAlerts = false,
  })  : _osDispatcher = osDispatcher,
        _notifyDriveSync = initialDriveSync,
        _notifyAppUpdates = initialAppUpdates,
        _notifyOsAlerts = initialOsAlerts;

  Stream<InkNotification> get stream => _streamController.stream;

  /// Currently visible non-blocking in-app notifications (newest last).
  List<InkNotification> get activeNotifications =>
      List<InkNotification>.unmodifiable(_active);

  bool get notifyDriveSync => _notifyDriveSync;
  bool get notifyAppUpdates => _notifyAppUpdates;
  bool get notifyOsAlerts => _notifyOsAlerts;
  bool get isWindowFocused => _isWindowFocused;

  Future<void> loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _notifyDriveSync = prefs.getBool(notifyDriveSyncKey) ?? true;
      _notifyAppUpdates = prefs.getBool(notifyAppUpdatesKey) ?? true;
      _notifyOsAlerts = prefs.getBool(notifyOsAlertsKey) ?? false;
      _safeNotify();
    } catch (_) {
      // Keep defaults when SharedPreferences is unavailable (e.g. unit tests)
    }
  }

  Future<void> setNotifyDriveSync(bool value) async {
    _notifyDriveSync = value;
    if (!value) dismissCategory(NotificationCategory.driveSync);
    _safeNotify();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(notifyDriveSyncKey, value);
    } catch (_) {}
  }

  Future<void> setNotifyAppUpdates(bool value) async {
    _notifyAppUpdates = value;
    if (!value) dismissCategory(NotificationCategory.appUpdate);
    _safeNotify();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(notifyAppUpdatesKey, value);
    } catch (_) {}
  }

  Future<void> setNotifyOsAlerts(bool value) async {
    _notifyOsAlerts = value;
    _safeNotify();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(notifyOsAlertsKey, value);
    } catch (_) {}
  }

  /// Tracks app/window focus so background OS alerts fire only when unfocused.
  void setWindowFocused(bool focused) {
    _isWindowFocused = focused;
  }

  bool _isCategoryEnabled(NotificationCategory category) {
    switch (category) {
      case NotificationCategory.driveSync:
        return _notifyDriveSync;
      case NotificationCategory.appUpdate:
        return _notifyAppUpdates;
      case NotificationCategory.system:
        return true;
    }
  }

  /// Pushes a notification coalesced by [category].
  ///
  /// Any visible notification in the same category is replaced immediately so
  /// rapid saves/syncs never flood the user with stacked toasts.
  InkNotification? push({
    required NotificationCategory category,
    required String title,
    required String message,
    NotificationSeverity severity = NotificationSeverity.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 3500),
    bool coalesce = true,
    bool allowOsAlert = true,
    bool forceOsAlert = false,
  }) {
    if (_disposed) return null;
    if (!_isCategoryEnabled(category)) return null;

    if (coalesce) {
      _removeWhere((n) => n.category == category);
    }

    _counter++;
    final notification = InkNotification(
      id: 'notif-$_counter-${DateTime.now().microsecondsSinceEpoch}',
      category: category,
      severity: severity,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
      createdAt: DateTime.now().toUtc(),
    );

    _active.add(notification);
    if (duration > Duration.zero) {
      _dismissTimers[notification.id] = Timer(duration, () {
        dismiss(notification.id);
      });
    }

    if (!_streamController.isClosed) {
      _streamController.add(notification);
    }
    _safeNotify();

    if (allowOsAlert &&
        _notifyOsAlerts &&
        (forceOsAlert || !_isWindowFocused)) {
      unawaited(_dispatchOsNotification(notification));
    }

    return notification;
  }

  InkNotification? notifyDrive({
    required String title,
    required String message,
    NotificationSeverity severity = NotificationSeverity.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 3500),
    bool allowOsAlert = true,
    bool forceOsAlert = false,
  }) {
    return push(
      category: NotificationCategory.driveSync,
      title: title,
      message: message,
      severity: severity,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
      allowOsAlert: allowOsAlert,
      forceOsAlert: forceOsAlert,
    );
  }

  /// Quiet/smart toast for pulled remote updates (never shown on routine push).
  InkNotification? notifyPulledNotes({
    required int count,
    Duration duration = const Duration(seconds: 3),
  }) {
    if (count <= 0) return null;
    final label = count == 1 ? '1 note' : '$count notes';
    return notifyDrive(
      title: 'Google Drive',
      message: 'Synced $label from Drive',
      severity: NotificationSeverity.success,
      duration: duration,
      allowOsAlert: false,
    );
  }

  /// Warning toast emitted when a remote conflict copy is saved locally.
  InkNotification? notifyConflictCopy({
    required String message,
    int count = 1,
    VoidCallback? onOpenCopy,
    Duration duration = const Duration(seconds: 6),
  }) {
    return notifyDrive(
      title: count > 1 ? '$count Conflict Copies Saved' : 'Conflict Copy Saved',
      message: message,
      severity: NotificationSeverity.warning,
      actionLabel: onOpenCopy != null ? 'Open Copy' : null,
      onAction: onOpenCopy,
      duration: duration,
      allowOsAlert: true,
    );
  }

  /// Error toast emitted when Google Drive OAuth credentials expire or revoke.
  InkNotification? notifyAuthExpired({
    String message = 'Reconnect Google Drive to resume syncing your notes.',
    VoidCallback? onReconnect,
    Duration duration = const Duration(seconds: 8),
  }) {
    return notifyDrive(
      title: 'Drive Session Expired',
      message: message,
      severity: NotificationSeverity.error,
      actionLabel: 'Reconnect',
      onAction: onReconnect,
      duration: duration,
      allowOsAlert: true,
    );
  }

  /// Passive update-ready notification with optional `Restart` action.
  InkNotification? notifyUpdateReady({
    required String version,
    VoidCallback? onRestart,
    Duration duration = const Duration(seconds: 6),
  }) {
    return notifyUpdate(
      title: 'Update Ready',
      message: 'v$version ready — Restart to apply',
      severity: NotificationSeverity.info,
      actionLabel: onRestart != null ? 'Restart' : null,
      onAction: onRestart,
      duration: duration,
      allowOsAlert: true,
    );
  }

  InkNotification? notifyUpdate({
    required String title,
    required String message,
    NotificationSeverity severity = NotificationSeverity.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 4000),
    bool allowOsAlert = true,
    bool forceOsAlert = false,
  }) {
    return push(
      category: NotificationCategory.appUpdate,
      title: title,
      message: message,
      severity: severity,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
      allowOsAlert: allowOsAlert,
      forceOsAlert: forceOsAlert,
    );
  }

  InkNotification? notifySystem({
    required String title,
    required String message,
    NotificationSeverity severity = NotificationSeverity.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 3500),
    bool allowOsAlert = false,
  }) {
    return push(
      category: NotificationCategory.system,
      title: title,
      message: message,
      severity: severity,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
      allowOsAlert: allowOsAlert,
    );
  }

  void dismiss(String id) {
    final removed = _removeWhere((n) => n.id == id);
    if (removed) _safeNotify();
  }

  void dismissCategory(NotificationCategory category) {
    final removed = _removeWhere((n) => n.category == category);
    if (removed) _safeNotify();
  }

  void clearAll() {
    if (_active.isEmpty && _dismissTimers.isEmpty) return;
    for (final timer in _dismissTimers.values) {
      timer.cancel();
    }
    _dismissTimers.clear();
    _active.clear();
    _safeNotify();
  }

  bool _removeWhere(bool Function(InkNotification item) predicate) {
    final idsToRemove = <String>[];
    for (final item in _active) {
      if (predicate(item)) {
        idsToRemove.add(item.id);
      }
    }
    if (idsToRemove.isEmpty) return false;
    for (final id in idsToRemove) {
      _dismissTimers.remove(id)?.cancel();
    }
    _active.removeWhere((n) => idsToRemove.contains(n.id));
    return true;
  }

  Future<void> _dispatchOsNotification(InkNotification notification) async {
    try {
      final custom = _osDispatcher;
      if (custom != null) {
        await custom(notification);
        return;
      }
      if (kIsWeb || !Platform.isLinux) return;

      final urgency = switch (notification.severity) {
        NotificationSeverity.error => 'critical',
        NotificationSeverity.warning => 'normal',
        _ => 'low',
      };
      final expireMs =
          notification.duration.inMilliseconds.clamp(2000, 10000).toString();
      await Process.run(
        'notify-send',
        [
          '--app-name=InkMD',
          '--urgency=$urgency',
          '--expire-time=$expireMs',
          notification.title,
          notification.message,
        ],
      );
    } catch (_) {
      // Graceful no-op fallback if notify-send is unavailable or denied
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final timer in _dismissTimers.values) {
      timer.cancel();
    }
    _dismissTimers.clear();
    _active.clear();
    unawaited(_streamController.close());
    super.dispose();
  }
}
