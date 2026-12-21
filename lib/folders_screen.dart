import 'package:flutter/material.dart';

import 'config.dart';
import 'widgets.dart';

class FoldersScreen extends StatefulWidget {
  const FoldersScreen({super.key});
  @override
  State<FoldersScreen> createState() => _FoldersScreenState();
}

class _FoldersScreenState extends State<FoldersScreen> {
  List<Map<String, dynamic>> _folders = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final f = await supa.from('tg_folders').select().order('created_at');
    if (mounted) setState(() => _folders = f.cast<Map<String, dynamic>>());
  }

  Future<String?> _ask(String title, [String initial = '']) async {
    final c = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Folder name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final t = c.text.trim();
    return ok == true && t.isNotEmpty ? t : null;
  }

  Future<void> _add() async {
    final n = await _ask('New folder');
    if (n == null) return;
    await supa.from('tg_folders').insert({'name': n});
    _load();
  }

  Future<void> _rename(Map<String, dynamic> f) async {
    final n = await _ask('Rename folder', f['name']);
    if (n == null) return;
    await supa.from('tg_folders').update({'name': n}).eq('id', f['id']);
    _load();
  }

  Future<void> _delete(Map<String, dynamic> f) async {
    await supa.from('tg_folders').delete().eq('id', f['id']);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chat Folders')),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Text(
              'Create folders for different groups of chats. Long-press a chat and choose "Add to folder".',
            ),
          ),
          Section(
            children: [
              ListTile(
                leading: Icon(
                  Icons.add_circle,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(
                  'Create New Folder',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                onTap: _add,
              ),
              for (final f in _folders) ...[
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(f['name']),
                  onTap: () => _rename(f),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _delete(f),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
