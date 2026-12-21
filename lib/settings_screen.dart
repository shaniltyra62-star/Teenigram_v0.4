import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'widgets.dart';
import 'chat_screen.dart';
import 'folders_screen.dart';
import 'profile_screen.dart';
import 'notifications_screen.dart';
import 'media_screen.dart';
import 'notification_settings_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, dynamic> _p = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await supa
          .from('tg_profiles')
          .select()
          .eq('id', supa.auth.currentUser!.id)
          .single();
      if (mounted) setState(() => _p = p);
    } catch (_) {}
  }

  Future<void> _go(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    _load();
  }

  Future<void> _photo() async {
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 800,
      );
      if (f == null) return;
      final url = await uploadImage('tg-avatars', f);
      await supa
          .from('tg_profiles')
          .update({'avatar_url': url})
          .eq('id', supa.auth.currentUser!.id);
      _load();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not update photo: $e')));
    }
  }

  Future<void> _saved() async {
    final id = await supa.rpc('tg_get_saved');
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ChatScreen(id: id, title: 'Saved Messages', kind: 'saved'),
      ),
    );
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text('This permanently deletes your profile, messages, posts and files. It cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    final uid = supa.auth.currentUser!.id;
    try {
      await supa.rpc('tg_delete_account');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not delete account: $e')));
      }
      return;
    }
    try {
      for (final bucket in ['tg-avatars', 'tg-media']) {
        final store = supa.storage.from(bucket);
        while (true) {
          final files = await store.list(path: uid);
          if (files.isEmpty) break;
          final gone = await store.remove([for (final f in files) '$uid/${f.name}']);
          if (gone.isEmpty) break;
        }
      }
    } catch (e) {
      debugPrint('File cleanup failed for $uid: $e');
    }
    await supa.auth.signOut(scope: SignOutScope.local);
  }

  void _about() {
    showAboutDialog(
      context: context,
      applicationName: 'Teenigram',
      applicationVersion: '0.2.0',
      applicationLegalese: 'Connect. Express. Belong.',
    );
  }

  void _privacy() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text('Privacy & Security', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              SizedBox(height: 10),
              Text('Keep your profile information private. Only share personal details with people you trust. Never share your sign-in codes.'),
              SizedBox(height: 12),
              Text('Messages are not yet end-to-end encrypted. You can delete your account from Settings.'),
            ],
          ),
        ),
      ),
    );
  }

  void _safety() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text('Teenigram Safety Centre', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              SizedBox(height: 10),
              Text('You can report posts from Explore and report or block unwanted users from supported conversation controls. Never share your password, home address, school timetable or verification codes.'),
              SizedBox(height: 12),
              Text('Reports are reviewed by the Teenigram moderation team.'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(
    IconData icon,
    Color color,
    String text,
    VoidCallback onTap, {
    Color? textColor,
  }) => ListTile(
    leading: Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: Colors.white, size: 19),
    ),
    title: Text(text, style: TextStyle(color: textColor)),
    trailing: textColor == null
        ? const Icon(Icons.chevron_right, color: Colors.grey)
        : null,
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) {
    final name = '${_p['display_name'] ?? ''}';
    final username = '${_p['username'] ?? ''}';
    final needsUsername = username.startsWith('user_') || username.isEmpty;
    final hasAvatar = (_p['avatar_url'] ?? '').toString().isNotEmpty;
    return SafeArea(
      bottom: false,
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                const SizedBox(width: 60),
                const Expanded(
                  child: Center(
                    child: Text(
                      'Settings',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Pill(
                  onTap: () => _go(const ProfileScreen()),
                  child: const Text('Edit'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Avatar(name: name, url: _p['avatar_url'], radius: 48),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              name,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
          Center(
            child: Text(
              needsUsername ? '' : '@$username',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ),
          const SizedBox(height: 16),
          Section(
            children: [
              if (!hasAvatar)
                _tile(
                  Icons.camera_alt,
                  Colors.blue,
                  'Set Profile Photo',
                  _photo,
                ),
              if (!hasAvatar) const Divider(height: 1, indent: 56),
              if (needsUsername)
                _tile(
                  Icons.alternate_email,
                  Colors.orange,
                  'Set Username',
                  () => _go(const ProfileScreen()),
                ),
              if (needsUsername) const Divider(height: 1, indent: 56),
              _tile(
                Icons.person,
                Colors.teal,
                'My Profile',
                () => _go(const ProfileScreen()),
              ),
            ],
          ),
          Section(
            children: [
              _tile(Icons.bookmark, Colors.blue, 'Saved Messages', _saved),
              const Divider(height: 1, indent: 56),
              _tile(Icons.folder, Colors.indigo, 'Chat Folders', () => _go(const FoldersScreen())),
              const Divider(height: 1, indent: 56),
              _tile(Icons.photo_library_outlined, Colors.pink, 'Media Gallery', () => _go(const MediaScreen())),
              const Divider(height: 1, indent: 56),
              _tile(Icons.notifications_outlined, Colors.deepPurple, 'Notifications', () => _go(const NotificationsScreen())),
              const Divider(height: 1, indent: 56),
              _tile(Icons.notifications_active_outlined, Colors.deepPurpleAccent, 'Notification Preferences', () => _go(const NotificationSettingsScreen())),
            ],
          ),
          Section(children: [
            _tile(Icons.lock_outline, Colors.teal, 'Privacy & Security', () => _privacy()),
            const Divider(height: 1, indent: 56),
            _tile(Icons.shield_outlined, Colors.green, 'Safety Centre', () => _safety()),
            const Divider(height: 1, indent: 56),
            _tile(Icons.info_outline, Colors.blueGrey, 'About Teenigram', () => _about()),
          ]),
          Section(
            children: [
              _tile(
                Icons.logout,
                Colors.red,
                'Log Out',
                () => supa.auth.signOut(),
                textColor: Colors.red,
              ),
              _tile(Icons.delete_forever, Colors.red, 'Delete Account', _deleteAccount, textColor: Colors.red),
            ],
          ),
        ],
      ),
    );
  }
}
