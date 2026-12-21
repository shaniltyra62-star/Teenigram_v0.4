import 'package:flutter/material.dart';
import 'config.dart';
import 'widgets.dart';

class CallsScreen extends StatefulWidget {
  const CallsScreen({super.key});
  @override
  State<CallsScreen> createState() => _CallsScreenState();
}

class _CallsScreenState extends State<CallsScreen> {
  List<Map<String, dynamic>> _calls = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supa
          .from('tg_call_logs')
          .select('id,peer_id,call_type,direction,status,created_at,tg_profiles!tg_call_logs_peer_id_fkey(display_name,avatar_url)')
          .order('created_at', ascending: false)
          .limit(60);
      if (mounted) setState(() => _calls = rows.cast<Map<String, dynamic>>());
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calls'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _calls.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.call_outlined, size: 68, color: Color(0xFF9B7BCE)),
                        SizedBox(height: 14),
                        Text('Your calls will appear here', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        SizedBox(height: 8),
                        Text(
                          'Voice and video calling are not connected yet. Call history will appear after a real calling service is configured.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: _calls.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final call = _calls[index];
                    final profile = (call['tg_profiles'] ?? {}) as Map<String, dynamic>;
                    final name = '${profile['display_name'] ?? 'Teenigram user'}';
                    return ListTile(
                      leading: Avatar(name: name, url: profile['avatar_url']),
                      title: Text(name),
                      subtitle: Text('${call['direction']} · ${call['status']} · ${call['call_type']}'),
                      trailing: Text('${call['created_at']}'.substring(0, 10)),
                    );
                  },
                ),
    );
  }
}
