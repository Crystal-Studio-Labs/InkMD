import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme.dart';
import '../features/about/about_screen.dart';
import '../features/editor/slash_menu.dart';
import '../features/onboarding/splash_screen.dart';
import '../features/onboarding/welcome_tutorial.dart';
import '../features/preview/markdown_preview.dart';
import '../features/settings/settings_screen.dart';
import '../features/sync/drive_connect_dialog.dart';
import '../features/sync/google_drive_sync.dart';
import '../features/updater/github_updater_service.dart';
import '../features/updater/update_dialog.dart';
import '../features/vault/ink_document.dart';
import '../features/vault/local_vault_service.dart';

enum FlutterViewMode { split, editor, preview }
enum _AppStage { splash, tutorial, workspace }

class InkMdApp extends StatefulWidget {
  final bool skipSplash;
  final String? initialFilePath;
  final LocalVaultService? vaultService;
  final GitHubUpdaterService? updaterService;
  final bool enableUpdateCheck;

  const InkMdApp({
    super.key,
    this.skipSplash = false,
    this.initialFilePath,
    this.vaultService,
    this.updaterService,
    this.enableUpdateCheck = true,
  });

  @override
  State<InkMdApp> createState() => _InkMdAppState();
}

class _InkMdAppState extends State<InkMdApp> {
  static const _themeKey = 'inkmd_color_theme';
  static const _fontSizeKey = 'inkmd_font_size';
  static const _autoSaveKey = 'inkmd_auto_save';
  static const _onboardingKey = 'inkmd_onboarding_done';

  late final LocalVaultService _vaultService;
  late final GitHubUpdaterService _updaterService;

  InkColorTheme _colorTheme = InkMdThemes.defaultTheme;
  double _fontSize = 14.0;
  bool _autoSave = true;
  String? _workspacePath;
  _AppStage _stage = _AppStage.splash;
  bool _onboardingDone = false;

