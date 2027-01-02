import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// Snapshot of runtime permission states reported by the Android host channel.
class InkPermissionStatus {
  final bool storageGranted;
  final bool isAndroid13Plus;
  final bool notificationsGranted;
  final bool ignoringBatteryOptimizations;

  const InkPermissionStatus({
    this.storageGranted = true,
    this.isAndroid13Plus = false,
    this.notificationsGranted = true,
    this.ignoringBatteryOptimizations = true,
  });

  static const InkPermissionStatus desktopDefault = InkPermissionStatus();

  /// On Android 13+ (API 33+), legacy broad storage permissions are replaced
  /// by Scoped Storage / Storage Access Framework (SAF) directory selection.
  bool get shouldUseSafDirectoryPicker => isAndroid13Plus;

  factory InkPermissionStatus.fromMap(Map<Object?, Object?> map) {
    return InkPermissionStatus(
      storageGranted: (map['storageGranted'] as bool?) ?? false,
      isAndroid13Plus: (map['isAndroid13Plus'] as bool?) ?? false,
      notificationsGranted: (map['notificationsGranted'] as bool?) ?? false,
      ignoringBatteryOptimizations:
          (map['ignoringBatteryOptimizations'] as bool?) ?? false,
    );
  }
}

/// Play-compliant runtime permission wrapper calling the native Android channel
/// `com.crystal.studio.labs.inkmd/permissions`.
///
/// Gracefully no-ops on Linux, Windows, Web, and unit tests where the platform
/// channel is not registered.
class PermissionService {
  static const String channelName = 'com.crystal.studio.labs.inkmd/permissions';

  final MethodChannel _channel;
  final bool _isAndroidPlatform;

  PermissionService({
    MethodChannel? channel,
    bool? isAndroidOverride,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _isAndroidPlatform =
            isAndroidOverride ?? (!kIsWeb && Platform.isAndroid);

  bool get isAndroid => _isAndroidPlatform;

  /// Returns current permission statuses, or [InkPermissionStatus.desktopDefault]
  /// on non-Android platforms or when the channel is unavailable.
  Future<InkPermissionStatus> getPermissionStatus() async {
    if (!_isAndroidPlatform) return InkPermissionStatus.desktopDefault;
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'getPermissionStatus',
      );
      if (raw == null) return InkPermissionStatus.desktopDefault;
      return InkPermissionStatus.fromMap(raw);
    } on MissingPluginException {
      return InkPermissionStatus.desktopDefault;
    } on PlatformException {
      return InkPermissionStatus.desktopDefault;
    } catch (_) {
      return InkPermissionStatus.desktopDefault;
    }
  }

  /// Requests legacy storage permissions on Android 12 and lower ONLY.
  ///
  /// Returns `false` on Android 13+ (where callers should open the SAF folder
  /// picker instead of requesting broad storage access).
  Future<bool> requestStoragePermission() async {
    if (!_isAndroidPlatform) return true;
    final status = await getPermissionStatus();
    if (status.isAndroid13Plus) {
      return false;
    }
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestStoragePermission');
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Requests Android 13+ `POST_NOTIFICATIONS` permission in context.
  Future<bool> requestNotificationPermission() async {
    if (!_isAndroidPlatform) return true;
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestNotificationPermission');
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the user-initiated battery optimization exemption settings screen
  /// so OS Doze does not kill queued Drive sync jobs.
  ///
  /// Must only be invoked from an explicit user action in Settings or setup.
  Future<bool> requestIgnoreBatteryOptimizations() async {
    if (!_isAndroidPlatform) return false;
    try {
      final opened = await _channel
          .invokeMethod<bool>('requestIgnoreBatteryOptimizations');
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
