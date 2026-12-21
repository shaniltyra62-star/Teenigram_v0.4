import 'package:flutter/material.dart';

import 'config.dart';
import 'chat_screen.dart';
import 'widgets.dart';

class NewChatScreen extends StatefulWidget {
  final bool group;
  final bool addContact;
  const NewChatScreen({super.key, this.group = false, this.addContact = false});
  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  final _q = TextEditingController();
  final _title = TextEditingController();
  List<Map<String, dynamic>> _results = [];
  final Map<String, String> _picked = {};

  Future<void> _search(String q) async {
    final me = supa.auth.currentUser!.id;
    final term = q.trim().replaceAll(RegExp(r'[%,()]'), '');
    var query = supa
        .from('tg_profiles')
        .select('id,username,display_name,avatar_url,last_seen')
        .neq('id', me);
    if (term.isNotEmpty) {
      query = query.or('username.ilike.%$term%,display_name.ilike.%$term%');
    }
    final rows = await query.limit(30);
    if (mounted) setState(() => _results = rows.cast<Map<String, dynamic>>());
  }

  @override
  void initState() {
    super.initState();
    _search('');
  }

  String _name(Map<String, dynamic> p) =>
      (p['display_name'] ?? p['username'] ?? '?');

  Future<void> _addContact(Map<String, dynamic> p) async {
    try {
      await supa.from('tg_contacts').insert({'contact_id': p['id']});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${_name(p)} added to contacts')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${_name(p)} is already in your contacts')),
        );
      }
    }
  }

  Future<void> _startDirect(Map<String, dynamic> p) async {
    final id = await supa.rpc('tg_create_direct', params: {'other': p['id']});
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(id: id, title: _name(p), kind: 'direct'),
      ),
    );
  }

  Future<void> _createGroup() async {
    final t = _title.text.trim();
    if (t.isEmpty || _picked.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add a group name and at least one member.'),
        ),
      );
      return;
    }
    final id = await supa.rpc(
      'tg_create_group',
      params: {'title': t, 'member_ids': _picked.keys.toList()},
    );
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(id: id, title: t, kind: 'group'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.addContact
              ? 'Add contact'
              : (widget.group ? 'New group' : 'New message'),
        ),
      ),
      floatingActionButton: widget.group
          ? FloatingActionButton(
              onPressed: _createGroup,
              child: const Icon(Icons.check),
            )
          : null,
      body: Column(
        children: [
          if (widget.group)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'Group name',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _q,
              onChanged: _search,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search by name or username',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: _results.length,
              itemBuilder: (_, i) {
                final p = _results[i];
                final picked = _picked.containsKey(p['id']);
                return ListTile(
                  leading: Avatar(
                    name: _name(p),
                    url: p['avatar_url'],
                    online: isOnline(p['last_seen']),
                  ),
                  title: Text(_name(p)),
                  subtitle: Text('@${p['username'] ?? ''}'),
                  trailing: widget.group
                      ? Checkbox(value: picked, onChanged: null)
                      : null,
                  onTap: () {
                    if (widget.addContact) return _addContact(p);
                    if (!widget.group) return _startDirect(p);
                    setState(
                      () => picked
                          ? _picked.remove(p['id'])
                          : _picked[p['id']] = _name(p),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