  @override
  void initState() {
    super.initState();
    _vaultService = widget.vaultService ?? const LocalVaultService();
    _updaterService = widget.updaterService ?? GitHubUpdaterService();
    if (widget.skipSplash ||
        (widget.initialFilePath != null && widget.initialFilePath!.trim().isNotEmpty)) {
      _stage = _AppStage.workspace;
    }
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final savedThemeKey = prefs.getString(_themeKey);
    final resolvedTheme = InkMdThemes.fromKey(savedThemeKey);
    if (savedThemeKey != null && savedThemeKey != InkMdThemes.specOf(resolvedTheme).key) {
      await prefs.setString(_themeKey, InkMdThemes.specOf(resolvedTheme).key);
    }
    final savedFontSize = prefs.getDouble(_fontSizeKey);
    final savedAutoSave = prefs.getBool(_autoSaveKey) ?? true;
    final done = prefs.getBool(_onboardingKey) ?? false;
    await _vaultService.ensureDefaultVaultDirectory();
    final path = await _vaultService.getWorkspaceDirectoryPath();
    if (!mounted) return;
    setState(() {
      _colorTheme = resolvedTheme;
      if (savedFontSize != null && savedFontSize >= 12 && savedFontSize <= 20) {
        _fontSize = savedFontSize;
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
    final activeSpec = InkMdThemes.specOf(_colorTheme);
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
        workspacePath: _workspacePath,
        onChangeTheme: _changeColorTheme,
        onChooseStorageFolder: _chooseStorageFolder,
        onFinish: _finishTutorial,
      );
    } else {
      home = EditorScreen(
        activeTheme: _colorTheme,
        fontSize: _fontSize,
        autoSave: _autoSave,
        workspacePath: _workspacePath,
        initialFilePath: widget.initialFilePath,
        vaultService: _vaultService,
        updaterService: _updaterService,
        enableUpdateCheck: widget.enableUpdateCheck,
        onChangeTheme: _changeColorTheme,
        onCycleTheme: _cycleColorTheme,
        onChangeFontSize: _changeFontSize,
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
  final double fontSize;
  final bool autoSave;
  final String? workspacePath;
  final String? initialFilePath;
  final LocalVaultService vaultService;
  final GitHubUpdaterService updaterService;
  final bool enableUpdateCheck;
  final ValueChanged<InkColorTheme> onChangeTheme;
  final VoidCallback onCycleTheme;
  final ValueChanged<double> onChangeFontSize;
  final ValueChanged<bool> onToggleAutoSave;
  final Future<String?> Function() onChooseStorageFolder;
  final VoidCallback onReplayTutorial;

  const EditorScreen({
    super.key,
    required this.activeTheme,
    required this.fontSize,
    this.autoSave = true,
    required this.workspacePath,
    this.initialFilePath,
    required this.vaultService,
    required this.updaterService,
    this.enableUpdateCheck = true,
    required this.onChangeTheme,
    required this.onCycleTheme,
    required this.onChangeFontSize,
    required this.onToggleAutoSave,
    required this.onChooseStorageFolder,
    required this.onReplayTutorial,
  });

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  static const _vaultPrefsKey = 'inkmd_flutter_vault_v1';

  final TextEditingController _controller = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final UndoHistoryController _undoController = UndoHistoryController();
  final GoogleDriveSyncService _driveService = GoogleDriveSyncService();

  List<InkDocument> _documents = [];
  List<String> _openTabIds = [];
  String _activeDocId = '';
  String _debouncedPreview = '';
  final Set<String> _dirtyDocIds = <String>{};
  double _splitRatio = 0.5;
  FlutterViewMode _viewMode = FlutterViewMode.split;
  bool _syncing = false;
  String? _statusMessage;
  int _cursorLine = 1;
  int _cursorCol = 1;
  int _wordCount = 0;
  Timer? _debounceTimer;
  Timer? _updateTimer;
  UpdateCheckResult? _latestUpdateResult;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onCursorOrSelectionChanged);
    _loadVault();
    if (widget.enableUpdateCheck && !kIsWeb) {
      _updateTimer = Timer(const Duration(seconds: 2), _runSilentUpdateCheck);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _updateTimer?.cancel();
    _controller.removeListener(_onCursorOrSelectionChanged);
    _controller.dispose();
    _titleController.dispose();
    _undoController.dispose();
    super.dispose();
  }

  Future<void> _runSilentUpdateCheck() async {
    final result = await widget.updaterService.checkForUpdates(force: false);
    if (!mounted) return;
    if (result.outcome == UpdateCheckOutcome.updateAvailable ||
        result.outcome == UpdateCheckOutcome.upToDate) {
      setState(() => _latestUpdateResult = result);
    }
    if (result.hasUpdate && result.release != null) {
      await _openUpdateDialog(result);
    }
  }

  Future<UpdateCheckResult> _manualCheckUpdates() async {
    final result = await widget.updaterService.checkForUpdates(force: true);
    if (mounted) {
      setState(() => _latestUpdateResult = result);
    }
    return result;
  }

  Future<void> _openUpdateDialog(UpdateCheckResult result) async {
    final release = result.release;
    if (release == null || !mounted) return;
    await showGitHubUpdateDialog(
      context: context,
      themeSpec: InkMdThemes.specOf(widget.activeTheme),
      updaterService: widget.updaterService,
      release: release,
      matchedAsset: result.matchedAsset,
    );
  }

  void _onCursorOrSelectionChanged() {
    final text = _controller.text;
    final offset = _controller.selection.baseOffset;
    int nextLine = 1;
    int nextCol = 1;
    if (offset >= 0 && offset <= text.length) {
      final before = text.substring(0, offset);
      final parts = before.split('\n');
      nextLine = parts.length;
      nextCol = parts.last.length + 1;
    } else {
      nextLine = text.isEmpty ? 1 : text.split('\n').length;
    }
    final nextWords = text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;
    if (nextLine != _cursorLine || nextCol != _cursorCol || nextWords != _wordCount) {
      setState(() {
        _cursorLine = nextLine;
        _cursorCol = nextCol;
        _wordCount = nextWords;
      });
    }
  }

  static const int _maxExternalFileBytes = 5 * 1024 * 1024;
  static const Set<String> _allowedExternalExtensions = {
    '.md',
    '.markdown',
    '.mkd',
    '.mdx',
    '.txt',
  };

  Future<InkDocument?> _readSafeExternalDocument(String rawPath) async {
    if (kIsWeb) return null;
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) return null;

    final lower = trimmed.toLowerCase();
    final hasAllowedExt = _allowedExternalExtensions.any(lower.endsWith);
    if (!hasAllowedExt) return null;

    try {
      final file = File(trimmed).absolute;
      final stat = file.statSync();
      if (stat.type != FileSystemEntityType.file || stat.size > _maxExternalFileBytes) {
        return null;
      }

      final bytes = file.readAsBytesSync();
      if (bytes.length > _maxExternalFileBytes) return null;

      final content = utf8.decode(bytes);
      if (content.contains('\x00')) return null;

      final baseName = file.uri.pathSegments.isNotEmpty
          ? file.uri.pathSegments.last
          : file.path.split(RegExp(r'[\\/]')).last;
      final cleanTitle = baseName
          .replaceFirst(RegExp(r'\.(markdown|md|mkd|mdx|txt)$', caseSensitive: false), '')
          .trim();
      final now = DateTime.now().toUtc();

      return InkDocument(
        id: 'ext-${InkDocument.computeContentHash(file.path)}',
        title: cleanTitle.isEmpty ? 'untitled' : cleanTitle,
        content: content,
        createdAt: now,
        updatedAt: now,
        externalPath: file.path,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadVault() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_vaultPrefsKey);
    List<InkDocument> docs = [];
    if (raw != null) {
      final decoded = (jsonDecode(raw) as List<dynamic>)
          .map((e) => InkDocument.fromJson(e as Map<String, dynamic>))
          .toList();
      if (decoded.isNotEmpty) {
        docs = decoded;
      }
    }

    InkDocument? externalDoc;
    final externalPath = widget.initialFilePath;
    if (externalPath != null && externalPath.trim().isNotEmpty) {
      externalDoc = await _readSafeExternalDocument(externalPath);
      if (externalDoc != null) {
        docs = [
          externalDoc,
          ...docs.where((d) => d.id != externalDoc!.id),
        ];
      }
    }

    if (docs.isEmpty) {
      final starter = InkDocument(
        id: 'doc-initial',
        title: 'untitled',
        content:
            '# InkMD Editor\n\nModern Markdown editor developed by **Crystal Studio Labs**.\n\n'
            '## Features\n- **Multi-Tab** offline vault\n- **KaTeX Math**: \$E = mc^2\$\n'
            '- **Google Drive** two-way sync\n\n```dart\nvoid main() => print("InkMD");\n```\n',
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );
      docs = [starter];
    }

    if (!mounted) return;
    final activeDoc = externalDoc ?? docs.first;
    _setDocuments(docs, activeDoc.id);
    await _persistVault(activeDoc: activeDoc);
  }

  void _setDocuments(List<InkDocument> docs, String activeId) {
    final active = docs.firstWhere((d) => d.id == activeId, orElse: () => docs.first);
    setState(() {
      _documents = docs;
      _activeDocId = active.id;
      if (!_openTabIds.contains(active.id)) {
        _openTabIds = [..._openTabIds, active.id];
      }
      _controller.text = active.content;
      _debouncedPreview = active.content;
      _titleController.text = active.title;
      _wordCount = active.content.trim().isEmpty
          ? 0
          : active.content.trim().split(RegExp(r'\s+')).length;
      _cursorLine = 1;
      _cursorCol = 1;
    });
  }

  Future<void> _persistVault({InkDocument? activeDoc}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _vaultPrefsKey,
      jsonEncode(_documents.map((d) => d.toJson()).toList()),
    );
    if (activeDoc != null) {
      await widget.vaultService.saveDocumentFile(activeDoc);
    }
  }

  Future<void> _saveActiveDocument() async {
    _debounceTimer?.cancel();
    if (_documents.isEmpty) return;
    final activeDoc = _documents.firstWhere(
      (d) => d.id == _activeDocId,
      orElse: () => _documents.first,
    );
    final hasExt = activeDoc.externalPath != null && activeDoc.externalPath!.isNotEmpty;
    setState(() {
      _debouncedPreview = activeDoc.content;
      _dirtyDocIds.remove(activeDoc.id);
      _statusMessage = hasExt
          ? 'Saved ${activeDoc.title}.md to disk'
          : 'Saved ${activeDoc.title}.md';
    });
    await _persistVault(activeDoc: activeDoc);
  }

  void _updateActiveContent(String content) {
    InkDocument? updatedDoc;
    setState(() {
      _documents = _documents.map((d) {
        if (d.id != _activeDocId) return d;
        updatedDoc = d.copyWith(content: content, updatedAt: DateTime.now().toUtc());
        return updatedDoc!;
      }).toList();
      _dirtyDocIds.add(_activeDocId);
    });
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 140), () {
      if (!mounted) return;
      setState(() => _debouncedPreview = content);
      if (widget.autoSave && updatedDoc != null) {
        setState(() => _dirtyDocIds.remove(updatedDoc!.id));
        _persistVault(activeDoc: updatedDoc);
      }
    });
  }

