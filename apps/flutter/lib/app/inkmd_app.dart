import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme.dart';
import '../features/editor/slash_menu.dart';
import '../features/onboarding/splash_screen.dart';
import '../features/onboarding/welcome_tutorial.dart';
import '../features/preview/markdown_preview.dart';
import '../features/sync/drive_connect_dialog.dart';
import '../features/sync/google_drive_sync.dart';
import '../features/vault/ink_document.dart';

enum FlutterViewMode { split, editor, preview }
enum _AppStage { splash, tutorial, workspace }

class InkMdApp extends StatefulWidget {
  final bool skipSplash;

  const InkMdApp({super.key, this.skipSplash = false});

  @override
  State<InkMdApp> createState() => _InkMdAppState();
}

class _InkMdAppState extends State<InkMdApp> {
  static const _themeKey = 'inkmd_theme_mode';
  static const _onboardingKey = 'inkmd_onboarding_done';

  ThemeMode _themeMode = ThemeMode.dark;
  _AppStage _stage = _AppStage.splash;
  bool _onboardingDone = false;

  @override
  void initState() {
    super.initState();
    if (widget.skipSplash) {
      _stage = _AppStage.workspace;
    }
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString(_themeKey);
    final done = prefs.getBool(_onboardingKey) ?? false;
    if (!mounted) return;
    setState(() {
      if (savedTheme == 'light') _themeMode = ThemeMode.light;
      _onboardingDone = done;
    });
  }

  Future<void> _toggleTheme() async {
    final next = _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    setState(() => _themeMode = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, next == ThemeMode.light ? 'light' : 'dark');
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
    Widget home;
    if (_stage == _AppStage.splash) {
      home = SplashScreen(
        onComplete: () {
          if (!mounted) return;
          setState(() {
            _stage = _onboardingDone ? _AppStage.workspace : _AppStage.tutorial;
          });
        },
      );
    } else if (_stage == _AppStage.tutorial) {
      home = WelcomeTutorialScreen(onFinish: _finishTutorial);
    } else {
      home = EditorScreen(
        isDark: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
        onReplayTutorial: () => setState(() => _stage = _AppStage.tutorial),
      );
    }

    return MaterialApp(
      title: 'InkMD — Crystal Studio Labs',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: InkMdThemes.cleanLight,
      darkTheme: InkMdThemes.retroDark,
      home: home,
    );
  }
}

class EditorScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  final VoidCallback onReplayTutorial;

  const EditorScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
    required this.onReplayTutorial,
  });

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  static const _vaultPrefsKey = 'inkmd_flutter_vault_v1';

  final TextEditingController _controller = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final GoogleDriveSyncService _driveService = GoogleDriveSyncService();

  List<InkDocument> _documents = [];
  List<String> _openTabIds = [];
  String _activeDocId = '';
  String _debouncedPreview = '';
  double _splitRatio = 0.5;
  FlutterViewMode _viewMode = FlutterViewMode.split;
  bool _syncing = false;
  String? _statusMessage;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _loadVault();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _controller.dispose();
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _loadVault() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_vaultPrefsKey);
    if (raw != null) {
      final decoded = (jsonDecode(raw) as List<dynamic>)
          .map((e) => InkDocument.fromJson(e as Map<String, dynamic>))
          .toList();
      if (decoded.isNotEmpty) {
        _setDocuments(decoded, decoded.first.id);
        return;
      }
    }

    final starter = InkDocument(
      id: 'doc-initial',
      title: 'untitled',
      content:
          '# InkMD Editor\n\nModern Retro Markdown editor by **Crystal Studio Labs**.\n\n'
          '## Features\n- **Multi-Tab** local vault\n- **KaTeX Math**: \$E = mc^2\$\n'
          '- **Google Drive** two-way sync\n\n```dart\nvoid main() => print("InkMD");\n```\n',
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
    );
    _setDocuments([starter], starter.id);
    await _persistVault();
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
    });
  }

  Future<void> _persistVault() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _vaultPrefsKey,
      jsonEncode(_documents.map((d) => d.toJson()).toList()),
    );
  }

  void _updateActiveContent(String content) {
    _documents = _documents
        .map((d) => d.id == _activeDocId
            ? d.copyWith(content: content, updatedAt: DateTime.now().toUtc())
            : d)
        .toList();
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      setState(() => _debouncedPreview = content);
      _persistVault();
    });
  }

  void _updateActiveTitle(String title) {
    setState(() {
      _documents = _documents
          .map((d) => d.id == _activeDocId
              ? d.copyWith(title: title, updatedAt: DateTime.now().toUtc())
              : d)
          .toList();
    });
    _persistVault();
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
    _persistVault();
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
    );
    _setDocuments([newDoc, ..._documents], newDoc.id);
    await _persistVault();
  }

  Future<void> _saveLocalFile() async {
    final fileName = sanitizeDriveFilename(_titleController.text);
    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Markdown',
      fileName: '$fileName.md',
    );
    if (outputPath != null) {
      await File(outputPath).writeAsString(_controller.text);
      setState(() => _statusMessage = 'Exported $fileName.md');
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
      setState(() {
        _syncing = false;
        _statusMessage = result.summary;
      });
    } catch (e) {
      setState(() {
        _syncing = false;
        _statusMessage = 'Sync error: $e';
      });
    }
  }

  Future<void> _showMobileRenameDialog() async {
    final renameCtrl = TextEditingController(text: _titleController.text);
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
      _titleController.text = updated.trim();
      _updateActiveTitle(updated.trim());
    }
  }

  Widget _buildToolbarItems(Color primary) {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: [
        IconButton(
          icon: Icon(Icons.bolt, size: 19, color: primary),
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
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 768;
    final isCompactMobile = screenWidth < 600;
    final primary = Theme.of(context).colorScheme.primary;
    final surface = Theme.of(context).colorScheme.surface;
    final text = _controller.text;
    final words = text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;
    final lines = text.split('\n').length;

    final effectiveMode = !isWide && _viewMode == FlutterViewMode.split
        ? FlutterViewMode.editor
        : _viewMode;

    return Scaffold(
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: surface,
                  border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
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
                        Text('INKMD VAULT', style: TextStyle(fontWeight: FontWeight.bold, color: primary)),
                      ],
                    ),
                    IconButton(
                      icon: Icon(Icons.add, color: primary),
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
                      leading: Icon(Icons.description_outlined, size: 18, color: active ? primary : Colors.grey),
                      title: Text('${doc.title}.md', style: const TextStyle(fontSize: 13)),
                      onTap: () {
                        _setDocuments(_documents, doc.id);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
              Divider(height: 1, color: Theme.of(context).dividerColor),
              ListTile(
                leading: const Icon(Icons.help_outline, size: 18),
                title: const Text('Welcome Tutorial', style: TextStyle(fontSize: 13)),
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
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        bottom: isCompactMobile
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(44),
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: surface,
                    border: Border(
                      top: BorderSide(color: Theme.of(context).dividerColor),
                      bottom: BorderSide(color: Theme.of(context).dividerColor),
                    ),
                  ),
                  child: _buildToolbarItems(primary),
                ),
              ),
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset('assets/images/inkmd_logo.png', width: 24, height: 24),
            ),
            const SizedBox(width: 8),
            const Text('INK', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            Text('MD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: primary)),
            const SizedBox(width: 10),
            if (isCompactMobile)
              Flexible(
                child: InkWell(
                  onTap: _showMobileRenameDialog,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Text(
                      '${_titleController.text}.md',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: TextField(
                  controller: _titleController,
                  onChanged: _updateActiveTitle,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    filled: true,
                    fillColor: Theme.of(context).scaffoldBackgroundColor,
                    border: OutlineInputBorder(borderSide: BorderSide(color: Theme.of(context).dividerColor)),
                    suffixText: '.md',
                  ),
                ),
              ),
          ],
        ),
        actions: [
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
                ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: primary))
                : Icon(
                    _driveService.isConnected ? Icons.cloud_done_outlined : Icons.cloud_sync_outlined,
                    size: 20,
                    color: _driveService.isConnected ? primary : null,
                  ),
            onPressed: _syncing ? null : _openDriveModal,
            tooltip: 'Google Drive Sync',
          ),
          if (!isCompactMobile) ...[
            IconButton(
              icon: Icon(widget.isDark ? Icons.light_mode : Icons.dark_mode, size: 19),
              onPressed: widget.onToggleTheme,
              tooltip: 'Toggle Theme',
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
                  backgroundColor: primary,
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
                if (value == 'open') _openLocalFile();
                if (value == 'export') _saveLocalFile();
                if (value == 'copy') Clipboard.setData(ClipboardData(text: _controller.text));
                if (value == 'theme') widget.onToggleTheme();
                if (value == 'tutorial') widget.onReplayTutorial();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'new', child: Text('New Note')),
                const PopupMenuItem(value: 'open', child: Text('Open .md File')),
                const PopupMenuItem(value: 'export', child: Text('Export .md')),
                const PopupMenuItem(value: 'copy', child: Text('Copy Markdown')),
                PopupMenuItem(value: 'theme', child: Text(widget.isDark ? 'Clean Light Theme' : 'Retro Dark Theme')),
                const PopupMenuItem(value: 'tutorial', child: Text('Replay Tutorial')),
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
                color: Theme.of(context).scaffoldBackgroundColor,
                border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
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
                            color: doc.id == _activeDocId ? surface : Colors.transparent,
                            border: Border(
                              bottom: BorderSide(
                                color: doc.id == _activeDocId ? primary : Colors.transparent,
                                width: 2,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Text('${doc.title}.md', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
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
                                  child: const Icon(Icons.close, size: 13),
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
                          SizedBox(width: leftW, child: _buildEditor(primary)),
                          MouseRegion(
                            cursor: SystemMouseCursors.resizeColumn,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragUpdate: (details) {
                                setState(() {
                                  _splitRatio = ((leftW + details.delta.dx) / totalW).clamp(0.25, 0.75);
                                });
                              },
                              child: Container(
                                width: 6,
                                color: Theme.of(context).dividerColor,
                              ),
                            ),
                          ),
                          Expanded(
                            child: RepaintBoundary(
                              child: RetroMarkdownPreview(data: _debouncedPreview),
                            ),
                          ),
                        ],
                      );
                    },
                  )
                : (effectiveMode == FlutterViewMode.preview
                    ? RepaintBoundary(
                        child: RetroMarkdownPreview(data: _debouncedPreview),
                      )
                    : _buildEditor(primary)),
          ),
          if (isCompactMobile && effectiveMode == FlutterViewMode.editor)
            Container(
              height: 44,
              decoration: BoxDecoration(
                color: surface,
                border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
              ),
              child: _buildToolbarItems(primary),
            ),
          SafeArea(
            top: false,
            child: Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: surface,
                border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Ln $lines | $words w${_statusMessage != null ? ' | $_statusMessage' : ''}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF737373)),
                    ),
                  ),
                  Text(
                    'Crystal Studio Labs',
                    style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: primary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditor(Color primary) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      padding: const EdgeInsets.all(18),
      child: TextField(
        controller: _controller,
        maxLines: null,
        expands: true,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 14,
          height: 1.7,
          color: widget.isDark ? const Color(0xFFD4D4D4) : const Color(0xFF18181B),
        ),
        cursorColor: primary,
        decoration: const InputDecoration(
          border: InputBorder.none,
          hintText: 'Start typing...',
        ),
        onChanged: _updateActiveContent,
      ),
    );
  }
}
