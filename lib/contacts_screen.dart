import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'widgets.dart';
import 'chat_screen.dart';
import 'new_chat_screen.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});
  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  List<Map<String, dynamic>> _contacts = [];
  String _q = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supa
          .from('tg_contacts')
          .select(
            'tg_profiles!contact_id(id,display_name,username,avatar_url,last_seen)',
          )
          .eq('owner_id', supa.auth.currentUser!.id);
      final list = <Map<String, dynamic>>[];
      for (final r in rows) {
        final p = r['tg_profiles'];
        if (p is Map<String, dynamic>) list.add(p);
      }
      list.sort(
        (a, b) => ('${a['display_name']}').toLowerCase().compareTo(
          '${b['display_name']}'.toLowerCase(),
        ),
      );
      if (mounted) {
        setState(() {
          _contacts = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not load contacts: $e')));
      }
    }
  }

  Future<void> _open(Map<String, dynamic> p) async {
    final id = await supa.rpc('tg_create_direct', params: {'other': p['id']});
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          id: id,
          title: p['display_name'] ?? p['username'] ?? 'Chat',
          kind: 'direct',
        ),
      ),
    );
  }

  Future<void> _remove(Map<String, dynamic> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Remove ${p['display_name']} from contacts?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await supa.from('tg_contacts').delete().eq('contact_id', p['id']);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final shown = _contacts
        .where(
          (p) =>
              q.isEmpty ||
              '${p['display_name']} ${p['username']}'.toLowerCase().contains(q),
        )
        .toList();
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                const SizedBox(width: 60),
                const Expanded(
                  child: Center(
                    child: Text(
                      'Contacts',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Pill(
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const NewChatScreen(addContact: true),
                      ),
                    );
                    _load();
                  },
                  child: const Icon(Icons.add),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search',
                filled: true,
                fillColor: surfaceOf(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          Expanded(
            child: Container(
              color: surfaceOf(context),
              child: ListView(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.person_add_alt,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: Text(
                      'Invite Friends',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    onTap: () {
                      Clipboard.setData(
                        const ClipboardData(
                          text: 'Join me on Teenigram! Download the app and add me as a contact.',
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Invite message copied. Paste it anywhere.',
                          ),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (shown.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(
                        child: Text(
                          'No contacts yet. Tap + to find people.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  else
                    for (final p in shown)
                      ListTile(
                        leading: Avatar(
                          name: '${p['display_name'] ?? p['username'] ?? '?'}',
                          url: p['avatar_url'],
                          online: isOnline(p['last_seen']),
                        ),
                        title: Text(
                          '${p['display_name'] ?? p['username']}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          presenceText(p['last_seen']),
                          style: TextStyle(
                            color: isOnline(p['last_seen'])
                                ? Theme.of(context).colorScheme.primary
                                : null,
                          ),
                        ),
                        onTap: () => _open(p),
                        onLongPress: () => _remove(p),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
