import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/inkmd_logo.dart';
import '../core/notification_service.dart';
import '../core/permission_service.dart';
import '../core/theme.dart';
import '../features/about/about_screen.dart';
import '../features/editor/slash_menu.dart';
import '../features/onboarding/splash_screen.dart';
import '../features/onboarding/welcome_tutorial.dart';
import '../features/preview/markdown_preview.dart';
import '../features/settings/settings_screen.dart';
import '../features/sync/background_sync_worker.dart';
import '../features/sync/drive_connect_dialog.dart';
import '../features/sync/drive_sync_queue.dart';
import '../features/sync/google_drive_sync.dart';
import '../features/sync/sync_reconciler.dart';
import '../features/updater/github_updater_service.dart';
import '../features/updater/update_coordinator.dart';
import '../features/updater/update_dialog.dart';
import '../features/vault/ink_document.dart';
import '../features/vault/local_vault_service.dart';

enum FlutterViewMode { split, editor, preview }

enum _AppStage { splash, tutorial, workspace }

class _EditorStats {
  final int line;
  final int col;
  final int wordCount;

  const _EditorStats({
    this.line = 1,
    this.col = 1,
    this.wordCount = 0,
  });

  @override
  bool operator ==(Object other) {
    return other is _EditorStats &&
        other.line == line &&
        other.col == col &&
        other.wordCount == wordCount;
  }

  @override
  int get hashCode => Object.hash(line, col, wordCount);
}

class _TabEditorState {
  final TextEditingController controller;
  final UndoHistoryController undoController;
  final ScrollController scrollController;
  final FocusNode focusNode;
  TextSelection lastSelection;

  _TabEditorState({
    required String initialText,
  })  : controller = TextEditingController(text: initialText),
        undoController = UndoHistoryController(),
        scrollController = ScrollController(),
        focusNode = FocusNode(),
        lastSelection = const TextSelection.collapsed(offset: 0);

  void dispose() {
    controller.dispose();
    undoController.dispose();
    scrollController.dispose();
    focusNode.dispose();
  }
}

class InkMdApp extends StatefulWidget {
  final bool skipSplash;
  final String? initialFilePath;
  final LocalVaultService? vaultService;
  final GitHubUpdaterService? updaterService;
  final UpdateCoordinator? updateCoordinator;
  final GoogleDriveSyncService? driveService;
  final NotificationService? notificationService;
  final bool enableUpdateCheck;

  const InkMdApp({
    super.key,
    this.skipSplash = false,
    this.initialFilePath,
    this.vaultService,
    this.updaterService,
    this.updateCoordinator,
    this.driveService,
    this.notificationService,
    this.enableUpdateCheck = true,
  });

  @override
  State<InkMdApp> createState() => _InkMdAppState();
}

class _InkMdAppState extends State<InkMdApp> {
  static const String _themeKey = 'inkmd_color_theme';
  static const String _followSystemKey = 'inkmd_follow_system';
  static const String _fontSizeKey = 'inkmd_font_size';
  static const String _lineHeightKey = 'inkmd_line_height';
  static const String _autoSaveKey = 'inkmd_auto_save';
  static const String _onboardingKey = 'inkmd_onboarding_done';

  late final LocalVaultService _vaultService;
  late final GitHubUpdaterService _updaterService;
  late final UpdateCoordinator _updateCoordinator;
  late final bool _ownsCoordinator;
  late final NotificationService _notifications;
  late final bool _ownsNotifications;

  InkColorTheme _colorTheme = InkMdThemes.defaultTheme;
  bool _followSystem = false;
  double _fontSize = 14.0;
  double _lineHeight = 1.65;
  bool _autoSave = true;
  String? _workspacePath;
  _AppStage _stage = _AppStage.splash;
  bool _onboardingDone = false;

  @override
  void initState() {
    super.initState();
    _vaultService = widget.vaultService ?? const LocalVaultService();
    _updaterService = widget.updaterService ?? GitHubUpdaterService();
    if (widget.updateCoordinator != null) {
      _updateCoordinator = widget.updateCoordinator!;
      _ownsCoordinator = false;
    } else {
      _updateCoordinator = UpdateCoordinator(service: _updaterService);
      _ownsCoordinator = true;
    }
    if (widget.notificationService != null) {
      _notifications = widget.notificationService!;
      _ownsNotifications = false;
    } else {
      _notifications = NotificationService();
      _ownsNotifications = true;
    }

    if (widget.skipSplash ||
        (widget.initialFilePath != null &&
            widget.initialFilePath!.trim().isNotEmpty)) {
      _stage = _AppStage.workspace;
    }
    unawaited(_loadPreferences());
  }

  @override
  void dispose() {
    if (_ownsCoordinator) {
      _updateCoordinator.dispose();
    }
    if (_ownsNotifications) {
      _notifications.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final savedThemeKey = prefs.getString(_themeKey);
    final resolvedTheme = InkMdThemes.fromKey(savedThemeKey);
    if (savedThemeKey != null &&
        savedThemeKey != InkMdThemes.specOf(resolvedTheme).key) {
      await prefs.setString(_themeKey, InkMdThemes.specOf(resolvedTheme).key);
    }
    final savedFollowSystem = prefs.getBool(_followSystemKey) ?? false;
    final savedFontSize = prefs.getDouble(_fontSizeKey);
    final savedLineHeight = prefs.getDouble(_lineHeightKey);
    final savedAutoSave = prefs.getBool(_autoSaveKey) ?? true;
    final done = prefs.getBool(_onboardingKey) ?? false;
    await _notifications.loadPreferences();
    await _vaultService.ensureDefaultVaultDirectory();
    final path = await _vaultService.getWorkspaceDirectoryPath();
    if (!mounted) return;
    setState(() {
      _colorTheme = resolvedTheme;
      _followSystem = savedFollowSystem;
      if (savedFontSize != null && savedFontSize >= 12 && savedFontSize <= 20) {
        _fontSize = savedFontSize;
      }
      if (savedLineHeight != null &&
          savedLineHeight >= 1.3 &&
          savedLineHeight <= 2.1) {
        _lineHeight = savedLineHeight;
      }
      _autoSave = savedAutoSave;
      _workspacePath = path;
      _onboardingDone = done;
    });
  }

  Future<void> _changeColorTheme(InkColorTheme next) async {
    setState(() => _colorTheme = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, InkMdThemes.specOf(next).key);
  }

  Future<void> _toggleFollowSystem(bool next) async {
    setState(() => _followSystem = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_followSystemKey, next);
  }

  Future<void> _cycleColorTheme() async {
    final idx = InkColorTheme.values.indexOf(_colorTheme);
    final next = InkColorTheme.values[(idx + 1) % InkColorTheme.values.length];
    await _changeColorTheme(next);
  }

  Future<void> _changeFontSize(double size) async {
    setState(() => _fontSize = size);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_fontSizeKey, size);
  }