  void _updateActiveTitle(String title) {
    InkDocument? updatedDoc;
    setState(() {
      _documents = _documents.map((d) {
        if (d.id != _activeDocId) return d;
        updatedDoc = d.copyWith(title: title, updatedAt: DateTime.now().toUtc());
        return updatedDoc!;
      }).toList();
      _dirtyDocIds.add(_activeDocId);
    });
    if (widget.autoSave && updatedDoc != null) {
      _dirtyDocIds.remove(updatedDoc!.id);
      _persistVault(activeDoc: updatedDoc);
    }
  }

  void _insertSyntax(String prefix, [String suffix = '', String placeholder = 'text']) {
    final selection = _controller.selection;
    final text = _controller.text;
    final start = selection.start >= 0 ? selection.start : text.length;
    final end = selection.end >= 0 ? selection.end : text.length;
    final selected = text.substring(start, end);
    final insertBody = selected.isNotEmpty ? selected : placeholder;
    final newText = text.replaceRange(start, end, '$prefix$insertBody$suffix');

    _controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection(
        baseOffset: start + prefix.length,
        extentOffset: start + prefix.length + insertBody.length,
      ),
    );
    _updateActiveContent(newText);
  }

  void _createNewDoc() {
    final doc = InkDocument(
      id: 'doc-${DateTime.now().microsecondsSinceEpoch}',
      title: 'note-${_documents.length + 1}',
      content: '# New Note\n\n',
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
    );
    _setDocuments([doc, ..._documents], doc.id);
    _persistVault(activeDoc: doc);
  }

  Future<void> _confirmAndDeleteDoc(InkDocument doc) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Note'),
        content: Text('Delete "${doc.title.isEmpty ? 'untitled' : doc.title}.md" permanently?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final remaining = _documents.where((d) => d.id != doc.id).toList();
    if (remaining.isEmpty) {
      final fallback = InkDocument(
        id: 'doc-${DateTime.now().microsecondsSinceEpoch}',
        title: 'untitled',
        content: '# Untitled\n\n',
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );
      _openTabIds = [fallback.id];
      _setDocuments([fallback], fallback.id);
      await widget.vaultService.deleteDocumentFile(doc);
      await _persistVault(activeDoc: fallback);
      if (mounted) {
        setState(() => _statusMessage = 'Deleted ${doc.title}.md');
      }
      return;
    }

    _openTabIds.remove(doc.id);
    final nextActiveId = doc.id == _activeDocId
        ? (_openTabIds.isNotEmpty ? _openTabIds.last : remaining.first.id)
        : _activeDocId;
    _setDocuments(remaining, nextActiveId);
    await widget.vaultService.deleteDocumentFile(doc);
    await _persistVault();
    if (mounted) {
      setState(() => _statusMessage = 'Deleted ${doc.title}.md');
    }
  }

  Future<void> _renameSpecificDoc(InkDocument doc) async {
    final renameCtrl = TextEditingController(text: doc.title);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Note'),
        content: TextField(
          controller: renameCtrl,
          autofocus: true,
          decoration: const InputDecoration(suffixText: '.md'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, renameCtrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    renameCtrl.dispose();
    if (updated != null && updated.trim().isNotEmpty) {
      final clean = sanitizeDriveFilename(updated.trim());
      await widget.vaultService.deleteDocumentFile(doc);
      final renamed = doc.copyWith(title: clean, updatedAt: DateTime.now().toUtc());
      setState(() {
        _documents = _documents.map((d) => d.id == doc.id ? renamed : d).toList();
        if (doc.id == _activeDocId) {
          _titleController.text = clean;
        }
      });
      await _persistVault(activeDoc: renamed);
    }
  }

  Future<void> _openLocalFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['md', 'markdown', 'txt'],
    );
    final path = result?.files.single.path;
    if (path == null) return;
    final content = await File(path).readAsString();
    final title = sanitizeDriveFilename(result!.files.single.name);
    final newDoc = InkDocument(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      content: content,
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
      externalPath: path,
    );
    _setDocuments([newDoc, ..._documents], newDoc.id);
    await _persistVault(activeDoc: newDoc);
  }

  Future<void> _saveLocalFile() async {
    final fileName = sanitizeDriveFilename(_titleController.text);
    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Markdown',
      fileName: '$fileName.md',
    );
    if (outputPath != null) {
      await File(outputPath).writeAsString(_controller.text);
      if (mounted) {
        setState(() => _statusMessage = 'Exported $fileName.md');
      }
    }
  }

  Future<void> _openDriveModal() {
    return showDriveConnectDialog(
      context: context,
      driveService: _driveService,
      lastStatusMessage: _statusMessage,
      onSyncPressed: _syncDrive,
      onDisconnectPressed: () async {
        await _driveService.signOut();
        if (mounted) {
          setState(() => _statusMessage = 'Disconnected Google Drive');
        }
      },
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          activeTheme: widget.activeTheme,
          fontSize: widget.fontSize,
          autoSave: widget.autoSave,
          workspacePath: widget.workspacePath,
          docCount: _documents.length,
          driveConnected: _driveService.isConnected,
          driveEmail: _driveService.connectedEmail,
          onChangeTheme: widget.onChangeTheme,
          onChangeFontSize: widget.onChangeFontSize,
          onToggleAutoSave: (next) {
            widget.onToggleAutoSave(next);
            if (next) {
              _saveActiveDocument();
            }
          },
          onChooseStorageFolder: () async {
            final chosen = await widget.onChooseStorageFolder();
            if (chosen != null) {
              await widget.vaultService.syncDocumentsToDisk(_documents);
              if (mounted) {
                setState(() => _statusMessage = 'Offline vault set to $chosen');
              }
            }
          },
          onOpenDriveSync: _openDriveModal,
          onReplayTutorial: widget.onReplayTutorial,
          initialUpdateResult: _latestUpdateResult,
          onCheckUpdates: _manualCheckUpdates,
          onOpenUpdateDialog: _openUpdateDialog,
        ),
      ),
    );
  }

  void _openAbout() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AboutScreen(
          themeSpec: InkMdThemes.specOf(widget.activeTheme),
          docCount: _documents.length,
          workspacePath: widget.workspacePath,
          driveConnected: _driveService.isConnected,
          driveEmail: _driveService.connectedEmail,
          onReplayTutorial: widget.onReplayTutorial,
          initialUpdateResult: _latestUpdateResult,
          onCheckUpdates: _manualCheckUpdates,
          onOpenUpdateDialog: _openUpdateDialog,
          onOpenSettings: _openSettings,
        ),
      ),
    );
  }

  Future<void> _syncDrive() async {
    try {
      setState(() {
        _syncing = true;
        _statusMessage = 'Connecting to Google Drive...';
      });
      final api = await _driveService.authenticate();
      if (api == null) {
        setState(() {
          _syncing = false;
          _statusMessage = 'Sign-in cancelled';
        });
        return;
      }
      final result = await _driveService.runTwoWaySync(api, _documents);
      _setDocuments(result.documents, _activeDocId);
      await _persistVault();
      await widget.vaultService.syncDocumentsToDisk(result.documents);
      if (!mounted) return;
      setState(() {
        _syncing = false;
        _statusMessage = result.summary;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _syncing = false;
        _statusMessage = 'Sync error: $e';
      });
    }
  }

  Future<void> _showMobileRenameDialog() async {
    final activeDoc = _documents.firstWhere((d) => d.id == _activeDocId, orElse: () => _documents.first);
    await _renameSpecificDoc(activeDoc);
  }

  Widget _buildToolbarItems(InkThemeSpec spec) {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: [
        ValueListenableBuilder<UndoHistoryValue>(
          valueListenable: _undoController,
          builder: (_, value, __) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.undo, size: 18),
                tooltip: 'Undo',
                onPressed: value.canUndo ? _undoController.undo : null,
              ),
              IconButton(
                icon: const Icon(Icons.redo, size: 18),
                tooltip: 'Redo',
                onPressed: value.canRedo ? _undoController.redo : null,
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
        IconButton(icon: const Icon(Icons.title, size: 18), tooltip: 'H1', onPressed: () => _insertSyntax('# ', '', 'Heading')),
        IconButton(icon: const Icon(Icons.format_bold, size: 18), tooltip: 'Bold', onPressed: () => _insertSyntax('**', '**', 'bold')),
        IconButton(icon: const Icon(Icons.format_italic, size: 18), tooltip: 'Italic', onPressed: () => _insertSyntax('*', '*', 'italic')),
        IconButton(icon: const Icon(Icons.code, size: 18), tooltip: 'Code', onPressed: () => _insertSyntax('`', '`', 'code')),
        IconButton(icon: const Icon(Icons.format_list_bulleted, size: 18), tooltip: 'List', onPressed: () => _insertSyntax('- ', '', 'item')),
        IconButton(icon: const Icon(Icons.check_box_outlined, size: 18), tooltip: 'Task', onPressed: () => _insertSyntax('- [ ] ', '', 'task')),
        IconButton(icon: const Icon(Icons.format_quote, size: 18), tooltip: 'Quote', onPressed: () => _insertSyntax('> ', '', 'quote')),
        IconButton(icon: const Icon(Icons.link, size: 18), tooltip: 'Link', onPressed: () => _insertSyntax('[', '](https://)', 'link')),
        IconButton(icon: const Icon(Icons.functions, size: 18), tooltip: 'Math', onPressed: () => _insertSyntax('\n\$\$\n', '\n\$\$\n', 'E = mc^2')),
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
                _saveActiveDocument();
              }
            },
            visualDensity: VisualDensity.compact,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final spec = InkMdThemes.specOf(widget.activeTheme);
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 768;
    final isCompactMobile = screenWidth < 600;

    final effectiveMode = !isWide && _viewMode == FlutterViewMode.split
        ? FlutterViewMode.editor
        : _viewMode;
    final activeDoc = _documents.isNotEmpty
        ? _documents.firstWhere((d) => d.id == _activeDocId, orElse: () => _documents.first)
        : null;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _saveActiveDocument,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _saveActiveDocument,
      },
      child: Scaffold(
      drawer: Drawer(
        backgroundColor: spec.surface,
        child: SafeArea(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: spec.background,
                  border: Border(bottom: BorderSide(color: spec.border)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.asset('assets/images/inkmd_logo.png', width: 26, height: 26),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'VAULT (${_documents.length})',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: spec.heading),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(Icons.add, color: spec.accent),
                      tooltip: 'New Note',
                      onPressed: () {
                        _createNewDoc();
                        Navigator.pop(context);
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: _documents.length,
                  itemBuilder: (_, idx) {
                    final doc = _documents[idx];
                    final active = doc.id == _activeDocId;
                    return ListTile(
                      selected: active,
                      selectedTileColor: spec.hover,
                      leading: Icon(
                        Icons.description_outlined,
                        size: 18,
                        color: active ? spec.accent : spec.textMuted,
                      ),
                      title: Text(
                        '${doc.title.isEmpty ? 'untitled' : doc.title}.md',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                          color: active ? spec.heading : spec.textPrimary,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(Icons.edit_outlined, size: 16, color: spec.textMuted),
                            tooltip: 'Rename',
                            onPressed: () => _renameSpecificDoc(doc),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 17, color: Color(0xFFDC2626)),
                            tooltip: 'Delete Note',
                            onPressed: () => _confirmAndDeleteDoc(doc),
                          ),
                        ],
                      ),
                      onTap: () {
                        _setDocuments(_documents, doc.id);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
              Divider(height: 1, color: spec.border),
              ListTile(
                leading: Icon(Icons.settings_outlined, size: 18, color: spec.textSecondary),
                title: Text('Settings', style: TextStyle(fontSize: 13, color: spec.textPrimary)),
                trailing: _latestUpdateResult?.hasUpdate == true
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: spec.accent.withAlpha(28),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'v${_latestUpdateResult!.release!.normalizedVersion}',
                          style: TextStyle(color: spec.accent, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      )
                    : null,
                onTap: () {
                  Navigator.pop(context);
                  _openSettings();
                },
              ),
              ListTile(
                leading: Icon(Icons.info_outline, size: 18, color: spec.textSecondary),
                title: Text('About InkMD', style: TextStyle(fontSize: 13, color: spec.textPrimary)),
                onTap: () {
                  Navigator.pop(context);
                  _openAbout();
                },
              ),
              ListTile(
                leading: Icon(Icons.school_outlined, size: 18, color: spec.textSecondary),
                title: Text('Welcome Intro', style: TextStyle(fontSize: 13, color: spec.textPrimary)),
                onTap: () {
                  Navigator.pop(context);
                  widget.onReplayTutorial();
                },
              ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        backgroundColor: spec.surface,
        surfaceTintColor: Colors.transparent,
        bottom: isCompactMobile
            ? null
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
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset('assets/images/inkmd_logo.png', width: 24, height: 24),
            ),
            const SizedBox(width: 8),
            Text('INK', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: spec.heading)),
            Text('MD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: spec.accent)),
            const SizedBox(width: 10),
            if (isCompactMobile)
              Flexible(
                child: InkWell(
                  onTap: _showMobileRenameDialog,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: spec.background,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: spec.border),
                    ),
                    child: Text(
                      '${_titleController.text}.md',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: spec.textPrimary),
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: TextField(
                  controller: _titleController,
                  onChanged: _updateActiveTitle,
                  style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: spec.textPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    filled: true,
                    fillColor: spec.background,
                    border: OutlineInputBorder(borderSide: BorderSide(color: spec.border)),
                    suffixText: '.md',
                  ),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  Icons.save_outlined,
                  size: 19,
                  color: _dirtyDocIds.contains(_activeDocId) ? spec.accent : null,
                ),
                if (_dirtyDocIds.contains(_activeDocId))
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: spec.accent, shape: BoxShape.circle),
                    ),
                  ),
              ],
            ),
            onPressed: _saveActiveDocument,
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
                  _viewMode = FlutterViewMode.values[(_viewMode.index + 1) % FlutterViewMode.values.length];
                } else {
                  _viewMode = effectiveMode == FlutterViewMode.editor
                      ? FlutterViewMode.preview
                      : FlutterViewMode.editor;
                }
              });
            },
            tooltip: 'Switch View Mode',
          ),
          IconButton(
            icon: _syncing
                ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: spec.accent))
                : Icon(
                    _driveService.isConnected ? Icons.cloud_done_outlined : Icons.cloud_sync_outlined,
                    size: 20,
                    color: _driveService.isConnected ? spec.accent : null,
                  ),
            onPressed: _syncing ? null : _openDriveModal,
            tooltip: 'Google Drive Sync',
          ),
          if (!isCompactMobile) ...[
            IconButton(
              icon: const Icon(Icons.palette_outlined, size: 19),
              onPressed: widget.onCycleTheme,
              tooltip: 'Theme: ${spec.label}',
            ),
            IconButton(
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.settings_outlined, size: 19),
                  if (_latestUpdateResult?.hasUpdate == true)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: spec.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              onPressed: _openSettings,
              tooltip: _latestUpdateResult?.hasUpdate == true
                  ? 'Settings (Update available!)'
                  : 'Settings',
            ),
            IconButton(
              icon: const Icon(Icons.info_outline, size: 19),
              onPressed: _openAbout,
              tooltip: 'About InkMD',
            ),
            IconButton(icon: const Icon(Icons.folder_open, size: 20), onPressed: _openLocalFile, tooltip: 'Open .md'),
            IconButton(
              icon: const Icon(Icons.copy, size: 18),
              onPressed: () => Clipboard.setData(ClipboardData(text: _controller.text)),
              tooltip: 'Copy Markdown',
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: spec.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: _saveLocalFile,
                icon: const Icon(Icons.download, size: 16),
                label: isWide ? const Text('EXPORT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)) : const SizedBox.shrink(),
              ),
            ),
          ] else
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'new') _createNewDoc();
                if (value == 'delete' && activeDoc != null) _confirmAndDeleteDoc(activeDoc);
                if (value == 'open') _openLocalFile();
                if (value == 'export') _saveLocalFile();
                if (value == 'copy') Clipboard.setData(ClipboardData(text: _controller.text));
                if (value == 'theme') widget.onCycleTheme();
                if (value == 'settings') _openSettings();
                if (value == 'about') _openAbout();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'new', child: Text('New Note')),
                const PopupMenuItem(value: 'delete', child: Text('Delete Current Note')),
                const PopupMenuItem(value: 'open', child: Text('Open .md File')),
                const PopupMenuItem(value: 'export', child: Text('Export .md')),
                const PopupMenuItem(value: 'copy', child: Text('Copy Markdown')),
                PopupMenuItem(value: 'theme', child: Text('Cycle Theme (${spec.label})')),
                const PopupMenuItem(value: 'settings', child: Text('Settings')),
                const PopupMenuItem(value: 'about', child: Text('About InkMD')),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          if (_openTabIds.isNotEmpty)
            Container(
              height: 36,
              decoration: BoxDecoration(
                color: spec.background,
                border: Border(bottom: BorderSide(color: spec.border)),
              ),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final doc in _documents.where((d) => _openTabIds.contains(d.id)))
                    Padding(
                      padding: const EdgeInsets.only(right: 4, top: 4),
                      child: InkWell(
                        onTap: () => _setDocuments(_documents, doc.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: doc.id == _activeDocId ? spec.surface : Colors.transparent,
                            border: Border(
                              bottom: BorderSide(
                                color: doc.id == _activeDocId ? spec.accent : Colors.transparent,
                                width: 2,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                '${doc.title.isEmpty ? 'untitled' : doc.title}.md',
                                style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: spec.textPrimary),
                              ),
                              if (_openTabIds.length > 1) ...[
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _openTabIds.remove(doc.id);
                                      if (doc.id == _activeDocId && _openTabIds.isNotEmpty) {
                                        _setDocuments(_documents, _openTabIds.last);
                                      }
                                    });
                                  },
                                  child: Icon(Icons.close, size: 13, color: spec.textMuted),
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
                      final totalW = constraints.maxWidth - 6;
                      final leftW = (totalW * _splitRatio).clamp(240.0, totalW - 240.0);
                      return Row(
                        children: [
                          SizedBox(width: leftW, child: _buildEditor(spec)),
                          MouseRegion(
                            cursor: SystemMouseCursors.resizeColumn,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragUpdate: (details) {
                                setState(() {
                                  _splitRatio = ((leftW + details.delta.dx) / totalW).clamp(0.25, 0.75);
                                });
                              },
                              child: Container(width: 6, color: spec.border),
                            ),
                          ),
                          Expanded(
                            child: RepaintBoundary(
                              child: InkMarkdownPreview(
                                data: _debouncedPreview,
                                baseFontSize: widget.fontSize + 1,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  )
                : (effectiveMode == FlutterViewMode.preview
                    ? RepaintBoundary(
                        child: InkMarkdownPreview(
                          data: _debouncedPreview,
                          baseFontSize: widget.fontSize + 1,
                        ),
                      )
                    : _buildEditor(spec)),
          ),
          if (isCompactMobile && effectiveMode == FlutterViewMode.editor)
            Container(
              height: 44,
              decoration: BoxDecoration(
                color: spec.surface,
                border: Border(top: BorderSide(color: spec.border)),
              ),
              child: _buildToolbarItems(spec),
            ),
          SafeArea(
            top: false,
            child: Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: spec.surface,
                border: Border(top: BorderSide(color: spec.border)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Ln $_cursorLine, Col $_cursorCol | $_wordCount w${!widget.autoSave && _dirtyDocIds.contains(_activeDocId) ? ' | Unsaved' : ''}${_statusMessage != null ? ' | $_statusMessage' : ''}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: spec.textMuted),
                    ),
                  ),
                  Text(
                    'Crystal Studio Labs',
                    style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: spec.accent),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildEditor(InkThemeSpec spec) {
    return Container(
      color: spec.background,
      padding: const EdgeInsets.all(18),
      child: TextField(
        controller: _controller,
        undoController: _undoController,
        maxLines: null,
        expands: true,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: widget.fontSize,
          height: 1.7,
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
    );
  }
}
