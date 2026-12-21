import 'package:flutter/material.dart';
import 'config.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  Map<String, dynamic> _prefs = {
    'messages': true,
    'groups': true,
    'channels': true,
    'stories': true,
    'calls': true,
  };
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final profile = await supa
          .from('tg_profiles')
          .select('notification_preferences')
          .eq('id', supa.auth.currentUser!.id)
          .single();
      final value = profile['notification_preferences'];
      if (value is Map && mounted) {
        setState(() => _prefs = Map<String, dynamic>.from(value));
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _set(String key, bool value) async {
    final next = {..._prefs, key: value};
    setState(() => _prefs = next);
    try {
      await supa
          .from('tg_profiles')
          .update({'notification_preferences': next})
          .eq('id', supa.auth.currentUser!.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save setting: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const options = [
      ('messages', 'Message notifications', Icons.chat_bubble_outline),
      ('groups', 'Group notifications', Icons.groups_outlined),
      ('channels', 'Channel notifications', Icons.campaign_outlined),
      ('stories', 'Story notifications', Icons.auto_awesome_outlined),
      ('calls', 'Call notifications', Icons.call_outlined),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications & Sounds')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(
                    'Choose which Teenigram activity can notify you. Device notification permissions must also be enabled in Android settings.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                for (final option in options)
                  SwitchListTile(
                    title: Text(option.$2),
                    secondary: Icon(option.$3),
                    value: _prefs[option.$1] == true,
                    onChanged: (value) => _set(option.$1, value),
                  ),
              ],
            ),
    );
  }
}