  Future<void> _changeLineHeight(double height) async {
    setState(() => _lineHeight = height);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_lineHeightKey, height);
  }

  Future<void> _toggleAutoSave(bool next) async {
    setState(() => _autoSave = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoSaveKey, next);
  }

  Future<String?> _chooseStorageFolder() async {
    final picked = await _vaultService.pickAndAuthorizeWorkspaceDirectory();
    if (picked != null && mounted) {
      setState(() => _workspacePath = picked);
    }
    return picked;
  }

  Future<void> _finishTutorial() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingKey, true);
    if (mounted) {
      setState(() {
        _onboardingDone = true;
        _stage = _AppStage.workspace;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    final effectiveTheme = InkMdThemes.resolveTheme(
      _colorTheme,
      _followSystem,
      platformBrightness,
    );
    final activeSpec = InkMdThemes.specOf(effectiveTheme);

    Widget home;
    if (_stage == _AppStage.splash) {
      home = SplashScreen(
        themeSpec: activeSpec,
        onComplete: () {
          if (!mounted) return;
          setState(() {
            _stage = _onboardingDone ? _AppStage.workspace : _AppStage.tutorial;
          });
        },
      );
    } else if (_stage == _AppStage.tutorial) {
      home = WelcomeTutorialScreen(
        themeSpec: activeSpec,
        followSystem: _followSystem,
        workspacePath: _workspacePath,
        onChangeTheme: _changeColorTheme,
        onToggleFollowSystem: _toggleFollowSystem,
        onChooseStorageFolder: _chooseStorageFolder,
        onFinish: _finishTutorial,
      );
    } else {
      home = EditorScreen(
        activeTheme: _colorTheme,
        effectiveTheme: effectiveTheme,
        followSystem: _followSystem,
        fontSize: _fontSize,
        lineHeight: _lineHeight,
        autoSave: _autoSave,
        workspacePath: _workspacePath,
        initialFilePath: widget.initialFilePath,
        vaultService: _vaultService,
        updateCoordinator: _updateCoordinator,
        driveService: widget.driveService,
        notifications: _notifications,
        enableUpdateCheck: widget.enableUpdateCheck,
        onChangeTheme: _changeColorTheme,
        onToggleFollowSystem: _toggleFollowSystem,
        onCycleTheme: _cycleColorTheme,
        onChangeFontSize: _changeFontSize,
        onChangeLineHeight: _changeLineHeight,
        onToggleAutoSave: _toggleAutoSave,
        onChooseStorageFolder: _chooseStorageFolder,
        onReplayTutorial: () => setState(() => _stage = _AppStage.tutorial),
      );
    }

    return MaterialApp(
      title: 'InkMD — Crystal Studio Labs',
      debugShowCheckedModeBanner: false,
      theme: activeSpec.toThemeData(),
      home: home,
    );
  }
}

class EditorScreen extends StatefulWidget {
  final InkColorTheme activeTheme;
  final InkColorTheme? effectiveTheme;
  final bool followSystem;
  final double fontSize;
  final double lineHeight;
  final bool autoSave;
  final String? workspacePath;
  final String? initialFilePath;
  final LocalVaultService vaultService;
  final UpdateCoordinator updateCoordinator;
  final GoogleDriveSyncService? driveService;
  final NotificationService notifications;
  final bool enableUpdateCheck;
  final ValueChanged<InkColorTheme> onChangeTheme;
  final ValueChanged<bool> onToggleFollowSystem;
  final VoidCallback onCycleTheme;
  final ValueChanged<double> onChangeFontSize;
  final ValueChanged<double> onChangeLineHeight;
  final ValueChanged<bool> onToggleAutoSave;
  final Future<String?> Function() onChooseStorageFolder;
  final VoidCallback onReplayTutorial;

  const EditorScreen({
    super.key,
    required this.activeTheme,
    this.effectiveTheme,
    this.followSystem = false,
    required this.fontSize,
    this.lineHeight = 1.65,
    this.autoSave = true,
    required this.workspacePath,
    this.initialFilePath,
    required this.vaultService,
    required this.updateCoordinator,
    this.driveService,
    required this.notifications,
    this.enableUpdateCheck = true,
    required this.onChangeTheme,
    required this.onToggleFollowSystem,
    required this.onCycleTheme,
    required this.onChangeFontSize,
    required this.onChangeLineHeight,
    required this.onToggleAutoSave,
    required this.onChooseStorageFolder,
    required this.onReplayTutorial,
  });

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  static const MethodChannel _intentChannel =
      MethodChannel('com.crystal.studio.labs.inkmd/intent');
  static const String _backgroundSyncKey = 'inkmd_background_sync';

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final FocusNode _findFocusNode = FocusNode();
  final InkPreviewController _previewController = InkPreviewController();

  late final GoogleDriveSyncService _driveService;
  late final DriveSyncQueue _syncQueue;
  late final PermissionService _permissionService;
  late final BackgroundSyncWorker _backgroundSyncWorker;
  late final AppLifecycleListener _lifecycleListener;

  InkPermissionStatus _permissionStatus = InkPermissionStatus.desktopDefault;
  bool _backgroundSyncEnabled = true;
  final ValueNotifier<int> _settingsUiRevision = ValueNotifier<int>(0);

  final Map<String, _TabEditorState> _tabStates = <String, _TabEditorState>{};
  final ValueNotifier<_EditorStats> _statsNotifier =
      ValueNotifier<_EditorStats>(const _EditorStats());
  final ValueNotifier<String> _previewNotifier = ValueNotifier<String>('');
  final ValueNotifier<List<InkHeading>> _headingsNotifier =
      ValueNotifier<List<InkHeading>>(const <InkHeading>[]);

  List<InkDocument> _documents = <InkDocument>[];
  List<InkDocument> _tombstones = <InkDocument>[];
  List<String> _openTabIds = <String>[];
  String _activeDocId = '';
  final Set<String> _dirtyDocIds = <String>{};
  double _splitRatio = 0.5;
  FlutterViewMode _viewMode = FlutterViewMode.split;
  String? _statusMessage;

  // Collapsible desktop sidebars
  bool _showVaultSidebar = true;
  bool _showOutlineSidebar = false;

  // Inline Find & Replace state
  bool _showFindBar = false;
  bool _findCaseSensitive = false;
  int _findMatchIndex = 0;

  // Live `/` slash menu state
  SlashQuery? _slashQuery;
  List<SlashItem> _slashMatches = const <SlashItem>[];
  int _slashSelectedIndex = 0;

  Timer? _debounceTimer;
  StreamSubscription<UpdateNoticeEvent>? _updateNoticeSub;
  VoidCallback? _activeControllerListener;
  String? _listenedDocId;

  @override
  void initState() {
    super.initState();
    _driveService = widget.driveService ?? GoogleDriveSyncService();
    _permissionService = PermissionService();
    _syncQueue = DriveSyncQueue(
      driveService: _driveService,
      getDocuments: () async => [..._documents, ..._tombstones],
      onSyncApplied: _applySyncResult,
      notifications: widget.notifications,
      onOpenConflictCopy: _openConflictCopy,
      onReconnectRequested: () => unawaited(_openDriveModal()),
    );
    _syncQueue.addListener(_onSyncQueueChanged);
    _backgroundSyncWorker = BackgroundSyncWorker(
      syncQueue: _syncQueue,
      isEnabledCheck: () =>
          _backgroundSyncEnabled && _syncQueue.autoSyncEnabled,
    );
    _backgroundSyncWorker.start();

    _lifecycleListener = AppLifecycleListener(
      onExitRequested: _handleExitRequested,
      onStateChange: _handleAppLifecycleState,
    );

    _updateNoticeSub = widget.updateCoordinator.notices.listen(_onUpdateNotice);

    if (widget.enableUpdateCheck && !kIsWeb) {
      unawaited(widget.updateCoordinator.start());
    }

    _setupAndroidIntentChannel();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    await _loadPermissionAndBackgroundPrefs();
    await _loadVault();
    await _initDriveSession();
    await _checkInitialAndroidIntent();
  }

  Future<void> _loadPermissionAndBackgroundPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final bgEnabled = prefs.getBool(_backgroundSyncKey) ?? true;
    final permStatus = await _permissionService.getPermissionStatus();
    if (!mounted) return;
    _backgroundSyncEnabled = bgEnabled;
    _permissionStatus = permStatus;
    _settingsUiRevision.value++;
  }

  Future<void> _refreshPermissionStatus() async {
    final permStatus = await _permissionService.getPermissionStatus();
    if (!mounted) return;
    _permissionStatus = permStatus;
    _settingsUiRevision.value++;
  }

  Future<void> _requestNotificationPermission() async {
    final granted = await _permissionService.requestNotificationPermission();
    final status = await _permissionService.getPermissionStatus();
    if (!mounted) return;
    setState(() {
      _permissionStatus = InkPermissionStatus(
        storageGranted: status.storageGranted,
        isAndroid13Plus: status.isAndroid13Plus,
        notificationsGranted: granted || status.notificationsGranted,
        ignoringBatteryOptimizations: status.ignoringBatteryOptimizations,
      );
    });
    _settingsUiRevision.value++;
  }

  Future<void> _requestBatteryOptimization() async {
    await _permissionService.requestIgnoreBatteryOptimizations();
    await _refreshPermissionStatus();
  }

  Future<void> _toggleBackgroundSync(bool enabled) async {
    _backgroundSyncEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_backgroundSyncKey, enabled);
    if (enabled) {
      if (!_backgroundSyncWorker.isRunning) {
        _backgroundSyncWorker.start();
      }
      if (_driveService.isConnected) {
        unawaited(_backgroundSyncWorker.scheduleAndroidBackgroundSync());
      }
    } else {
      _backgroundSyncWorker.stop();
      unawaited(_backgroundSyncWorker.cancelAndroidBackgroundSync());
    }
    if (!mounted) return;
    setState(() {});
    _settingsUiRevision.value++;
  }

  void _openConflictCopy(String copyId) {
    if (!mounted) return;
    if (_documents.any((d) => d.id == copyId)) {
      _switchToTab(copyId);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    unawaited(_updateNoticeSub?.cancel());
    _detachActiveEditorListener();
    _backgroundSyncWorker.dispose();
    _syncQueue.removeListener(_onSyncQueueChanged);
    _syncQueue.dispose();
    _driveService.closeActiveClient();
    _lifecycleListener.dispose();
    for (final state in _tabStates.values) {
      state.dispose();
    }
    _tabStates.clear();
    _titleController.dispose();
    _findController.dispose();
    _replaceController.dispose();
    _findFocusNode.dispose();
    _statsNotifier.dispose();
    _previewNotifier.dispose();
    _headingsNotifier.dispose();
    _settingsUiRevision.dispose();
    super.dispose();
  }

  void _onSyncQueueChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onUpdateNotice(UpdateNoticeEvent event) {
    if (!mounted) return;
    final severity = switch (event.kind) {
      UpdateNoticeKind.error => NotificationSeverity.warning,
      UpdateNoticeKind.restartReady => NotificationSeverity.success,
      UpdateNoticeKind.staged => NotificationSeverity.info,
      UpdateNoticeKind.packageManagerNotice => NotificationSeverity.info,
      UpdateNoticeKind.playManaged => NotificationSeverity.info,
      UpdateNoticeKind.downloading => NotificationSeverity.info,
    };
    if (event.isSilent && event.kind == UpdateNoticeKind.downloading) {
      return;
    }
    widget.notifications.notifyUpdate(
      title: event.title,
      message: event.message,
      severity: severity,
      actionLabel: event.canRestart ? 'Restart' : null,
      onAction: event.canRestart
          ? () =>
              unawaited(widget.updateCoordinator.applyStagedUpdateAndRestart())
          : null,
      duration: event.canRestart
          ? const Duration(seconds: 10)
          : const Duration(seconds: 5),
    );
  }

  void _handleAppLifecycleState(AppLifecycleState state) {
    final focused = state == AppLifecycleState.resumed;
    widget.notifications.setWindowFocused(focused);
    if (focused) {
      unawaited(_refreshPermissionStatus());
      if (_driveService.isConnected && _syncQueue.autoSyncEnabled) {
        unawaited(
          _syncQueue.flushNow(
            interactive: false,
            mode: SyncMode.twoWay,
            showNotification: true,
          ),
        );
      }
    }
  }

  Future<AppExitResponse> _handleExitRequested() async {
    if (_dirtyDocIds.isNotEmpty && mounted) {
      final shouldExit = await _confirmUnsavedExit();
      if (!shouldExit) {
        return AppExitResponse.cancel;
      }
    }
    await widget.updateCoordinator.applyOnAppExitIfReady();
    return AppExitResponse.exit;
  }

  Future<bool> _confirmUnsavedExit() async {
    final count = _dirtyDocIds.length;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unsaved Changes'),
        content: Text(
          count == 1
              ? 'You have 1 note with unsaved changes. Save before closing?'
              : 'You have $count notes with unsaved changes. Save before closing?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Save & Exit'),
          ),
        ],
      ),
    );
    if (result == 'save') {
      await _saveAllDirtyDocuments();
      return true;
    }
    return result == 'discard';
  }

  Future<void> _saveAllDirtyDocuments() async {
    final dirtyIds = _dirtyDocIds.toList();
    for (final id in dirtyIds) {
      final doc = _documents.where((d) => d.id == id).firstOrNull;
      if (doc != null) {
        await _persistSingleDocument(doc, showStatus: false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Android content:// Intent Opening
  // ---------------------------------------------------------------------------

  void _setupAndroidIntentChannel() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _intentChannel.setMethodCallHandler((call) async {
      if (call.method == 'onContentUri') {
        final args = call.arguments;
        if (args is Map) {
          final uri = args['uri']?.toString();
          if (uri != null && uri.isNotEmpty) {
            await _openContentUri(
              uri,
              displayName: args['displayName']?.toString(),
            );
          }
        }
      }
    });
  }

  Future<void> _checkInitialAndroidIntent() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final res =
          await _intentChannel.invokeMethod<dynamic>('getInitialContentUri');
      if (res is Map) {
        final uri = res['uri']?.toString();
        if (uri != null && uri.isNotEmpty) {
          await _openContentUri(
            uri,
            displayName: res['displayName']?.toString(),
          );
        }
      }
    } on MissingPluginException {
      // Running in test environment or host without native channel
    } on PlatformException catch (e) {
      widget.notifications.notifySystem(
        title: 'Unable to open file',
        message: e.message ?? e.code,
        severity: NotificationSeverity.error,
      );
    }
  }

  Future<void> _openContentUri(String uri, {String? displayName}) async {
    try {
      final res = await _intentChannel.invokeMethod<dynamic>(
        'readContentUri',
        <String, dynamic>{'uri': uri},
      );
      if (res is! Map) {
        throw PlatformException(
          code: 'READ_FAILED',
          message: 'Empty response from Android content resolver.',
        );
      }
      final content = (res['content']?.toString()) ?? '';
      final rawName =
          res['displayName']?.toString() ?? displayName ?? 'imported.md';
      final cleanTitle = sanitizeFilename(
        rawName,
        fallback: 'imported',
        stripAnyMarkdownExtension: true,
      );
      final now = DateTime.now().toUtc();
      final doc = InkDocument(
        id: 'uri-${InkDocument.computeContentHash(uri).substring(0, 16)}',
        title: cleanTitle,
        content: content,
        createdAt: now,
        updatedAt: now,
        externalPath: uri,
      );
      final nextDocs = [doc, ..._documents.where((d) => d.id != doc.id)];
      _activateDocumentList(nextDocs, doc.id);
      await _persistSingleDocument(doc, showStatus: false);
      widget.notifications.notifySystem(
        title: 'Opened $cleanTitle.md',
        message: 'Imported from device storage.',
        severity: NotificationSeverity.success,
      );
    } on MissingPluginException {
      // Ignored in tests without platform handler
    } on PlatformException catch (e) {
      widget.notifications.notifySystem(
        title: 'Failed to open file',
        message: e.message ?? e.code,
        severity: NotificationSeverity.error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Persistent Google Drive Session & Sync Queue
  // ---------------------------------------------------------------------------

  Future<void> _initDriveSession() async {
    await _syncQueue.loadPreferences();
    final restored = await _driveService.restoreSessionSilently();
    if (!mounted) return;
    _syncQueue.refreshBadgeFromService();
    if (restored) {
      setState(() {
        _statusMessage = _driveService.connectedEmail != null
            ? 'Drive connected (${_driveService.connectedEmail})'
            : 'Drive connected';
      });
      if (_syncQueue.autoSyncEnabled) {
        unawaited(
          _syncQueue.flushNow(
            interactive: false,
            mode: SyncMode.twoWay,
            showNotification: true,
          ),
        );
      }
      if (_backgroundSyncEnabled) {
        unawaited(_backgroundSyncWorker.scheduleAndroidBackgroundSync());
      }
    }
  }

  Future<void> _applySyncResult(
    SyncResult result,
    List<InkDocument> snapshotDocs,
  ) async {
    final mergeResult = mergeSyncResults(
      [..._documents, ..._tombstones],
      snapshotDocs,
      result.documents,
      purgedTombstoneIds: result.purgedTombstoneIds,
      pulledDocIds: result.pulledDocIds,
    );

    final activeTombstones = <InkDocument>[];
    final activeDocs = <InkDocument>[];
    for (final d in mergeResult.mergedDocs) {
      if (d.isDeleted) {
        activeTombstones.add(d);
      } else {
        activeDocs.add(d);
      }
    }
    final purgedTombstones = widget.vaultService.purgeSyncedTombstones(
      activeTombstones,
    );

    if (activeDocs.isEmpty) {
      activeDocs.add(_createStarterDoc());
    }

    final previousActiveId = _activeDocId;
    final targetId = activeDocs.any((d) => d.id == previousActiveId)
        ? previousActiveId
        : activeDocs.first.id;
    final activeChanged = targetId != previousActiveId;
    final safeToApplyActive = result.mode != SyncMode.pushOnly &&
        mergeResult.safeToApplyActiveIds.contains(targetId) &&
        !_dirtyDocIds.contains(targetId);

    _tombstones = purgedTombstones;
    await widget.vaultService.saveVaultIndex(
      [...activeDocs, ...purgedTombstones],
      activeDocId: targetId,
    );
    await widget.vaultService.syncDocumentsToDisk(
      activeDocs,
      activeDocId: targetId,
    );

    if (!mounted) return;
    if (!activeChanged && !safeToApplyActive) {
      final validIds = activeDocs.map((d) => d.id).toSet();
      final removedIds =
          _tabStates.keys.where((id) => !validIds.contains(id)).toList();
      for (final rid in removedIds) {
        if (rid == _listenedDocId) {
          _detachActiveEditorListener();
        }
        _tabStates.remove(rid)?.dispose();
      }
      final nextTabs = _openTabIds.where(validIds.contains).toList();
      if (!nextTabs.contains(targetId)) {
        nextTabs.add(targetId);
      }
      setState(() {
        _documents = activeDocs;
        _openTabIds = nextTabs;
        _statusMessage = result.summary;
      });
      return;
    }

    _activateDocumentList(
      activeDocs,
      targetId,
      syncActiveEditorText: safeToApplyActive,
      syncTitleController: safeToApplyActive || activeChanged,
    );
    setState(() {
      _statusMessage = result.summary;
    });
  }

  Future<void> _syncDriveInteractive() async {
    try {
      setState(() {
        _statusMessage = 'Connecting to Google Drive...';
      });
      if (!_driveService.isConnected) {
        final api = await _driveService.authenticate();
        if (api == null) {
          if (mounted) {
            setState(() => _statusMessage = 'Sign-in cancelled');
          }
          return;
        }
        _syncQueue.refreshBadgeFromService();
      }
      await _syncQueue.flushNow(
        interactive: true,
        mode: SyncMode.twoWay,
        showNotification: true,
      );
      if (_driveService.isConnected && _backgroundSyncEnabled) {
        unawaited(_backgroundSyncWorker.scheduleAndroidBackgroundSync());
      }
    } catch (e) {
      if (!mounted) return;
      final message = 'Sync error: $e';
      setState(() => _statusMessage = message);
      widget.notifications.notifyDrive(
        title: 'Drive sync failed',
        message: '$e',
        severity: NotificationSeverity.error,
        actionLabel: 'Reconnect',
        onAction: () => unawaited(_openDriveModal()),
      );
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Per-Tab Editor Controllers & Live Stats / Slash / Outline
  // ---------------------------------------------------------------------------

  _TabEditorState _ensureTabState(InkDocument doc) {
    return _tabStates.putIfAbsent(
      doc.id,
      () => _TabEditorState(initialText: doc.content),
    );
  }

  _TabEditorState? get _activeTabState {
    if (_activeDocId.isEmpty) return null;
    final doc = _activeDocument;
    if (doc == null) return null;
    return _ensureTabState(doc);
  }

  InkDocument? get _activeDocument {
    if (_documents.isEmpty) return null;
    for (final d in _documents) {
      if (d.id == _activeDocId) return d;
    }
    return _documents.first;
  }

  void _detachActiveEditorListener() {
    final prevId = _listenedDocId;
    final prevListener = _activeControllerListener;
    if (prevId != null && prevListener != null) {
      _tabStates[prevId]?.controller.removeListener(prevListener);
    }
    _listenedDocId = null;
    _activeControllerListener = null;
  }

  void _attachActiveEditorListener(String docId, _TabEditorState tabState) {
    if (_listenedDocId == docId && _activeControllerListener != null) return;
    _detachActiveEditorListener();
    void listener() => _onCursorOrSelectionChanged(tabState);
    tabState.controller.addListener(listener);
    _listenedDocId = docId;
    _activeControllerListener = listener;
  }

  void _onCursorOrSelectionChanged(_TabEditorState tabState) {
    final text = tabState.controller.text;
    final selection = tabState.controller.selection;
    tabState.lastSelection = selection;

    int nextLine = 1;
    int nextCol = 1;
    final offset = selection.baseOffset;
    if (offset >= 0 && offset <= text.length) {
      final before = text.substring(0, offset);
      final parts = before.split('\n');
      nextLine = parts.length;
      nextCol = parts.last.length + 1;
    } else {
      nextLine = text.isEmpty ? 1 : text.split('\n').length;
    }
    final trimmed = text.trim();
    final nextWords =
        trimmed.isEmpty ? 0 : trimmed.split(RegExp(r'\s+')).length;
    _statsNotifier.value = _EditorStats(
      line: nextLine,
      col: nextCol,
      wordCount: nextWords,
    );

    // Update live `/` slash command overlay
    final query = detectSlashQuery(tabState.controller.value);
    if (query == null) {
      if (_slashQuery != null) {
        setState(() {
          _slashQuery = null;
          _slashMatches = const <SlashItem>[];
          _slashSelectedIndex = 0;
        });
      }
    } else {
      final matches = filterSlashItems(query.query);
      setState(() {
        _slashQuery = query;
        _slashMatches = matches;
        if (_slashSelectedIndex >= matches.length) {
          _slashSelectedIndex = 0;
        }
      });
    }
  }

  void _applySlashItem(SlashItem item) {
    final tabState = _activeTabState;
    final query = _slashQuery;
    if (tabState == null || query == null) return;
    final updatedValue = applySlashSnippet(
      tabState.controller.value,
      query,
      item.snippet,
    );
    tabState.controller.value = updatedValue;
    setState(() {
      _slashQuery = null;
      _slashMatches = const <SlashItem>[];
      _slashSelectedIndex = 0;
    });
    _updateActiveContent(updatedValue.text);
    tabState.focusNode.requestFocus();
  }

  // ---------------------------------------------------------------------------
  // ID-Keyed Local Vault Loading & Saving
  // ---------------------------------------------------------------------------

  InkDocument _createStarterDoc() {
    final now = DateTime.now().toUtc();
    return InkDocument(
      id: 'doc-initial',
      title: 'untitled',
      content:
          '# InkMD Editor\n\nModern Markdown editor developed by **Crystal Studio Labs**.\n\n'
          '## Features\n- **Multi-Tab** offline vault\n- **KaTeX Math**: \$E = mc^2\$\n'
          '- **Google Drive** two-way sync\n\n```dart\nvoid main() => print("InkMD");\n```\n',
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> _loadVault() async {
    final loaded = await widget.vaultService.loadVault();
    List<InkDocument> docs = List<InkDocument>.from(loaded.documents);
    _tombstones = List<InkDocument>.from(loaded.tombstones);

    if (loaded.warning != null && loaded.warning!.isNotEmpty) {
      widget.notifications.notifySystem(
        title:
            loaded.recoveredFromCorruption ? 'Vault recovered' : 'Vault notice',
        message: loaded.warning!,
        severity: NotificationSeverity.warning,
        duration: const Duration(seconds: 6),
      );
    }

    InkDocument? externalDoc;
    final externalPath = widget.initialFilePath;
    if (externalPath != null && externalPath.trim().isNotEmpty) {
      externalDoc =
          await widget.vaultService.readExternalDocumentAsync(externalPath);
      if (externalDoc != null) {
        docs = [
          externalDoc,
          ...docs.where((d) => d.id != externalDoc!.id),
        ];
      } else {
        widget.notifications.notifySystem(
          title: 'Could not open file',
          message: 'Unsupported, binary, oversized (>5 MB), or missing file.',
          severity: NotificationSeverity.warning,
        );
      }
    }

    if (docs.isEmpty) {
      docs = [_createStarterDoc()];
    }

    if (!mounted) return;
    final targetId = externalDoc?.id ??
        (loaded.activeDocId != null &&
                docs.any((d) => d.id == loaded.activeDocId)
            ? loaded.activeDocId!
            : docs.first.id);
    _activateDocumentList(docs, targetId);

    final activeDoc = _activeDocument;
    if (activeDoc != null && loaded.documents.isEmpty) {
      await _persistSingleDocument(activeDoc, showStatus: false);
    }
  }

  void _activateDocumentList(
    List<InkDocument> docs,
    String activeId, {
    bool syncActiveEditorText = false,
    bool syncTitleController = true,
  }) {
    _debounceTimer?.cancel();
    final active = docs.firstWhere(
      (d) => d.id == activeId,
      orElse: () => docs.first,
    );
    final tabState = _ensureTabState(active);
    if (syncActiveEditorText && tabState.controller.text != active.content) {
      final prevSel = tabState.controller.selection;
      tabState.controller.value = TextEditingValue(
        text: active.content,
        selection: prevSel.isValid &&
                prevSel.baseOffset <= active.content.length &&
                prevSel.extentOffset <= active.content.length
            ? prevSel
            : TextSelection.collapsed(offset: active.content.length),
      );
    }

    // Prune closed/removed document states from _tabStates
    final validIds = docs.map((d) => d.id).toSet();
    final removedIds =
        _tabStates.keys.where((id) => !validIds.contains(id)).toList();
    for (final rid in removedIds) {
      if (rid == _listenedDocId) {
        _detachActiveEditorListener();
      }
      _tabStates.remove(rid)?.dispose();
    }

    final nextTabs = _openTabIds.where(validIds.contains).toList();
    if (!nextTabs.contains(active.id)) {
      nextTabs.add(active.id);
    }

    setState(() {
      _documents = docs;
      _activeDocId = active.id;
      _openTabIds = nextTabs;
      _slashQuery = null;
      _slashMatches = const <SlashItem>[];
      _slashSelectedIndex = 0;
    });

    if (syncTitleController) {
      _titleController.value = TextEditingValue(
        text: active.title,
        selection: TextSelection.collapsed(offset: active.title.length),
      );
    }
    _previewNotifier.value = active.content;
    _headingsNotifier.value = extractHeadings(active.content);
    _attachActiveEditorListener(active.id, tabState);
    _onCursorOrSelectionChanged(tabState);
  }

  void _switchToTab(String docId) {
    if (docId == _activeDocId) return;
    _debounceTimer?.cancel();
    _activateDocumentList(_documents, docId);
    unawaited(
      widget.vaultService.saveVaultIndex(
        [..._documents, ..._tombstones],
        activeDocId: docId,
      ),
    );
  }

  void _closeTab(String docId) {
    if (_openTabIds.length <= 1) return;
    _debounceTimer?.cancel();
    final nextTabs = _openTabIds.where((id) => id != docId).toList();
    if (docId == _activeDocId && nextTabs.isNotEmpty) {
      final nextId = nextTabs.last;
      final nextDoc = _documents.firstWhere(
        (d) => d.id == nextId,
        orElse: () => _documents.first,
      );
      final tabState = _ensureTabState(nextDoc);
      setState(() {
        _openTabIds = nextTabs;
        _activeDocId = nextDoc.id;
        _slashQuery = null;
        _slashMatches = const <SlashItem>[];
      });
      _titleController.text = nextDoc.title;
      _previewNotifier.value = nextDoc.content;
      _headingsNotifier.value = extractHeadings(nextDoc.content);
      _attachActiveEditorListener(nextDoc.id, tabState);
      _onCursorOrSelectionChanged(tabState);
    } else {
      setState(() {
        _openTabIds = nextTabs;
      });
    }
  }

  Future<bool> _persistSingleDocument(
    InkDocument doc, {
    String? explicitTitle,
    String? explicitFilename,
    bool showStatus = true,
  }) async {
    final reserved = _documents
        .where((d) => d.id != doc.id)
        .map((d) => d.effectiveStorageFilename)
        .toList();

    final result = await widget.vaultService.saveDocumentFile(
      doc,
      explicitTitle: explicitTitle,
      explicitFilename: explicitFilename,
      reservedFilenames: reserved,
      allDocuments: [
        ..._documents.where((d) => d.id != doc.id),
        doc,
        ..._tombstones
      ],
      activeDocId: _activeDocId,
    );

    if (!mounted) return result.ok;
    if (!result.ok) {
      final err = result.error ?? 'Failed to save ${doc.title}.md';
      setState(() => _statusMessage = 'Save error: $err');
      widget.notifications.notifySystem(
        title: 'Save failed',
        message: err,
        severity: NotificationSeverity.error,
      );
      return false;
    }

    final savedDoc = result.document;
    setState(() {
      _documents =
          _documents.map((d) => d.id == savedDoc.id ? savedDoc : d).toList();
      _dirtyDocIds.remove(savedDoc.id);
      if (showStatus) {
        final displayName =
            savedDoc.title.isEmpty ? 'untitled' : savedDoc.title;
        final hasExt =
            savedDoc.externalPath != null && savedDoc.externalPath!.isNotEmpty;
        _statusMessage =
            hasExt ? 'Saved $displayName.md to disk' : 'Saved $displayName.md';
      }
    });
    if (savedDoc.id == _activeDocId &&
        _titleController.text != savedDoc.title) {
      _titleController.value = TextEditingValue(
        text: savedDoc.title,
        selection: TextSelection.collapsed(offset: savedDoc.title.length),
      );
    }

    if (_driveService.isConnected) {
      _syncQueue.scheduleSaveSync(docId: savedDoc.id);
    }
    return true;
  }

  Future<void> _saveActiveDocument() async {
    _debounceTimer?.cancel();
    final activeDoc = _activeDocument;
    if (activeDoc == null) return;

    _previewNotifier.value = activeDoc.content;
    _headingsNotifier.value = extractHeadings(activeDoc.content);

    // Smart Save prompt on manual Ctrl+S / Save when document is untitled.
    if (activeDoc.isUntitled &&
        (activeDoc.externalPath == null || activeDoc.externalPath!.isEmpty)) {
      final suggested =
          slugifyFromContent(activeDoc.content, fallback: 'untitled');
      final entered = await _showTextPromptDialog(
        title: 'Save Note',
        initialValue: suggested,
        confirmLabel: 'Save',
        suffixText: '.md',
        helperText: 'Choose a filename for your note in the local vault.',
      );
      if (entered == null || !mounted) return;
      final clean = sanitizeFilename(
        entered,
        fallback: suggested,
        stripAnyMarkdownExtension: true,
      );
      final renamedDoc = activeDoc.copyWith(
        title: clean,
        updatedAt: DateTime.now().toUtc(),
        pendingDriveSync: _driveService.isConnected,
      );
      final reserved = _documents
          .where((d) => d.id != activeDoc.id)
          .map((d) => d.effectiveStorageFilename)
          .toList();
      final uniqueFilename = resolveCollisionSafeFilename(clean, reserved);
      await _persistSingleDocument(
        renamedDoc,
        explicitTitle: clean,
        explicitFilename: uniqueFilename,
      );
      return;
    }

    await _persistSingleDocument(
      activeDoc.copyWith(pendingDriveSync: _driveService.isConnected),
    );
  }

  void _updateActiveContent(String content) {
    InkDocument? updatedDoc;
    final now = DateTime.now().toUtc();
    _documents = _documents.map((d) {
      if (d.id != _activeDocId) return d;
      updatedDoc = d.copyWith(
        content: content,
        updatedAt: now,
        pendingDriveSync: _driveService.isConnected ? true : d.pendingDriveSync,
      );
      return updatedDoc!;
    }).toList();

    final wasDirty = _dirtyDocIds.contains(_activeDocId);
    _dirtyDocIds.add(_activeDocId);
    if (!wasDirty) {
      setState(() {});
    }

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 140), () {
      if (!mounted) return;
      _previewNotifier.value = content;
      _headingsNotifier.value = extractHeadings(content);
      if (widget.autoSave && updatedDoc != null) {
        unawaited(_persistSingleDocument(updatedDoc!, showStatus: false));
      }
    });
  }

  void _updateActiveTitle(String title) {
    InkDocument? updatedDoc;
    final now = DateTime.now().toUtc();
    setState(() {
      _documents = _documents.map((d) {
        if (d.id != _activeDocId) return d;
        updatedDoc = d.copyWith(
          title: title,
          updatedAt: now,
          pendingDriveSync:
              _driveService.isConnected ? true : d.pendingDriveSync,
        );
        return updatedDoc!;
      }).toList();
      _dirtyDocIds.add(_activeDocId);
    });
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted || !widget.autoSave || updatedDoc == null) return;
      // Auto-Save persists as ID-keyed .md so typing title never orphans files.
      unawaited(_persistSingleDocument(updatedDoc!, showStatus: false));
    });
  }

  void _insertSyntax(
    String prefix, [
    String suffix = '',
    String placeholder = 'text',
  ]) {
    final tabState = _activeTabState;
    if (tabState == null) return;
    final ctrl = tabState.controller;
    final selection = ctrl.selection;
    final text = ctrl.text;
    final start = selection.start >= 0 ? selection.start : text.length;
    final end = selection.end >= 0 ? selection.end : text.length;
    final selected = text.substring(start, end);
    final insertBody = selected.isNotEmpty ? selected : placeholder;
    final newText = text.replaceRange(start, end, '$prefix$insertBody$suffix');

    ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection(
        baseOffset: start + prefix.length,
        extentOffset: start + prefix.length + insertBody.length,
      ),
    );
    _updateActiveContent(newText);
  }

  String _nextAvailableNoteTitle() {
    final existing = _documents.map((d) => d.title.toLowerCase()).toSet();
    var idx = 1;
    while (existing.contains('note-$idx')) {
      idx++;
    }
    return 'note-$idx';
  }

  void _createNewDoc({String? title, String? content}) {
    final now = DateTime.now().toUtc();
    final noteTitle = (title != null && title.trim().isNotEmpty)
        ? title.trim()
        : _nextAvailableNoteTitle();
    final doc = InkDocument(
      id: 'doc-${now.microsecondsSinceEpoch}',
      title: noteTitle,
      content: content ?? '# $noteTitle\n\n',
      createdAt: now,
      updatedAt: now,
    );
    _activateDocumentList([doc, ..._documents], doc.id);
    unawaited(_persistSingleDocument(doc, showStatus: false));
  }

  void _handleToggleTaskAtLine(int lineIndex) {
    final tabState = _activeTabState;
    if (tabState == null) return;
    final nextText = toggleTaskAtLine(tabState.controller.text, lineIndex);
    if (nextText == tabState.controller.text) return;
    final sel = tabState.controller.selection;
    tabState.controller.value = TextEditingValue(
      text: nextText,
      selection: sel.isValid && sel.extentOffset <= nextText.length
          ? sel
          : TextSelection.collapsed(offset: nextText.length),
    );
    _previewNotifier.value = nextText;
    _updateActiveContent(nextText);
  }

  void _handleToggleTaskAtIndex(int taskIndex, bool nextChecked) {
    final tabState = _activeTabState;
    if (tabState == null) return;
    final nextText = toggleNthTask(tabState.controller.text, taskIndex);
    if (nextText == tabState.controller.text) return;
    final sel = tabState.controller.selection;
    tabState.controller.value = TextEditingValue(
      text: nextText,
      selection: sel.isValid && sel.extentOffset <= nextText.length
          ? sel
          : TextSelection.collapsed(offset: nextText.length),
    );
    _previewNotifier.value = nextText;
    _updateActiveContent(nextText);
  }

  void _handleWikiLinkTap(String target) {
    final normalized = sanitizeFilename(
      target,
      fallback: '',
      stripAnyMarkdownExtension: true,
    ).toLowerCase();
    if (normalized.isEmpty) return;
    final match = _documents.where((d) {
      final t = sanitizeFilename(
        d.title,
        fallback: '',
        stripAnyMarkdownExtension: true,
      ).toLowerCase();
      return t == normalized || d.id.toLowerCase() == normalized;
    }).firstOrNull;
    if (match != null) {
      _switchToTab(match.id);
      widget.notifications.notifySystem(
        title: 'Opened [[${match.title}]]',
        message: 'Navigated to linked note.',
        severity: NotificationSeverity.info,
        duration: const Duration(seconds: 2),
      );
    } else {
      _createNewDoc(
        title: target.trim(),
        content: '# ${target.trim()}\n\n',
      );
      widget.notifications.notifySystem(
        title: 'Created [[${target.trim()}]]',
        message: 'New note added to vault.',
        severity: NotificationSeverity.success,
        duration: const Duration(seconds: 2),
      );
    }
  }

  Future<void> _confirmAndDeleteDoc(InkDocument doc) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Note'),
        content: Text(
          'Delete "${doc.title.isEmpty ? 'untitled' : doc.title}.md" permanently?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final tombstone = await widget.vaultService.softDeleteDocument(doc);
    if (tombstone.driveFileId != null && tombstone.driveFileId!.isNotEmpty) {
      _tombstones = [
        ..._tombstones.where((t) => t.id != tombstone.id),
        tombstone,
      ];
    }

    final remaining = _documents.where((d) => d.id != doc.id).toList();
    _dirtyDocIds.remove(doc.id);
    if (remaining.isEmpty) {
      final fallback = _createStarterDoc().copyWith(
        updatedAt: DateTime.now().toUtc(),
      );
      _openTabIds = [fallback.id];
      _activateDocumentList([fallback], fallback.id);
      await _persistSingleDocument(fallback, showStatus: false);
    } else {
      _openTabIds = _openTabIds.where((id) => id != doc.id).toList();
      final nextActiveId = doc.id == _activeDocId
          ? (_openTabIds.isNotEmpty ? _openTabIds.last : remaining.first.id)
          : _activeDocId;
      _activateDocumentList(remaining, nextActiveId);
      await widget.vaultService.saveVaultIndex(
        [...remaining, ..._tombstones],
        activeDocId: nextActiveId,
      );
    }

    if (mounted) {
      setState(() => _statusMessage = 'Deleted ${doc.title}.md');
    }
    if (_driveService.isConnected && tombstone.driveFileId != null) {
      _syncQueue.scheduleSaveSync(docId: tombstone.id);
    }
  }

  Future<String?> _showTextPromptDialog({
    required String title,
    required String initialValue,
    required String confirmLabel,
    String? suffixText,
    String? helperText,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _TextPromptDialog(
        title: title,
        initialValue: initialValue,
        confirmLabel: confirmLabel,
        suffixText: suffixText,
        helperText: helperText,
      ),
    );
  }

  Future<String?> _showDuplicateNameDialog({
    required InkThemeSpec spec,
    required String displayName,
    required String locationLabel,
    required bool hasLocalExisting,
  }) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: spec.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: spec.border),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withAlpha(28),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: Color(0xFFF59E0B),
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Name Already Exists',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: spec.heading,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          '"$displayName" already exists in $locationLabel. Please choose a different name.',
          style: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: spec.textPrimary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Cancel'),
          ),
          if (hasLocalExisting)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: spec.border),
                foregroundColor: spec.textPrimary,
              ),
              onPressed: () => Navigator.pop(ctx, 'open'),
              child: const Text('Open Existing'),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: spec.accent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, 'change'),
            child: const Text('Change Name'),
          ),
        ],
      ),
    );
  }

  Future<void> _renameSpecificDoc(InkDocument doc, {String? seedTitle}) async {
    final spec =
        InkMdThemes.specOf(widget.effectiveTheme ?? widget.activeTheme);
    String currentSeed = seedTitle ?? doc.title;

    while (mounted) {
      final updated = await _showTextPromptDialog(
        title: 'Rename Note',
        initialValue: currentSeed,
        confirmLabel: 'Save',
        suffixText: '.md',
      );
      if (updated == null || updated.trim().isEmpty || !mounted) return;
      final clean = sanitizeFilename(
        updated.trim(),
        fallback: 'untitled',
        stripAnyMarkdownExtension: true,
      );
      currentSeed = clean;
      final targetBase = normalizeSyncBaseName(clean);

      // 1. Check local vault for duplicate normalized basename (excluding self).
      final localMatch = _documents
          .where(
            (d) =>
                d.id != doc.id && normalizeSyncBaseName(d.title) == targetBase,
          )
          .firstOrNull;

      // 2. Check Google Drive if connected and no local collision already found.
      String? remoteMatch;
      if (localMatch == null && _driveService.isConnected) {
        remoteMatch = await _driveService.checkRemoteNameExists(
          clean,
          excludeDriveFileId: doc.driveFileId,
        );
        if (!mounted) return;
      }

      if (localMatch != null || remoteMatch != null) {
        final locationLabel =
            localMatch != null ? 'your local vault' : 'Google Drive';
        final displayName = remoteMatch ?? '$clean.md';
        final action = await _showDuplicateNameDialog(
          spec: spec,
          displayName: displayName,
          locationLabel: locationLabel,
          hasLocalExisting: localMatch != null,
        );
        if (!mounted) return;
        if (action == 'open' && localMatch != null) {
          _switchToTab(localMatch.id);
          return;
        }
        if (action == 'change') {
          continue;
        }
        return;
      }

      final reserved = _documents
          .where((d) => d.id != doc.id)
          .map((d) => d.effectiveStorageFilename)
          .toList();
      final uniqueFilename = resolveCollisionSafeFilename(clean, reserved);
      final renamed = doc.copyWith(
        title: clean,
        updatedAt: DateTime.now().toUtc(),
        pendingDriveSync: _driveService.isConnected,
      );
      final saved = await _persistSingleDocument(
        renamed,
        explicitTitle: clean,
        explicitFilename: uniqueFilename,
      );
      if (saved &&
          _driveService.isConnected &&
          doc.driveFileId != null &&
          doc.driveFileId!.isNotEmpty) {
        unawaited(_driveService.renameRemoteFile(doc.driveFileId!, clean));
      }
      return;
    }
  }

  Future<void> _openLocalFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['md', 'markdown', 'mkd', 'mdx', 'txt'],
      withData: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.single;

    InkDocument? newDoc;
    if (picked.path != null && picked.path!.isNotEmpty) {
      newDoc =
          await widget.vaultService.readExternalDocumentAsync(picked.path!);
    }
    if (newDoc == null && picked.bytes != null) {
      try {
        final content = utf8.decode(picked.bytes!);
        if (!content.contains('\x00')) {
          final now = DateTime.now().toUtc();
          newDoc = InkDocument(
            id: 'local-${now.microsecondsSinceEpoch}',
            title: sanitizeFilename(
              picked.name,
              fallback: 'imported',
              stripAnyMarkdownExtension: true,
            ),
            content: content,
            createdAt: now,
            updatedAt: now,
          );
        }
      } catch (_) {
        newDoc = null;
      }
    }

    if (newDoc == null) {
      widget.notifications.notifySystem(
        title: 'Cannot open file',
        message: 'File must be valid UTF-8 Markdown under 5 MB.',
        severity: NotificationSeverity.warning,
      );
      return;
    }

    _activateDocumentList(
      [newDoc, ..._documents.where((d) => d.id != newDoc!.id)],
      newDoc.id,
    );
    await _persistSingleDocument(newDoc, showStatus: true);
  }

  Future<void> _saveLocalFile() async {
    final activeDoc = _activeDocument;
    if (activeDoc == null) return;
    final fileName = sanitizeFilename(
      _titleController.text,
      fallback: 'untitled',
      stripAnyMarkdownExtension: true,
    );
    final bytes = Uint8List.fromList(utf8.encode(activeDoc.content));
    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Markdown',
      fileName: '$fileName.md',
      bytes: bytes,
    );
    if (outputPath != null &&
        outputPath.isNotEmpty &&
        !outputPath.startsWith('content://') &&
        !kIsWeb) {
      try {
        await File(outputPath).writeAsBytes(bytes, flush: true);
      } catch (e) {
        widget.notifications.notifySystem(
          title: 'Export failed',
          message: '$e',
          severity: NotificationSeverity.error,
        );
        return;
      }
    }
    if (outputPath != null && mounted) {
      setState(() => _statusMessage = 'Exported $fileName.md');
      widget.notifications.notifySystem(
        title: 'Exported $fileName.md',
        message: 'Markdown file saved successfully.',
        severity: NotificationSeverity.success,
        duration: const Duration(seconds: 3),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Inline Find & Replace
  // ---------------------------------------------------------------------------

  List<int> _findMatchOffsets(String haystack, String needle) {
    if (needle.isEmpty) return const <int>[];
    final h = _findCaseSensitive ? haystack : haystack.toLowerCase();
    final n = _findCaseSensitive ? needle : needle.toLowerCase();
    final offsets = <int>[];
    var idx = 0;
    while (idx <= h.length - n.length) {
      final found = h.indexOf(n, idx);
      if (found < 0) break;
      offsets.add(found);
      idx = found + n.length;
    }
    return offsets;
  }

  void _openFindBar() {
    setState(() => _showFindBar = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _findFocusNode.requestFocus();
    });
  }

  void _closeFindBar() {
    setState(() => _showFindBar = false);
    _activeTabState?.focusNode.requestFocus();
  }

  void _jumpToFindMatch({int delta = 0}) {
    final tabState = _activeTabState;
    final needle = _findController.text;
    if (tabState == null || needle.isEmpty) return;
    final offsets = _findMatchOffsets(tabState.controller.text, needle);
    if (offsets.isEmpty) return;
    final nextIdx = (_findMatchIndex + delta) % offsets.length;
    final resolvedIdx = nextIdx < 0 ? offsets.length + nextIdx : nextIdx;
    final start = offsets[resolvedIdx];
    setState(() => _findMatchIndex = resolvedIdx);
    tabState.controller.selection = TextSelection(
      baseOffset: start,
      extentOffset: start + needle.length,
    );
  }

  void _replaceCurrentMatch() {
    final tabState = _activeTabState;
    final needle = _findController.text;
    if (tabState == null || needle.isEmpty) return;
    final text = tabState.controller.text;
    final offsets = _findMatchOffsets(text, needle);
    if (offsets.isEmpty) return;
    final safeIdx = _findMatchIndex % offsets.length;
    final start = offsets[safeIdx];
    final replacement = _replaceController.text;
    final nextText =
        text.replaceRange(start, start + needle.length, replacement);
    tabState.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + replacement.length),
    );
    _updateActiveContent(nextText);
    setState(() {});
  }

  void _replaceAllMatches() {
    final tabState = _activeTabState;
    final needle = _findController.text;
    if (tabState == null || needle.isEmpty) return;
    final text = tabState.controller.text;
    final offsets = _findMatchOffsets(text, needle);
    if (offsets.isEmpty) return;
    final replacement = _replaceController.text;
    final buf = StringBuffer();
    var cursor = 0;
    for (final start in offsets) {
      buf.write(text.substring(cursor, start));
      buf.write(replacement);
      cursor = start + needle.length;
    }
    buf.write(text.substring(cursor));
    final nextText = buf.toString();
    tabState.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
    );
    _updateActiveContent(nextText);
    setState(() {
      _findMatchIndex = 0;
      _statusMessage = 'Replaced ${offsets.length} matches';
    });
  }

  // ---------------------------------------------------------------------------
  // Modals & Navigation
  // ---------------------------------------------------------------------------

  Future<void> _openDriveModal() {
    return showDriveConnectDialog(
      context: context,
      driveService: _driveService,
      lastStatusMessage: _statusMessage,
      onSyncPressed: _syncDriveInteractive,
      onDisconnectPressed: () async {
        unawaited(_backgroundSyncWorker.cancelAndroidBackgroundSync());
        await _syncQueue.disconnect();
        if (mounted) {
          setState(() => _statusMessage = 'Disconnected Google Drive');
        }
      },
      syncQueue: _syncQueue,
      lastSyncedAt: _syncQueue.lastSyncedAt,
      badgeState: _syncQueue.badgeState,
      autoSyncEnabled: _syncQueue.autoSyncEnabled,
      onAutoSyncChanged: (enabled) => _syncQueue.setAutoSyncEnabled(enabled),
    );
  }

  Widget _buildSettingsView({
    required BuildContext routeContext,
    required bool isModal,
  }) {
    return ValueListenableBuilder<int>(
      valueListenable: _settingsUiRevision,
      builder: (_, __, ___) => SettingsScreen(
        activeTheme: widget.activeTheme,
        followSystem: widget.followSystem,
        fontSize: widget.fontSize,
        lineHeight: widget.lineHeight,
        workspacePath: widget.workspacePath,
        docCount: _documents.length,
        driveConnected: _driveService.isConnected,
        driveEmail: _driveService.connectedEmail,
        autoSave: widget.autoSave,
        notifyDriveSync: widget.notifications.notifyDriveSync,
        notifyAppUpdates: widget.notifications.notifyAppUpdates,
        notifyOsAlerts: widget.notifications.notifyOsAlerts,
        updateStateListenable: widget.updateCoordinator.stateNotifier,
        isModal: isModal,
        onClose: () {
          if (Navigator.of(routeContext).canPop()) {
            Navigator.of(routeContext).pop();
          }
        },
        notificationsPermissionGranted: _permissionStatus.notificationsGranted,
        onRequestNotificationPermission: () =>
            unawaited(_requestNotificationPermission()),
        onRequestBatteryOptimization:
            (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                ? () => unawaited(_requestBatteryOptimization())
                : null,
        backgroundSyncEnabled: _backgroundSyncEnabled,
        onToggleBackgroundSync: (next) =>
            unawaited(_toggleBackgroundSync(next)),
        onChangeTheme: widget.onChangeTheme,
        onToggleFollowSystem: widget.onToggleFollowSystem,
        onChangeFontSize: widget.onChangeFontSize,
        onChangeLineHeight: widget.onChangeLineHeight,
        onToggleAutoSave: (next) {
          widget.onToggleAutoSave(next);
          if (next) {
            unawaited(_saveActiveDocument());
          }
        },
        onToggleNotifyDriveSync: (v) =>
            unawaited(widget.notifications.setNotifyDriveSync(v)),
        onToggleNotifyAppUpdates: (v) =>
            unawaited(widget.notifications.setNotifyAppUpdates(v)),
        onToggleNotifyOsAlerts: (v) =>
            unawaited(widget.notifications.setNotifyOsAlerts(v)),
        onChooseStorageFolder: () async {
          final chosen = await widget.onChooseStorageFolder();
          if (chosen != null) {
            await widget.vaultService.syncDocumentsToDisk(
              _documents,
              activeDocId: _activeDocId,
            );
            if (mounted) {
              setState(() => _statusMessage = 'Offline vault set to $chosen');
            }
          }
          return chosen;
        },
        onOpenDriveSync: () => unawaited(_openDriveModal()),
        onReplayTutorial: () {
          if (Navigator.of(routeContext).canPop()) {
            Navigator.of(routeContext).pop();
          }
          widget.onReplayTutorial();
        },
      ),
    );
  }

  void _openSettings() {
    final isDesktopModal = MediaQuery.sizeOf(context).width >= 720;
    if (isDesktopModal) {
      unawaited(
        showDialog<void>(
          context: context,
          barrierDismissible: true,
          builder: (dialogContext) => _buildSettingsView(
            routeContext: dialogContext,
            isModal: true,
          ),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => _buildSettingsView(
          routeContext: routeContext,
          isModal: false,
        ),
      ),
    );
  }

  void _openAbout() {
    final spec =
        InkMdThemes.specOf(widget.effectiveTheme ?? widget.activeTheme);
    final isDesktopModal = MediaQuery.sizeOf(context).width >= 720;
    if (isDesktopModal) {
      unawaited(
        showDialog<void>(
          context: context,
          barrierDismissible: true,
          builder: (dialogContext) => AboutScreen(
            themeSpec: spec,
            docCount: _documents.length,
            workspacePath: widget.workspacePath,
            driveConnected: _driveService.isConnected,
            driveEmail: _driveService.connectedEmail,
            updateStateListenable: widget.updateCoordinator.stateNotifier,
            isModal: true,
            onClose: () {
              if (Navigator.of(dialogContext).canPop()) {
                Navigator.of(dialogContext).pop();
              }
            },
            onReplayTutorial: () {
              if (Navigator.of(dialogContext).canPop()) {
                Navigator.of(dialogContext).pop();
              }
              widget.onReplayTutorial();
            },
            onOpenSettings: () {
              if (Navigator.of(dialogContext).canPop()) {
                Navigator.of(dialogContext).pop();
              }
              _openSettings();
            },
          ),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => AboutScreen(
          themeSpec: spec,
          docCount: _documents.length,
          workspacePath: widget.workspacePath,
          driveConnected: _driveService.isConnected,
          driveEmail: _driveService.connectedEmail,
          updateStateListenable: widget.updateCoordinator.stateNotifier,
          onReplayTutorial: () {
            if (Navigator.of(routeContext).canPop()) {
              Navigator.of(routeContext).pop();
            }
            widget.onReplayTutorial();
          },
          onOpenSettings: _openSettings,
        ),
      ),
    );
  }

  Future<void> _showMobileRenameDialog() async {
    final activeDoc = _activeDocument;
    if (activeDoc == null) return;
    await _renameSpecificDoc(activeDoc);
  }

  Future<void> _showMobileOutlineSheet(InkThemeSpec spec) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: spec.surface,
      builder: (ctx) => SafeArea(
        child: ValueListenableBuilder<List<InkHeading>>(
          valueListenable: _headingsNotifier,
          builder: (_, headings, __) => ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.6,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Text(
                    'OUTLINE (${headings.length})',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: spec.heading,
                    ),
                  ),
                ),
                Divider(height: 1, color: spec.border),
                if (headings.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'Add Markdown headings (# H1, ## H2) to build an outline.',
                      style: TextStyle(color: spec.textMuted, fontSize: 12.5),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: headings.length,
                      itemBuilder: (_, idx) {
                        final h = headings[idx];
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.only(
                            left: 16 +
                                ((h.level - 1).clamp(0, 4) * 14).toDouble(),
                            right: 16,
                          ),
                          title: Text(
                            h.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: h.level <= 2 ? 13 : 12,
                              fontWeight: h.level == 1
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: spec.textPrimary,
                            ),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() => _viewMode = FlutterViewMode.preview);
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              _previewController.scrollToHeading(h.slug);
                            });
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Reusable UI Builders
  // ---------------------------------------------------------------------------

  Widget _buildToolbarItems(InkThemeSpec spec) {
    final tabState = _activeTabState;
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: [
        if (tabState != null)
          ValueListenableBuilder<UndoHistoryValue>(
            valueListenable: tabState.undoController,
            builder: (_, value, __) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.undo, size: 18),
                  tooltip: 'Undo',
                  onPressed:
                      value.canUndo ? tabState.undoController.undo : null,
                ),
                IconButton(
                  icon: const Icon(Icons.redo, size: 18),
                  tooltip: 'Redo',
                  onPressed:
                      value.canRedo ? tabState.undoController.redo : null,
                ),
              ],
            ),
          ),
        IconButton(
          icon: Icon(Icons.bolt, size: 19, color: spec.accent),
          tooltip: 'Slash Commands',
          onPressed: () async {
            final snippet = await showSlashMenuSheet(context);
            if (snippet != null) _insertSyntax(snippet, '', '');
          },
        ),
        IconButton(
          icon: const Icon(Icons.title, size: 18),
          tooltip: 'H1',
          onPressed: () => _insertSyntax('# ', '', 'Heading'),
        ),
        IconButton(
          icon: const Icon(Icons.format_bold, size: 18),
          tooltip: 'Bold',
          onPressed: () => _insertSyntax('**', '**', 'bold'),
        ),
        IconButton(
          icon: const Icon(Icons.format_italic, size: 18),
          tooltip: 'Italic',
          onPressed: () => _insertSyntax('*', '*', 'italic'),
        ),
        IconButton(
          icon: const Icon(Icons.code, size: 18),
          tooltip: 'Code',
          onPressed: () => _insertSyntax('`', '`', 'code'),
        ),
        IconButton(
          icon: const Icon(Icons.format_list_bulleted, size: 18),
          tooltip: 'List',
          onPressed: () => _insertSyntax('- ', '', 'item'),
        ),
        IconButton(
          icon: const Icon(Icons.check_box_outlined, size: 18),
          tooltip: 'Task',
          onPressed: () => _insertSyntax('- [ ] ', '', 'task'),
        ),
        IconButton(
          icon: const Icon(Icons.format_quote, size: 18),
          tooltip: 'Quote',
          onPressed: () => _insertSyntax('> ', '', 'quote'),
        ),
        IconButton(
          icon: const Icon(Icons.link, size: 18),
          tooltip: 'Link',
          onPressed: () => _insertSyntax('[', '](https://)', 'link'),
        ),
        IconButton(
          icon: const Icon(Icons.functions, size: 18),
          tooltip: 'Math',
          onPressed: () => _insertSyntax('\n\$\$\n', '\n\$\$\n', 'E = mc^2'),
        ),
        IconButton(
          icon: const Icon(Icons.search, size: 18),
          tooltip: 'Find & Replace (Ctrl+F)',
          onPressed: _openFindBar,
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: FilterChip(
            label: Text(
              widget.autoSave ? 'Auto-Save: On' : 'Auto-Save: Off',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
            selected: widget.autoSave,
            onSelected: (next) {
              widget.onToggleAutoSave(next);
              if (next) {
                unawaited(_saveActiveDocument());
              }
            },
            visualDensity: VisualDensity.compact,
          ),
        ),
      ],
    );
  }

  Widget _buildDriveStatusPill(InkThemeSpec spec, {required bool compact}) {
    final badge = _syncQueue.badgeState;
    final ({String label, Color dot}) info = switch (badge) {
      SyncBadgeState.syncing => (label: 'Syncing', dot: spec.accent),
      SyncBadgeState.synced => (label: 'Synced', dot: const Color(0xFF10B981)),
      SyncBadgeState.pending => (
          label: 'Pending',
          dot: const Color(0xFFF59E0B),
        ),
      SyncBadgeState.error => (label: 'Error', dot: const Color(0xFFDC2626)),
      SyncBadgeState.idle => (label: 'Connected', dot: const Color(0xFF10B981)),
      SyncBadgeState.disconnected => (label: 'Drive', dot: spec.textMuted),
    };

    if (compact) {
      return Semantics(
        button: true,
        label: 'Google Drive Sync: ${info.label}',
        child: IconButton(
          onPressed: () => unawaited(_openDriveModal()),
          tooltip: 'Google Drive Sync (${info.label})',
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const _GoogleDriveGlyph(size: 19),
              if (badge != SyncBadgeState.disconnected)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: info.dot,
                      shape: BoxShape.circle,
                      border: Border.all(color: spec.surface, width: 1.2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: InkWell(
        onTap: () => unawaited(_openDriveModal()),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: spec.background,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: badge == SyncBadgeState.error
                  ? const Color(0xFFDC2626).withAlpha(140)
                  : spec.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (badge == SyncBadgeState.syncing)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: spec.accent,
                  ),
                )
              else
                const _GoogleDriveGlyph(size: 14),
              const SizedBox(width: 6),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: info.dot,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                info.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: spec.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVaultSidebar(InkThemeSpec spec, {required bool inDrawer}) {
    return Container(
      width: inDrawer ? null : 230,
      decoration: BoxDecoration(
        color: spec.surface,
        border: inDrawer ? null : Border(right: BorderSide(color: spec.border)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: spec.background,
              border: Border(bottom: BorderSide(color: spec.border)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkMdLogo(themeSpec: spec, size: 22, borderRadius: 6),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'VAULT (${_documents.length})',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12.5,
                            color: spec.heading,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.add, color: spec.accent, size: 19),
                  tooltip: 'New Note',
                  onPressed: () {
                    _createNewDoc();
                    if (inDrawer) Navigator.pop(context);
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: Material(
              color: Colors.transparent,
              child: ListView.builder(
                itemCount: _documents.length,
                itemBuilder: (_, idx) {
                  final doc = _documents[idx];
                  final active = doc.id == _activeDocId;
                  final displayName =
                      '${doc.title.isEmpty ? 'untitled' : doc.title}.md';
                  return ListTile(
                    dense: !inDrawer,
                    selected: active,
                    selectedTileColor: spec.hover,
                    leading: Icon(
                      Icons.description_outlined,
                      size: 17,
                      color: active ? spec.accent : spec.textMuted,
                    ),
                    title: Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            active ? FontWeight.w600 : FontWeight.normal,
                        color: active ? spec.heading : spec.textPrimary,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: spec.textMuted,
                          ),
                          tooltip: 'Rename',
                          onPressed: () => unawaited(_renameSpecificDoc(doc)),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 16,
                            color: Color(0xFFDC2626),
                          ),
                          tooltip: 'Delete Note',
                          onPressed: () => unawaited(_confirmAndDeleteDoc(doc)),
                        ),
                      ],
                    ),
                    onTap: () {
                      _switchToTab(doc.id);
                      if (inDrawer) Navigator.pop(context);
                    },
                  );
                },
              ),
            ),
          ),
          if (inDrawer) ...[
            Divider(height: 1, color: spec.border),
            ListTile(
              leading: Icon(
                Icons.settings_outlined,
                size: 18,
                color: spec.textSecondary,
              ),
              title: Text(
                'Settings',
                style: TextStyle(fontSize: 13, color: spec.textPrimary),
              ),
              onTap: () {
                Navigator.pop(context);
                _openSettings();
              },
            ),
            ListTile(
              leading: Icon(
                Icons.info_outline,
                size: 18,
                color: spec.textSecondary,
              ),
              title: Text(
                'About InkMD',
                style: TextStyle(fontSize: 13, color: spec.textPrimary),
              ),
              onTap: () {
                Navigator.pop(context);
                _openAbout();
              },
            ),
            ListTile(
              leading: Icon(
                Icons.school_outlined,
                size: 18,
                color: spec.textSecondary,
              ),
              title: Text(
                'Welcome Intro',
                style: TextStyle(fontSize: 13, color: spec.textPrimary),
              ),
              onTap: () {
                Navigator.pop(context);
                widget.onReplayTutorial();
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOutlineSidebar(InkThemeSpec spec) {
    return Container(
      width: 210,
      decoration: BoxDecoration(
        color: spec.surface,
        border: Border(left: BorderSide(color: spec.border)),
      ),
      child: ValueListenableBuilder<List<InkHeading>>(
        valueListenable: _headingsNotifier,
        builder: (_, headings, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: spec.background,
                border: Border(bottom: BorderSide(color: spec.border)),
              ),
              child: Text(
                'OUTLINE (${headings.length})',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: spec.heading,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            Expanded(
              child: headings.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'No headings yet.',
                        style: TextStyle(color: spec.textMuted, fontSize: 12),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: headings.length,
                      itemBuilder: (_, idx) {
                        final h = headings[idx];
                        return InkWell(
                          onTap: () =>
                              _previewController.scrollToHeading(h.slug),
                          child: Padding(
                            padding: EdgeInsets.only(
                              left: 12 +
                                  ((h.level - 1).clamp(0, 4) * 12).toDouble(),
                              right: 10,
                              top: 6,
                              bottom: 6,
                            ),
                            child: Text(
                              h.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: h.level <= 2 ? 12.5 : 11.5,
                                fontWeight: h.level == 1
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: spec.textPrimary,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFindReplaceBar(InkThemeSpec spec) {
    final tabState = _activeTabState;
    final needle = _findController.text;
    final count = tabState == null
        ? 0
        : _findMatchOffsets(tabState.controller.text, needle).length;
    final label = needle.isEmpty
        ? '0/0'
        : (count == 0 ? '0/0' : '${(_findMatchIndex % count) + 1}/$count');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: spec.surface,
        border: Border(bottom: BorderSide(color: spec.border)),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 170,
            child: TextField(
              controller: _findController,
              focusNode: _findFocusNode,
              onChanged: (_) => setState(() => _findMatchIndex = 0),
              onSubmitted: (_) => _jumpToFindMatch(delta: 1),
              style: TextStyle(fontSize: 12.5, color: spec.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Find...',
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                filled: true,
                fillColor: spec.background,
                border: OutlineInputBorder(
                  borderSide: BorderSide(color: spec.border),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 150,
            child: TextField(
              controller: _replaceController,
              style: TextStyle(fontSize: 12.5, color: spec.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Replace...',
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                filled: true,
                fillColor: spec.background,
                border: OutlineInputBorder(
                  borderSide: BorderSide(color: spec.border),
                ),
              ),
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: spec.textMuted,
            ),
          ),
          FilterChip(
            label: const Text('Aa', style: TextStyle(fontSize: 11)),
            selected: _findCaseSensitive,
            visualDensity: VisualDensity.compact,
            onSelected: (next) => setState(() => _findCaseSensitive = next),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.keyboard_arrow_up, size: 18),
            tooltip: 'Previous match',
            onPressed: () => _jumpToFindMatch(delta: -1),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.keyboard_arrow_down, size: 18),
            tooltip: 'Next match',
            onPressed: () => _jumpToFindMatch(delta: 1),
          ),
          TextButton(
            onPressed: _replaceCurrentMatch,
            child: const Text('Replace', style: TextStyle(fontSize: 12)),
          ),
          TextButton(
            onPressed: _replaceAllMatches,
            child: const Text('All', style: TextStyle(fontSize: 12)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 17),
            tooltip: 'Close Find',
            onPressed: _closeFindBar,
          ),
        ],
      ),
    );
  }

  Widget _buildEditor(InkThemeSpec spec) {
    final tabState = _activeTabState;
    if (tabState == null) {
      return Container(color: spec.background);
    }

    return Stack(
      children: [
        Container(
          color: spec.background,
          padding: const EdgeInsets.all(18),
          child: TextField(
            controller: tabState.controller,
            undoController: tabState.undoController,
            scrollController: tabState.scrollController,
            focusNode: tabState.focusNode,
            maxLines: null,
            expands: true,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: widget.fontSize,
              height: widget.lineHeight,
              color: spec.textPrimary,
            ),
            cursorColor: spec.accent,
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: 'Start typing Markdown...',
              hintStyle: TextStyle(color: spec.textMuted),
            ),
            onChanged: _updateActiveContent,
          ),
        ),
        if (_slashQuery != null && _slashMatches.isNotEmpty)
          Positioned(
            left: 18,
            bottom: 14,
            right: 18,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: SlashCommandOverlay(
                items: _slashMatches,
                selectedIndex: _slashSelectedIndex,
                onSelect: _applySlashItem,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPreviewPane(InkThemeSpec spec) {
    final activeDoc = _activeDocument;
    String? docDir;
    final extPath = activeDoc?.externalPath;
    if (extPath != null &&
        extPath.isNotEmpty &&
        !extPath.startsWith('content://')) {
      docDir = File(extPath).parent.path;
    } else {
      docDir = widget.workspacePath;
    }

    return RepaintBoundary(
      child: ValueListenableBuilder<String>(
        valueListenable: _previewNotifier,
        builder: (_, previewText, __) => InkMarkdownPreview(
          data: previewText,
          baseFontSize: widget.fontSize + 1,
          lineHeight: widget.lineHeight,
          themeSpec: spec,
          documentDirectory: docDir,
          controller: _previewController,
          onToggleTask: _handleToggleTaskAtLine,
          onToggleTaskAtIndex: _handleToggleTaskAtIndex,
          onWikiLinkTap: _handleWikiLinkTap,
        ),
      ),
    );
  }

  Widget _buildToastOverlay(InkThemeSpec spec) {
    return ListenableBuilder(
      listenable: widget.notifications,
      builder: (_, __) {
        final items = widget.notifications.activeNotifications;
        if (items.isEmpty) return const SizedBox.shrink();
        final latest = items.last;
        final accent = switch (latest.severity) {
          NotificationSeverity.success => const Color(0xFF10B981),
          NotificationSeverity.warning => const Color(0xFFF59E0B),
          NotificationSeverity.error => const Color(0xFFDC2626),
          NotificationSeverity.info => spec.accent,
        };
        return Positioned(
          right: 14,
          bottom: 40,
          child: IgnorePointer(
            ignoring: false,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Material(
                elevation: 6,
                color: spec.surface,
                borderRadius: BorderRadius.circular(11),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: accent.withAlpha(140)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 4,
                        height: 32,
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              latest.title,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: spec.heading,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              latest.message,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: spec.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (latest.actionLabel != null &&
                          latest.onAction != null) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: accent,
                          ),
                          onPressed: () {
                            widget.notifications.dismiss(latest.id);
                            latest.onAction?.call();
                          },
                          child: Text(
                            latest.actionLabel!,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        iconSize: 15,
                        color: spec.textMuted,
                        onPressed: () =>
                            widget.notifications.dismiss(latest.id),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final spec =
        InkMdThemes.specOf(widget.effectiveTheme ?? widget.activeTheme);
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 768;
    final isDesktop = screenWidth >= 1024;
    final isCompactMobile = screenWidth < 600;

    final effectiveMode = !isWide && _viewMode == FlutterViewMode.split
        ? FlutterViewMode.editor
        : _viewMode;
    final activeDoc = _activeDocument;
    final mobileDisplayTitle =
        '${(activeDoc == null || activeDoc.title.isEmpty) ? 'untitled' : activeDoc.title}.md';

    return PopScope<Object?>(
      canPop: _dirtyDocIds.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldPop = await _confirmUnsavedExit();
        if (shouldPop && context.mounted) {
          unawaited(SystemNavigator.pop());
        }
      },
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
              unawaited(_saveActiveDocument()),
          const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () =>
              unawaited(_saveActiveDocument()),
          const SingleActivator(LogicalKeyboardKey.keyF, control: true):
              _openFindBar,
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
              _openFindBar,
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_slashQuery != null) {
              setState(() {
                _slashQuery = null;
                _slashMatches = const <SlashItem>[];
              });
            } else if (_showFindBar) {
              _closeFindBar();
            }
          },
        },
        child: Scaffold(
          drawer: Drawer(
            backgroundColor: spec.surface,
            child: SafeArea(child: _buildVaultSidebar(spec, inDrawer: true)),
          ),
          appBar: AppBar(
            backgroundColor: spec.surface,
            surfaceTintColor: Colors.transparent,
            titleSpacing:
                isCompactMobile ? 0 : NavigationToolbar.kMiddleSpacing,
            bottom: isCompactMobile
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(34),
                    child: Container(
                      height: 34,
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: spec.surface,
                        border: Border(
                          top: BorderSide(color: spec.border),
                          bottom: BorderSide(color: spec.border),
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          onTap: () => unawaited(_showMobileRenameDialog()),
                          borderRadius: BorderRadius.circular(6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.description_outlined,
                                size: 14,
                                color: spec.textMuted,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  mobileDisplayTitle,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    color: spec.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.edit_outlined,
                                size: 12,
                                color: spec.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : PreferredSize(
                    preferredSize: const Size.fromHeight(44),
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: spec.surface,
                        border: Border(
                          top: BorderSide(color: spec.border),
                          bottom: BorderSide(color: spec.border),
                        ),
                      ),
                      child: _buildToolbarItems(spec),
                    ),
                  ),
            title: Row(
              mainAxisSize:
                  isCompactMobile ? MainAxisSize.min : MainAxisSize.max,
              children: [
                InkMdLogo(themeSpec: spec, size: 24, borderRadius: 6),
                const SizedBox(width: 8),
                Text(
                  'INK',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: spec.heading,
                  ),
                ),
                Text(
                  'MD',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: spec.accent,
                  ),
                ),
                if (!isCompactMobile) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _titleController,
                      onChanged: _updateActiveTitle,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        color: spec.textPrimary,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        filled: true,
                        fillColor: spec.background,
                        border: OutlineInputBorder(
                          borderSide: BorderSide(color: spec.border),
                        ),
                        suffixText: '.md',
                      ),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              if (isDesktop) ...[
                IconButton(
                  icon: Icon(
                    _showVaultSidebar
                        ? Icons.view_sidebar
                        : Icons.view_sidebar_outlined,
                    size: 19,
                    color: _showVaultSidebar ? spec.accent : null,
                  ),
                  tooltip: 'Toggle Vault Sidebar',
                  onPressed: () =>
                      setState(() => _showVaultSidebar = !_showVaultSidebar),
                ),
                IconButton(
                  icon: Icon(
                    Icons.toc_rounded,
                    size: 19,
                    color: _showOutlineSidebar ? spec.accent : null,
                  ),
                  tooltip: 'Toggle Outline Sidebar',
                  onPressed: () => setState(
                    () => _showOutlineSidebar = !_showOutlineSidebar,
                  ),
                ),
              ],
              IconButton(
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      Icons.save_outlined,
                      size: 19,
                      color: _dirtyDocIds.contains(_activeDocId)
                          ? spec.accent
                          : null,
                    ),
                    if (_dirtyDocIds.contains(_activeDocId))
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: spec.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
                onPressed: () => unawaited(_saveActiveDocument()),
                tooltip: 'Save Note (Ctrl+S)',
              ),
              IconButton(
                icon: Icon(
                  effectiveMode == FlutterViewMode.preview
                      ? Icons.edit
                      : effectiveMode == FlutterViewMode.editor
                          ? Icons.visibility
                          : Icons.vertical_split,
                  size: 19,
                ),
                onPressed: () {
                  setState(() {
                    if (isWide) {
                      _viewMode = FlutterViewMode.values[(_viewMode.index + 1) %
                          FlutterViewMode.values.length];
                    } else {
                      _viewMode = effectiveMode == FlutterViewMode.editor
                          ? FlutterViewMode.preview
                          : FlutterViewMode.editor;
                    }
                  });
                },
                tooltip: 'Switch View Mode',
              ),
              _buildDriveStatusPill(spec, compact: screenWidth < 900),
              if (!isCompactMobile) ...[
                IconButton(
                  icon: const Icon(Icons.palette_outlined, size: 19),
                  onPressed: widget.onCycleTheme,
                  tooltip: 'Theme: ${spec.label}',
                ),
                IconButton(
                  icon: const Icon(Icons.settings_outlined, size: 19),
                  onPressed: _openSettings,
                  tooltip: 'Settings',
                ),
                IconButton(
                  icon: const Icon(Icons.info_outline, size: 19),
                  onPressed: _openAbout,
                  tooltip: 'About InkMD',
                ),
                IconButton(
                  icon: const Icon(Icons.folder_open, size: 20),
                  onPressed: () => unawaited(_openLocalFile()),
                  tooltip: 'Open .md',
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  onPressed: () {
                    final doc = _activeDocument;
                    if (doc != null) {
                      unawaited(
                          Clipboard.setData(ClipboardData(text: doc.content)));
                    }
                  },
                  tooltip: 'Copy Markdown',
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: spec.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () => unawaited(_saveLocalFile()),
                    icon: const Icon(Icons.download, size: 16),
                    label: screenWidth >= 960
                        ? const Text(
                            'EXPORT',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ] else
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'new') _createNewDoc();
                    if (value == 'find') _openFindBar();
                    if (value == 'outline') {
                      unawaited(_showMobileOutlineSheet(spec));
                    }
                    if (value == 'delete' && activeDoc != null) {
                      unawaited(_confirmAndDeleteDoc(activeDoc));
                    }
                    if (value == 'open') unawaited(_openLocalFile());
                    if (value == 'export') unawaited(_saveLocalFile());
                    if (value == 'copy' && activeDoc != null) {
                      unawaited(
                        Clipboard.setData(
                          ClipboardData(text: activeDoc.content),
                        ),
                      );
                    }
                    if (value == 'theme') widget.onCycleTheme();
                    if (value == 'settings') _openSettings();
                    if (value == 'about') _openAbout();
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'new', child: Text('New Note')),
                    const PopupMenuItem(
                      value: 'find',
                      child: Text('Find & Replace'),
                    ),
                    const PopupMenuItem(
                      value: 'outline',
                      child: Text('Outline'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete Current Note'),
                    ),
                    const PopupMenuItem(
                      value: 'open',
                      child: Text('Open .md File'),
                    ),
                    const PopupMenuItem(
                      value: 'export',
                      child: Text('Export .md'),
                    ),
                    const PopupMenuItem(
                      value: 'copy',
                      child: Text('Copy Markdown'),
                    ),
                    PopupMenuItem(
                      value: 'theme',
                      child: Text('Cycle Theme (${spec.label})'),
                    ),
                    const PopupMenuItem(
                      value: 'settings',
                      child: Text('Settings'),
                    ),
                    const PopupMenuItem(
                      value: 'about',
                      child: Text('About InkMD'),
                    ),
                  ],
                ),
            ],
          ),
          body: Stack(
            children: [
              Row(
                children: [
                  if (isDesktop && _showVaultSidebar)
                    _buildVaultSidebar(spec, inDrawer: false),
                  Expanded(
                    child: Column(
                      children: [
                        if (_showFindBar) _buildFindReplaceBar(spec),
                        if (_openTabIds.isNotEmpty)
                          Container(
                            height: 36,
                            decoration: BoxDecoration(
                              color: spec.background,
                              border: Border(
                                bottom: BorderSide(color: spec.border),
                              ),
                            ),
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              children: [
                                for (final doc in _documents
                                    .where((d) => _openTabIds.contains(d.id)))
                                  Padding(
                                    padding:
                                        const EdgeInsets.only(right: 4, top: 4),
                                    child: InkWell(
                                      onTap: () => _switchToTab(doc.id),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: doc.id == _activeDocId
                                              ? spec.surface
                                              : Colors.transparent,
                                          border: Border(
                                            bottom: BorderSide(
                                              color: doc.id == _activeDocId
                                                  ? spec.accent
                                                  : Colors.transparent,
                                              width: 2,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Text(
                                              '${doc.title.isEmpty ? 'untitled' : doc.title}.md',
                                              style: TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 12,
                                                color: spec.textPrimary,
                                              ),
                                            ),
                                            if (_dirtyDocIds
                                                .contains(doc.id)) ...[
                                              const SizedBox(width: 4),
                                              Container(
                                                width: 5,
                                                height: 5,
                                                decoration: BoxDecoration(
                                                  color: spec.accent,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                            ],
                                            if (_openTabIds.length > 1) ...[
                                              const SizedBox(width: 6),
                                              GestureDetector(
                                                onTap: () => _closeTab(doc.id),
                                                child: Icon(
                                                  Icons.close,
                                                  size: 13,
                                                  color: spec.textMuted,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        Expanded(
                          child: effectiveMode == FlutterViewMode.split
                              ? LayoutBuilder(
                                  builder: (_, constraints) {
                                    final totalW = (constraints.maxWidth - 6)
                                        .clamp(480.0, double.infinity);
                                    final leftW = (totalW * _splitRatio)
                                        .clamp(220.0, totalW - 220.0);
                                    return Row(
                                      children: [
                                        SizedBox(
                                          width: leftW,
                                          child: _buildEditor(spec),
                                        ),
                                        MouseRegion(
                                          cursor:
                                              SystemMouseCursors.resizeColumn,
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onHorizontalDragUpdate: (details) {
                                              setState(() {
                                                _splitRatio = ((leftW +
                                                            details.delta.dx) /
                                                        totalW)
                                                    .clamp(0.25, 0.75);
                                              });
                                            },
                                            child: Container(
                                              width: 6,
                                              color: spec.border,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                            child: _buildPreviewPane(spec)),
                                      ],
                                    );
                                  },
                                )
                              : (effectiveMode == FlutterViewMode.preview
                                  ? _buildPreviewPane(spec)
                                  : _buildEditor(spec)),
                        ),
                        if (isCompactMobile &&
                            effectiveMode == FlutterViewMode.editor)
                          Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: spec.surface,
                              border:
                                  Border(top: BorderSide(color: spec.border)),
                            ),
                            child: _buildToolbarItems(spec),
                          ),
                        SafeArea(
                          top: false,
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 30),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: spec.surface,
                              border:
                                  Border(top: BorderSide(color: spec.border)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: ValueListenableBuilder<_EditorStats>(
                                    valueListenable: _statsNotifier,
                                    builder: (_, stats, __) {
                                      final unsavedTag = !widget.autoSave &&
                                              _dirtyDocIds
                                                  .contains(_activeDocId)
                                          ? ' | Unsaved'
                                          : '';
                                      final statusTag = _statusMessage != null
                                          ? ' | $_statusMessage'
                                          : '';
                                      return Text(
                                        'Ln ${stats.line}, Col ${stats.col} | ${stats.wordCount} w$unsavedTag$statusTag',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                          color: spec.textMuted,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ValueListenableBuilder<UpdateCoordinatorState>(
                                  valueListenable:
                                      widget.updateCoordinator.stateNotifier,
                                  builder: (_, updateState, __) {
                                    if (updateState.isRestartReady) {
                                      return Flexible(
                                        child: UpdateReadyChip(
                                          themeSpec: spec,
                                          state: updateState,
                                          onRestart: () => unawaited(
                                            widget.updateCoordinator
                                                .applyStagedUpdateAndRestart(),
                                          ),
                                        ),
                                      );
                                    }
                                    return Text(
                                      'Crystal Studio Labs',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 11,
                                        color: spec.accent,
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isDesktop && _showOutlineSidebar)
                    _buildOutlineSidebar(spec),
                ],
              ),
              _buildToastOverlay(spec),
            ],
          ),
        ),
      ),
    );
  }
}

class _TextPromptDialog extends StatefulWidget {
  final String title;
  final String initialValue;
  final String confirmLabel;
  final String? suffixText;
  final String? helperText;

  const _TextPromptDialog({
    required this.title,
    required this.initialValue,
    required this.confirmLabel,
    this.suffixText,
    this.helperText,
  });

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initialValue.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          suffixText: widget.suffixText,
          helperText: widget.helperText,
        ),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// Crisp vector Google Drive triangle mark for header status pill.
class _GoogleDriveGlyph extends StatelessWidget {
  final double size;

  const _GoogleDriveGlyph({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _GoogleDrivePainter()),
    );
  }
}

class _GoogleDrivePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final leftGreen = Path()
      ..moveTo(w * 0.34, h * 0.10)
      ..lineTo(w * 0.04, h * 0.66)
      ..lineTo(w * 0.21, h * 0.90)
      ..lineTo(w * 0.50, h * 0.36)
      ..close();
    canvas.drawPath(leftGreen, Paint()..color = const Color(0xFF0F9D58));

    final rightYellow = Path()
      ..moveTo(w * 0.34, h * 0.10)
      ..lineTo(w * 0.66, h * 0.10)
      ..lineTo(w * 0.96, h * 0.66)
      ..lineTo(w * 0.64, h * 0.66)
      ..close();
    canvas.drawPath(rightYellow, Paint()..color = const Color(0xFFF4B400));

    final bottomBlue = Path()
      ..moveTo(w * 0.21, h * 0.90)
      ..lineTo(w * 0.79, h * 0.90)
      ..lineTo(w * 0.96, h * 0.66)
      ..lineTo(w * 0.35, h * 0.66)
      ..close();
    canvas.drawPath(bottomBlue, Paint()..color = const Color(0xFF4285F4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
