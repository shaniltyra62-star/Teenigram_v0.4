import 'package:flutter/material.dart';

import 'config.dart';
import 'widgets.dart';
import 'chat_screen.dart';

class ChannelsScreen extends StatefulWidget {
  const ChannelsScreen({super.key});
  @override
  State<ChannelsScreen> createState() => _ChannelsScreenState();
}

class _ChannelsScreenState extends State<ChannelsScreen> {
  List<Map<String, dynamic>> _rows = [];
  Set<String> _mine = {};

  @override
  void initState() {
    super.initState();
    _search('');
  }

  Future<void> _search(String q) async {
    final term = q.trim().replaceAll(RegExp(r'[%,()]'), '');
    final mine = await supa
        .from('tg_members')
        .select('conversation_id')
        .eq('user_id', supa.auth.currentUser!.id);
    final rows = await supa
        .from('tg_conversations')
        .select('id,title,description')
        .eq('kind', 'channel')
        .ilike('title', '%$term%')
        .limit(40);
    if (!mounted) return;
    setState(() {
      _mine = mine.map<String>((r) => r['conversation_id'] as String).toSet();
      _rows = rows.cast<Map<String, dynamic>>();
    });
  }

  Future<void> _open(Map<String, dynamic> c) async {
    if (!_mine.contains(c['id'])) {
      await supa.rpc('tg_join_channel', params: {'cid': c['id']});
    }
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          id: c['id'],
          title: c['title'] ?? 'Channel',
          kind: 'channel',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Browse channels')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              onChanged: _search,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search channels',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: _rows.isEmpty
                ? const Center(child: Text('No channels found'))
                : ListView.builder(
                    itemCount: _rows.length,
                    itemBuilder: (_, i) {
                      final c = _rows[i];
                      final joined = _mine.contains(c['id']);
                      return ListTile(
                        leading: Avatar(
                          name: c['title'] ?? '',
                          kind: 'channel',
                        ),
                        title: Text(c['title'] ?? ''),
                        subtitle: Text(
                          c['description'] ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: joined
                            ? const Text('Joined')
                            : FilledButton.tonal(
                                onPressed: () => _open(c),
                                child: const Text('Join'),
                              ),
                        onTap: () => _open(c),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
