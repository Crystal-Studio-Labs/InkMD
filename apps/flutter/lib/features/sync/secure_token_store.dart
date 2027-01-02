import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted Google Drive OAuth session metadata & tokens.
class StoredDriveAuth {
  final String? accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
  final String? email;
  final bool wasConnected;
  final DateTime? lastSyncedAt;

  const StoredDriveAuth({
    this.accessToken,
    this.refreshToken,
    this.expiresAt,
    this.email,
    this.wasConnected = false,
    this.lastSyncedAt,
  });

  bool get isExpired {
    final expiry = expiresAt;
    if (expiry == null) return accessToken == null || accessToken!.isEmpty;
    return DateTime.now()
        .toUtc()
        .isAfter(expiry.subtract(const Duration(seconds: 60)));
  }

  StoredDriveAuth copyWith({
    String? accessToken,
    bool clearAccessToken = false,
    String? refreshToken,
    bool clearRefreshToken = false,
    DateTime? expiresAt,
    bool clearExpiresAt = false,
    String? email,
    bool clearEmail = false,
    bool? wasConnected,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
  }) {
    return StoredDriveAuth(
      accessToken: clearAccessToken ? null : (accessToken ?? this.accessToken),
      refreshToken:
          clearRefreshToken ? null : (refreshToken ?? this.refreshToken),
      expiresAt: clearExpiresAt ? null : (expiresAt ?? this.expiresAt),
      email: clearEmail ? null : (email ?? this.email),
      wasConnected: wasConnected ?? this.wasConnected,
      lastSyncedAt:
          clearLastSyncedAt ? null : (lastSyncedAt ?? this.lastSyncedAt),
    );
  }

  Map<String, dynamic> toJson() => {
        if (accessToken != null) 'accessToken': accessToken,
        if (refreshToken != null) 'refreshToken': refreshToken,
        if (expiresAt != null)
          'expiresAt': expiresAt!.toUtc().toIso8601String(),
        if (email != null) 'email': email,
        'wasConnected': wasConnected,
        if (lastSyncedAt != null)
          'lastSyncedAt': lastSyncedAt!.toUtc().toIso8601String(),
      };

  factory StoredDriveAuth.fromJson(Map<String, dynamic> json) {
    final expiresRaw = json['expiresAt'];
    final syncedRaw = json['lastSyncedAt'];
    return StoredDriveAuth(
      accessToken: json['accessToken'] as String?,
      refreshToken: json['refreshToken'] as String?,
      expiresAt: expiresRaw is String ? DateTime.tryParse(expiresRaw) : null,
      email: json['email'] as String?,
      wasConnected: (json['wasConnected'] as bool?) ?? false,
      lastSyncedAt: syncedRaw is String ? DateTime.tryParse(syncedRaw) : null,
    );
  }
}

/// Abstract token storage allowing OS Keychain/Keystore plug-ins without
/// forcing native `libsecret` dev headers during Linux desktop builds.
abstract class SecureTokenStore {
  Future<StoredDriveAuth?> read();
  Future<void> write(StoredDriveAuth auth);
  Future<void> clear();
}

/// Default persistent token store backed by `SharedPreferences`.
class SharedPrefsTokenStore implements SecureTokenStore {
  static const String storageKey = 'inkmd_drive_auth_v2';

  const SharedPrefsTokenStore();

  @override
  Future<StoredDriveAuth?> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return StoredDriveAuth.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(StoredDriveAuth auth) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(auth.toJson()));
    } catch (_) {
      // Ignore persistence errors in restricted/headless test environments
    }
  }

  @override
  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (_) {}
  }
}

/// In-memory token store for deterministic unit tests.
class InMemoryTokenStore implements SecureTokenStore {
  StoredDriveAuth? _value;

  InMemoryTokenStore([this._value]);

  @override
  Future<StoredDriveAuth?> read() async => _value;

  @override
  Future<void> write(StoredDriveAuth auth) async {
    _value = auth;
  }

  @override
  Future<void> clear() async {
    _value = null;
  }
}
