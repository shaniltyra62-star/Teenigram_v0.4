import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'widgets.dart';
import 'chat_screen.dart';
import 'new_chat_screen.dart';
import 'channels_screen.dart';
import 'stories.dart';
import 'notifications_screen.dart';

String chatTime(String iso) {
  final d = DateTime.parse(iso).toLocal();
  final now = DateTime.now();
  if (d.year == now.year && d.month == now.month && d.day == now.day)
    return hhmm(iso);
  final diff = now.difference(d).inDays;
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  if (diff < 6) return days[d.weekday - 1];
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year % 100}';
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Map<String, dynamic>> _chats = [], _folders = [], _folderChats = [];
  List<Map<String, dynamic>> _storyUsers = [];
  bool _loading = true, _editing = false;
  String _filter = 'all';
  RealtimeChannel? _ch;
  String get _me => supa.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _loadAll();
    _ch = supa
        .channel('home-messages')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'tg_messages',
          callback: (_) => _loadChats(),
        )
        .subscribe();
  }

  @override
  void dispose() {
    if (_ch != null) supa.removeChannel(_ch!);
    super.dispose();
  }

  void _snack(String m) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _loadAll() async {
    try {
      await supa.rpc('tg_get_saved');
    } catch (_) {}
    await Future.wait([_loadChats(), _loadFolders(), _loadStories()]);
  }

  Future<void> _loadChats() async {
    try {
      final data = await supa.rpc('tg_my_chats') as List;
      if (!mounted) return;
      final chats = data.cast<Map<String, dynamic>>();
      var total = 0;
      for (final c in chats) {
        if (c['muted'] != true) total += ((c['unread'] ?? 0) as num).toInt();
      }
      unreadTotal.value = total;
      setState(() {
        _chats = chats;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      _snack('Could not load chats. Did you run schema.sql? ($e)');
    }
  }

  Future<void> _loadFolders() async {
    try {
      final f = await supa.from('tg_folders').select().order('created_at');
      final fc = await supa.from('tg_folder_chats').select();
      if (mounted) {
        setState(() {
          _folders = f.cast<Map<String, dynamic>>();
          _folderChats = fc.cast<Map<String, dynamic>>();
          if (_filter.startsWith('f:') &&
              !_folders.any((x) => 'f:${x['id']}' == _filter)) {
            _filter = 'all';
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _loadStories() async {
    try {
      final rows = await supa
          .from('tg_stories')
          .select(
            'id,user_id,image_url,caption,created_at,tg_profiles(display_name,avatar_url)',
          )
          .order('created_at');
      final views = await supa
          .from('tg_story_views')
          .select('story_id')
          .eq('viewer_id', _me);
      final seen = views.map<int>((v) => v['story_id'] as int).toSet();
      final byUser = <String, Map<String, dynamic>>{};
      for (final r in rows) {
        final uid = r['user_id'] as String;
        final prof = (r['tg_profiles'] ?? {}) as Map<String, dynamic>;
        final g = byUser.putIfAbsent(
          uid,
          () => {
            'user_id': uid,
            'name': prof['display_name'] ?? 'User',
            'avatar': prof['avatar_url'],
            'stories': <Map<String, dynamic>>[],
            'all_seen': true,
          },
        );
        (g['stories'] as List).add(r);
        if (!seen.contains(r['id'])) g['all_seen'] = false;
      }
      final list = byUser.values.toList()
        ..sort(
          (a, b) => (a['all_seen'] == true ? 1 : 0).compareTo(
            b['all_seen'] == true ? 1 : 0,
          ),
        );
      if (mounted) setState(() => _storyUsers = list);
    } catch (_) {}
  }

  Future<void> _postStory() async {
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1600,
      );
      if (f == null) return;
      final url = await uploadImage('tg-media', f);
      await supa.from('tg_stories').insert({'image_url': url});
      _snack('Story posted for 24 hours');
      _loadStories();
    } catch (e) {
      _snack('Could not post story: $e');
    }
  }

  Future<void> _openStories(Map<String, dynamic> g) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoryViewer(
          name: g['name'],
          avatar: g['avatar'],
          stories: (g['stories'] as List).cast<Map<String, dynamic>>(),
          mine: g['user_id'] == _me,
        ),
      ),
    );
    _loadStories();
  }

  Future<void> _go(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    _loadAll();
  }

  Future<void> _flag(Map<String, dynamic> c, {bool? pin, bool? mute}) async {
    try {
      await supa.rpc(
        'tg_set_chat_flags',
        params: {'cid': c['id'], 'pin': pin, 'mute': mute},
      );
      await _loadChats();
    } catch (e) {
      _snack('Could not update chat: $e');
    }
  }

  Future<void> _leave(Map<String, dynamic> c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Remove "${c['title']}" from your chats?'),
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
    await supa.rpc('tg_leave_chat', params: {'cid': c['id']});
    _loadChats();
  }

  bool _inFolder(dynamic fid, dynamic cid) => _folderChats.any(
    (x) => x['folder_id'] == fid && x['conversation_id'] == cid,
  );

  Future<void> _toggleFolder(dynamic fid, dynamic cid, bool add) async {
    try {
      if (add) {
        await supa.from('tg_folder_chats').insert({
          'folder_id': fid,
          'conversation_id': cid,
        });
      } else {
        await supa.from('tg_folder_chats').delete().match({
          'folder_id': fid,
          'conversation_id': cid,
        });
      }
      await _loadFolders();
    } catch (e) {
      _snack('Could not update folder: $e');
    }
  }

  void _chatMenu(Map<String, dynamic> c) {
    final pinned = c['pinned'] == true, muted = c['muted'] == true;
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(pinned ? Icons.push_pin_outlined : Icons.push_pin),
              title: Text(pinned ? 'Unpin' : 'Pin'),
              onTap: () {
                Navigator.pop(context);
                _flag(c, pin: !pinned);
              },
            ),
            ListTile(
              leading: Icon(
                muted ? Icons.volume_up_outlined : Icons.volume_off_outlined,
              ),
              title: Text(muted ? 'Unmute' : 'Mute'),
              onTap: () {
                Navigator.pop(context);
                _flag(c, mute: !muted);
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: const Text('Add to folder'),
              onTap: () {
                Navigator.pop(context);
                _folderSheet(c);
              },
            ),
            if (c['kind'] != 'saved')
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text(
                  'Remove',
                  style: TextStyle(color: Colors.red),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _leave(c);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _folderSheet(Map<String, dynamic> c) {
    showModalBottomSheet(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text(
                  'Add to folder',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (_folders.isEmpty)
                const ListTile(
                  title: Text(
                    'No folders yet. Create one in Settings > Chat Folders.',
                  ),
                ),
              for (final f in _folders)
                CheckboxListTile(
                  value: _inFolder(f['id'], c['id']),
                  title: Text(f['name']),
                  onChanged: (v) async {
                    await _toggleFolder(f['id'], c['id'], v == true);
                    set(() {});
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _newMenu() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_add_alt_1),
              title: const Text('New message'),
              onTap: () {
                Navigator.pop(context);
                _go(const NewChatScreen());
              },
            ),
            ListTile(
              leading: const Icon(Icons.group_add),
              title: const Text('New group'),
              onTap: () {
                Navigator.pop(context);
                _go(const NewChatScreen(group: true));
              },
            ),
            ListTile(
              leading: const Icon(Icons.campaign),
              title: const Text('New channel'),
              onTap: () {
                Navigator.pop(context);
                _newChannel();
              },
            ),
            ListTile(
              leading: const Icon(Icons.explore),
              title: const Text('Browse channels'),
              onTap: () {
                Navigator.pop(context);
                _go(const ChannelsScreen());
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _newChannel() async {
    final t = TextEditingController();
    final d = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('New channel'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: t,
              decoration: const InputDecoration(labelText: 'Channel name'),
            ),
            TextField(
              controller: d,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (ok != true || t.text.trim().isEmpty) return;
    final id = await supa.rpc(
      'tg_create_channel',
      params: {'title': t.text.trim(), 'description': d.text.trim()},
    );
    if (!mounted) return;
    _go(ChatScreen(id: id, title: t.text.trim(), kind: 'channel'));
  }

  List<Map<String, dynamic>> _visible() {
    if (_filter == 'groups')
      return _chats.where((c) => c['kind'] == 'group').toList();
    if (_filter == 'channels')
      return _chats.where((c) => c['kind'] == 'channel').toList();
    if (_filter.startsWith('f:')) {
      final fid = int.tryParse(_filter.substring(2));
      return _chats.where((c) => _inFolder(fid, c['id'])).toList();
    }
    return _chats;
  }

  int _badge(bool Function(Map<String, dynamic>) test) =>
      _chats.where((c) => test(c) && ((c['unread'] ?? 0) as num) > 0).length;

  Widget _storiesRow() {
    final cs = Theme.of(context).colorScheme;
    final mine = _storyUsers.where((g) => g['user_id'] == _me).toList();
    final others = _storyUsers.where((g) => g['user_id'] != _me).toList();
    Widget item(Widget avatar, String label, VoidCallback onTap) =>
        GestureDetector(
          onTap: onTap,
          child: SizedBox(
            width: 74,
            child: Column(
              children: [
                avatar,
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        );
    return SizedBox(
      height: 92,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          item(
            Stack(
              clipBehavior: Clip.none,
              children: [
                Avatar(
                  name: 'Me',
                  url: mine.isNotEmpty
                      ? mine.first['stories'].last['image_url']
                      : null,
                  radius: 28,
                  ring: mine.isNotEmpty ? cs.primary : null,
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: GestureDetector(
                    onTap: _postStory,
                    child: CircleAvatar(
                      radius: 11,
                      backgroundColor: cs.primary,
                      child: Icon(Icons.add, size: 16, color: cs.onPrimary),
                    ),
                  ),
                ),
              ],
            ),
            'My Story',
            () => mine.isNotEmpty ? _openStories(mine.first) : _postStory(),
          ),
          for (final g in others)
            item(
              Avatar(
                name: g['name'],
                url: g['avatar'],
                radius: 28,
                ring: g['all_seen'] == true ? Colors.grey.shade400 : cs.primary,
              ),
              g['name'],
              () => _openStories(g),
            ),
        ],
      ),
    );
  }

  Widget _folderTabs() {
    final cs = Theme.of(context).colorScheme;
    final tabs = <(String, String, int)>[
      ('all', 'All', 0),
      ('groups', 'Groups', _badge((c) => c['kind'] == 'group')),
      ('channels', 'Channels', _badge((c) => c['kind'] == 'channel')),
      for (final f in _folders)
        (
          'f:${f['id']}',
          f['name'] as String,
          _badge((c) => _inFolder(f['id'], c['id'])),
        ),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: surfaceOf(context),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final t in tabs)
              GestureDetector(
                onTap: () => setState(() => _filter = t.$1),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _filter == t.$1
                        ? Colors.grey.withOpacity(0.2)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Text(
                        t.$2,
                        style: TextStyle(
                          fontWeight: _filter == t.$1
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                      if (t.$3 > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: cs.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${t.$3}',
                            style: TextStyle(fontSize: 12, color: cs.onPrimary),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> c) {
    final cs = Theme.of(context).colorScheme;
    final title = (c['title'] ?? 'Chat') as String;
    final kind = c['kind'] as String;
    final unread = ((c['unread'] ?? 0) as num).toInt();
    final muted = c['muted'] == true, pinned = c['pinned'] == true;
    final mine = c['last_mine'] == true, read = c['last_read'] == true;
    final showTicks = mine && kind != 'saved' && kind != 'channel';

    Widget trailing;
    if (_editing) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined),
            onPressed: () => _flag(c, pin: !pinned),
          ),
          IconButton(
            icon: Icon(muted ? Icons.volume_off : Icons.volume_up_outlined),
            onPressed: () => _flag(c, mute: !muted),
          ),
          if (kind != 'saved')
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => _leave(c),
            ),
        ],
      );
    } else {
      trailing = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showTicks)
                Icon(
                  read ? Icons.done_all : Icons.done,
                  size: 16,
                  color: read ? const Color(0xFF34C759) : Colors.grey,
                ),
              const SizedBox(width: 3),
              Text(
                chatTime(c['last_at']),
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (unread > 0)
            Container(
              constraints: const BoxConstraints(minWidth: 22),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: muted ? Colors.grey : cs.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$unread',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: cs.onPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else if (pinned)
            Icon(Icons.push_pin, size: 16, color: Colors.grey.shade500)
          else
            const SizedBox(height: 20),
        ],
      );
    }

    return InkWell(
      onTap: () => _go(ChatScreen(id: c['id'], title: title, kind: kind)),
      onLongPress: () => _chatMenu(c),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            Avatar(
              name: title,
              url: c['avatar_url'],
              kind: kind,
              radius: 28,
              online: kind == 'direct' && isOnline(c['partner_seen']),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16.5,
                          ),
                        ),
                      ),
                      if (muted)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.volume_off,
                            size: 15,
                            color: Colors.grey.shade500,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    c['last_body'] ?? 'No messages yet',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 14.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _visible();
    final onlySaved = _chats.where((c) => c['kind'] != 'saved').isEmpty;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                Pill(
                  onTap: () => setState(() => _editing = !_editing),
                  child: Text(_editing ? 'Done' : 'Edit'),
                ),
                const Expanded(
                  child: Center(
                    child: Text(
                      'Chats',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Pill(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => _go(const NotificationsScreen()),
                        child: const Icon(Icons.notifications_none),
                      ),
                      const SizedBox(width: 14),
                      InkWell(
                        onTap: _postStory,
                        child: const Icon(Icons.add_circle_outline),
                      ),
                      const SizedBox(width: 14),
                      InkWell(
                        onTap: _newMenu,
                        child: const Icon(Icons.edit_outlined),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _storiesRow(),
          _folderTabs(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadAll,
                    child: Container(
                      color: surfaceOf(context),
                      child: ListView(
                        children: [
                          for (var i = 0; i < list.length; i++) ...[
                            _row(list[i]),
                            if (i < list.length - 1)
                              const Divider(height: 1, indent: 82),
                          ],
                          if (_filter == 'all' && onlySaved)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 48),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.forum_outlined,
                                    size: 72,
                                    color: Colors.grey.shade400,
                                  ),
                                  const SizedBox(height: 12),
                                  const Text('You have no conversations yet.'),
                                  const SizedBox(height: 16),
                                  FilledButton(
                                    onPressed: () => _go(const NewChatScreen()),
                                    child: const Text('New Message'),
                                  ),
                                ],
                              ),
                            ),
                          if (_filter != 'all' && list.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 48),
                              child: Center(child: Text('Nothing here yet.')),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
