import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models/ink_document.dart';
import 'sync/google_drive_sync.dart';
import 'widgets/markdown_preview.dart';

void main() {
  runApp(const InkMdApp());
}

class InkMdApp extends StatelessWidget {
  const InkMdApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'InkMD — Modern Retro Editor',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF121212),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFF97316),
          surface: Color(0xFF1A1A1A),
        ),
        dividerColor: const Color(0xFF333333),
      ),
      home: const EditorScreen(),
    );
  }
}

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  static const _vaultPrefsKey = 'inkmd_flutter_vault_v1';

  final TextEditingController _controller = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final GoogleDriveSyncService _driveService = GoogleDriveSyncService();

  List<InkDocument> _documents = [];
  String _activeDocId = '';
  bool _showPreviewMobile = false;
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
          '## Features\n- **Split-pane** live preview\n- **KaTeX Math**: \$E = mc^2\$\n'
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
    final text = _controller.text;
    final words = text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;
    final lines = text.split('\n').length;

    return Scaffold(
      drawer: Drawer(
        backgroundColor: const Color(0xFF161616),
        child: Column(
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(
                color: Color(0xFF1A1A1A),
                border: Border(bottom: BorderSide(color: Color(0xFF333333))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'INKMD VAULT',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFF97316)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add, color: Color(0xFFF97316)),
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
                    selectedTileColor: const Color(0xFF262626),
                    leading: Icon(
                      Icons.description_outlined,
                      size: 18,
                      color: active ? const Color(0xFFF97316) : Colors.grey,
                    ),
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
        backgroundColor: const Color(0xFF1A1A1A),
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Container(
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0xFF1A1A1A),
              border: Border(
                top: BorderSide(color: Color(0xFF333333)),
                bottom: BorderSide(color: Color(0xFF333333)),
              ),
            ),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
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
            const Text('MD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFFF97316))),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _titleController,
                onChanged: _updateActiveTitle,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  filled: true,
                  fillColor: Color(0xFF121212),
                  border: OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF333333))),
                  suffixText: '.md',
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: _syncing
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF97316)))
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
                backgroundColor: const Color(0xFFF97316),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: _saveLocalFile,
              icon: const Icon(Icons.download, size: 16),
              label: isWide ? const Text('EXPORT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)) : const SizedBox.shrink(),
            ),
          ),
          if (!isWide)
            IconButton(
              icon: Icon(_showPreviewMobile ? Icons.edit : Icons.visibility, size: 20),
              onPressed: () => setState(() => _showPreviewMobile = !_showPreviewMobile),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: isWide
                ? Row(
                    children: [
                      Expanded(child: _buildEditor()),
                      const VerticalDivider(width: 1, color: Color(0xFF333333)),
                      Expanded(child: RetroMarkdownPreview(data: _controller.text)),
                    ],
                  )
                : (_showPreviewMobile
                    ? RetroMarkdownPreview(data: _controller.text)
                    : _buildEditor()),
          ),
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: const BoxDecoration(
              color: Color(0xFF1A1A1A),
              border: Border(top: BorderSide(color: Color(0xFF333333))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Ln $lines  |  $words w  ${text.length} ch${_statusMessage != null ? '  |  $_statusMessage' : ''}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF737373)),
                ),
                const Text(
                  'Crystal Studio Dev > Shuvranshu',
                  style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFFF97316)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditor() {
    return Container(
      color: const Color(0xFF121212),
      padding: const EdgeInsets.all(20),
      child: TextField(
        controller: _controller,
        maxLines: null,
        expands: true,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 14,
          height: 1.7,
          color: Color(0xFFD4D4D4),
        ),
        cursorColor: const Color(0xFFF97316),
        decoration: const InputDecoration(
          border: InputBorder.none,
          hintText: 'Start typing...',
          hintStyle: TextStyle(color: Color(0xFF525252)),
        ),
        onChanged: _updateActiveContent,
      ),
    );
  }
}
