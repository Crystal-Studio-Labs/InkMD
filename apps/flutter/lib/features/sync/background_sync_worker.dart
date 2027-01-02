import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'drive_sync_queue.dart';
import 'sync_reconciler.dart';

/// Lightweight, RAM-disciplined background sync coordinator.
///
/// - Desktop (Linux / Windows): runs an in-process periodic [SyncMode.twoWay]
///   pull timer while the app is open (no heavy standalone daemon).
/// - Android: bridges to WorkManager via [MethodChannel]
///   (`com.crystal.studio.labs.inkmd/background_sync`) to schedule constrained
///   background sync work when connected (graceful no-op on desktop/tests).
class BackgroundSyncWorker {
  static const String channelName =
      'com.crystal.studio.labs.inkmd/background_sync';
  static const Duration defaultDesktopInterval = Duration(minutes: 15);

  final DriveSyncQueue syncQueue;
  final Duration interval;
  final bool Function()? isEnabledCheck;
  final MethodChannel _channel;
  final bool _isAndroidPlatform;

  Timer? _periodicTimer;
  bool _disposed = false;

  BackgroundSyncWorker({
    required this.syncQueue,
    this.interval = defaultDesktopInterval,
    this.isEnabledCheck,
    MethodChannel? channel,
    bool? isAndroidOverride,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _isAndroidPlatform =
            isAndroidOverride ?? (!kIsWeb && Platform.isAndroid);

  bool get isRunning => _periodicTimer?.isActive ?? false;

  /// Starts the lightweight in-process periodic two-way pull timer.
  void start() {
    if (_disposed) return;
    stop();
    _periodicTimer = Timer.periodic(interval, (_) {
      unawaited(triggerNow());
    });
  }

  /// Stops the periodic timer without disposing the worker.
  void stop() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  /// Triggers a single quiet two-way sync pass if connected and idle.
  Future<void> triggerNow() async {
    if (_disposed) return;
    if (!(isEnabledCheck?.call() ?? true)) return;
    if (!syncQueue.driveService.isConnected) return;
    if (syncQueue.isSyncing) return;
    await syncQueue.flushNow(
      interactive: false,
      mode: SyncMode.twoWay,
      showNotification: true,
    );
  }

  /// Requests Android WorkManager to schedule periodic connected sync work.
  ///
  /// Gracefully returns `false` on desktop platforms or when the native
  /// handler is not registered.
  Future<bool> scheduleAndroidBackgroundSync({
    Duration interval = const Duration(minutes: 15),
  }) async {
    if (!_isAndroidPlatform || _disposed) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'schedulePeriodicSync',
        <String, Object>{
          'intervalMinutes': interval.inMinutes.clamp(15, 1440),
        },
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Cancels any scheduled Android WorkManager background sync task.
  Future<bool> cancelAndroidBackgroundSync() async {
    if (!_isAndroidPlatform || _disposed) return false;
    try {
      final result = await _channel.invokeMethod<bool>('cancelPeriodicSync');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Enqueues a single network-constrained background sync flush on Android.
  Future<bool> enqueueAndroidOneShotSync() async {
    if (!_isAndroidPlatform || _disposed) return false;
    try {
      final result = await _channel.invokeMethod<bool>('enqueueOneShotSync');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _disposed = true;
    stop();
  }
}
