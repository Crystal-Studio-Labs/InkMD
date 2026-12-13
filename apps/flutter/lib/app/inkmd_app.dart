import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme.dart';
import '../features/editor/slash_menu.dart';
import '../features/preview/markdown_preview.dart';
import '../features/sync/google_drive_sync.dart';
import '../features/vault/ink_document.dart';

enum FlutterViewMode { split, editor, preview }

class InkMdApp extends StatefulWidget {
  const InkMdApp({super.key});

  @override
  State<InkMdApp> createState() => _InkMdAppState();
}

class _InkMdAppState extends State<InkMdApp> {
  static const _themeKey = 'inkmd_theme_mode';
  ThemeMode _themeMode = ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_themeKey);
    if (saved == 'light' && mounted) {
      setState(() => _themeMode = ThemeMode.light);
    }
  }

  Future<void> _toggleTheme() async {
    final next = _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    setState(() => _themeMode = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, next == ThemeMode.light ? 'light' : 'dark');
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'InkMD — Modern Retro Editor',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: InkMdThemes.cleanLight,
      darkTheme: InkMdThemes.retroDark,
      home: EditorScreen(
        isDark: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class EditorScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;

  const EditorScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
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
  FlutterViewMode _viewMode = FlutterViewMode.split;
  bool _syncing = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _loadVault();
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
          '# InkMD Editor\n\nModern Retro Markdown editor for Desktop & Mobile.\n\n'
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
    setState(() {
      _documents = _documents
          .map((d) => d.id == _activeDocId
              ? d.copyWith(content: content, updatedAt: DateTime.now().toUtc())
              : d)
          .toList();
    });
    _persistVault();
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

  Future<void> _openLocalFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['md', 'markdown', 'txt'],
    );
    final path = result?.files.single.path;
    if (path == null) return;
    final content = await File(path).readAsString();
    final title = result!.files.single.name.replaceAll(RegExp(r'\.(md|markdown|txt)$'), '');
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
    final fileName = _titleController.text.trim().isEmpty ? 'untitled' : _titleController.text.trim();
    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Markdown',
      fileName: '$fileName.md',
    );
    if (outputPath != null) {
      await File(outputPath).writeAsString(_controller.text);
      setState(() => _statusMessage = 'Exported $fileName.md');
    }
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

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 768;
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
        child: Column(
          children: [
            DrawerHeader(
              decoration: BoxDecoration(
                color: surface,
                border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('INKMD VAULT', style: TextStyle(fontWeight: FontWeight.bold, color: primary)),
                  IconButton(
                    icon: Icon(Icons.add, color: primary),
                    onPressed: () {
                      final doc = InkDocument(
                        id: 'doc-${DateTime.now().microsecondsSinceEpoch}',
                        title: 'note-${_documents.length + 1}',
                        content: '# New Note\n\n',
                        createdAt: DateTime.now().toUtc(),
                        updatedAt: DateTime.now().toUtc(),
                      );
                      _setDocuments([doc, ..._documents], doc.id);
                      _persistVault();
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
          ],
        ),
      ),
      appBar: AppBar(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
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
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                IconButton(
                  icon: Icon(Icons.bolt, size: 18, color: primary),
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
            ),
          ),
        ),
        title: Row(
          children: [
            const Text('INK', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            Text('MD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: primary)),
            const SizedBox(width: 12),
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
            icon: Icon(widget.isDark ? Icons.light_mode : Icons.dark_mode, size: 19),
            onPressed: widget.onToggleTheme,
            tooltip: 'Toggle Theme',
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
                ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: primary))
                : const Icon(Icons.cloud_sync_outlined, size: 20),
            onPressed: _syncing ? null : _syncDrive,
            tooltip: 'Sync Google Drive',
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
                ? Row(
                    children: [
                      Expanded(child: _buildEditor(primary)),
                      VerticalDivider(width: 1, color: Theme.of(context).dividerColor),
                      Expanded(child: RetroMarkdownPreview(data: _controller.text)),
                    ],
                  )
                : (effectiveMode == FlutterViewMode.preview
                    ? RetroMarkdownPreview(data: _controller.text)
                    : _buildEditor(primary)),
          ),
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: surface,
              border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Ln $lines  |  $words w  ${text.length} ch${_statusMessage != null ? '  |  $_statusMessage' : ''}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF737373)),
                ),
                Text(
                  'Crystal Studio Labs > Shuvranshu',
                  style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: primary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditor(Color primary) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      padding: const EdgeInsets.all(20),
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
