import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'config.dart';
import 'widgets.dart';
import 'channels_screen.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _search = TextEditingController();
  final _post = TextEditingController();
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _channels = [];
  Map<int, int> _reactionCounts = {};
  bool _loading = true, _posting = false;
  String _category = 'For you';
  final _categories = const ['For you', 'Trending', 'Gaming', 'Technology', 'Education', 'Music', 'Sports', 'Art'];

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _search.dispose(); _post.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final rows = await supa.from('tg_posts').select('id,user_id,body,image_url,category,created_at,tg_profiles(display_name,username,avatar_url)').order('created_at', ascending: false).limit(60);
      final reactionRows = await supa.from('tg_post_reactions').select('post_id');
      final counts = <int,int>{};
      for (final reaction in reactionRows) { final id = reaction['post_id'] as int; counts[id] = (counts[id] ?? 0) + 1; }
      final filteredRows = rows.where((r) => _category == 'For you' || _category == 'Trending' || r['category'] == _category).toList();
      if (_category == 'Trending') { filteredRows.sort((a,b) => (counts[b['id']] ?? 0).compareTo(counts[a['id']] ?? 0)); }
      final channels = await supa.from('tg_conversations').select('id,title,description').eq('kind', 'channel').order('created_at', ascending: false).limit(12);
      if (mounted) setState(() { _posts = filteredRows.cast<Map<String,dynamic>>(); _channels = channels.cast<Map<String,dynamic>>(); _reactionCounts = counts; _loading = false; });
    } catch (e) { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _createPost() async {
    final body = _post.text.trim();
    if (body.isEmpty) return;
    setState(() => _posting = true);
    try {
      await supa.from('tg_posts').insert({'body': body, 'category': _category == 'For you' || _category == 'Trending' ? 'General' : _category});
      _post.clear(); await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your post is live.')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not publish post: $e'))); }
    if (mounted) setState(() => _posting = false);
  }

  Future<void> _addPhoto() async {
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 82, maxWidth: 1600);
      if (file == null) return;
      final url = await uploadImage('tg-media', file);
      await supa.from('tg_posts').insert({'body': _post.text.trim(), 'image_url': url, 'category': _category == 'For you' || _category == 'Trending' ? 'General' : _category});
      _post.clear(); await _load();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not publish photo: $e'))); }
  }

  Future<void> _react(Map<String,dynamic> post) async {
    try {
      await supa.from('tg_post_reactions').upsert({'post_id': post['id'], 'user_id': supa.auth.currentUser!.id, 'emoji': '💜'});
      await _load(); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reaction added')));
    } catch (_) {}
  }

  Future<void> _report(Map<String,dynamic> post) async {
    final reason = await showDialog<String>(context: context, builder: (c) => SimpleDialog(title: const Text('Report post'), children: [for (final r in ['Bullying or harassment','Spam or scam','Inappropriate content','Other']) SimpleDialogOption(onPressed: () => Navigator.pop(c,r), child: Text(r))]));
    if (reason == null) return;
    try { await supa.from('tg_reports').insert({'target_type':'post','target_id':'${post['id']}','reason':reason}); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report submitted for review.'))); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not submit report: $e'))); }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(bottom: false, child: RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 10), child: Row(children: [const Expanded(child: Text('Explore', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800))), IconButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _ExploreSearchScreen())), icon: const Icon(Icons.search))])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: TextField(controller: _post, minLines: 1, maxLines: 4, decoration: InputDecoration(hintText: 'Share something with the community…', filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none), suffixIcon: IconButton(onPressed: _addPhoto, icon: const Icon(Icons.photo_outlined))))),
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: _posting ? null : _createPost, icon: const Icon(Icons.send, size: 16), label: Text(_posting ? 'Posting…' : 'Post')))),
      SizedBox(height: 42, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [for (final c in _categories) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: ChoiceChip(label: Text(c), selected: _category == c, onSelected: (_) { setState(() => _category = c); _load(); }))])),
      Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), child: Row(children: [const Expanded(child: Text('Discover channels', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17))), TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _ExploreSearchScreen(channelsOnly: true))), child: const Text('See all'))])),
      SizedBox(height: 112, child: _channels.isEmpty ? const Center(child: Text('Channels will appear here')) : ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [for (final ch in _channels) SizedBox(width: 145, child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.campaign, color: Color(0xFFB44CFF)), const SizedBox(height: 5), Text('${ch['title'] ?? 'Channel'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)), Text('${ch['description'] ?? 'Public channel'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall)]))))])),
      Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), child: const Text('Community posts', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17))),
      if (_loading) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())) else if (_posts.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('No posts yet. Be the first to share something!'))),
      for (final p in _posts) Card(margin: const EdgeInsets.fromLTRB(12, 5, 12, 8), child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [Avatar(name: '${(p['tg_profiles'] ?? {})['display_name'] ?? 'Teenigram user'}', url: (p['tg_profiles'] ?? {})['avatar_url'], radius: 20), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${(p['tg_profiles'] ?? {})['display_name'] ?? 'Teenigram user'}', style: const TextStyle(fontWeight: FontWeight.bold)), Text('@${(p['tg_profiles'] ?? {})['username'] ?? 'user'} · ${DateTime.parse(p['created_at']).toLocal().toString().substring(0,16)}', style: Theme.of(context).textTheme.bodySmall)])), IconButton(onPressed: () => _report(p), icon: const Icon(Icons.more_horiz))]), if ((p['body'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text('${p['body']}')), if ((p['image_url'] ?? '').toString().isNotEmpty) ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(p['image_url'], width: double.infinity, fit: BoxFit.cover, errorBuilder: (_,__,___) => const SizedBox(height: 100, child: Center(child: Icon(Icons.broken_image))))), Row(children: [IconButton(onPressed: () => _react(p), icon: Icon(Icons.favorite_border, color: cs.primary)), Text('${_reactionCounts[p['id']] ?? 0}'), const Spacer(), const Icon(Icons.public, size: 16), const SizedBox(width: 4), const Text('Public')])]))),
    ])));
  }
}

class _ExploreSearchScreen extends StatefulWidget {
  final bool channelsOnly;
  const _ExploreSearchScreen({this.channelsOnly = false});
  @override
  State<_ExploreSearchScreen> createState() => _ExploreSearchScreenState();
}
class _ExploreSearchScreenState extends State<_ExploreSearchScreen> {
  final _q = TextEditingController();
  List<Map<String,dynamic>> _rows = [];
  bool _busy = false;
  Future<void> _search(String q) async {
    setState(() => _busy = true);
    try {
      final term = q.trim().replaceAll(RegExp(r'[%,()]'), '');
      final rows = await supa.from('tg_conversations').select('id,title,description').eq('kind','channel').ilike('title','%$term%').limit(50);
      if (mounted) setState(() { _rows = rows.cast<Map<String,dynamic>>(); _busy = false; });
    } catch (_) { if (mounted) setState(() => _busy = false); }
  }
  @override
  void initState() { super.initState(); _search(''); }
  @override
  void dispose() { _q.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(widget.channelsOnly ? 'Channels' : 'Discover')) , body: Column(children: [Padding(padding: const EdgeInsets.all(12), child: TextField(controller: _q, onChanged: _search, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search public channels', border: OutlineInputBorder()))), if (_busy) const LinearProgressIndicator(), Expanded(child: ListView(children: [for (final r in _rows) ListTile(leading: const CircleAvatar(child: Icon(Icons.campaign)), title: Text('${r['title']}'), subtitle: Text('${r['description'] ?? ''}'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChannelsScreen())))]))]));
}
