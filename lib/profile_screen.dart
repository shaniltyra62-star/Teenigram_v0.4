import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'config.dart';
import 'widgets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TextEditingController();
  final _user = TextEditingController();
  final _bio = TextEditingController();
  String? _avatar;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _snack(String m) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load() async {
    try {
      final p = await supa
          .from('tg_profiles')
          .select()
          .eq('id', supa.auth.currentUser!.id)
          .single();
      _name.text = p['display_name'] ?? '';
      _user.text = p['username'] ?? '';
      _bio.text = p['bio'] ?? '';
      _avatar = p['avatar_url'];
      if (mounted) setState(() {});
    } catch (e) {
      _snack('Could not load profile: $e');
    }
  }

  Future<void> _pickAvatar() async {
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
      setState(() => _avatar = url);
    } catch (e) {
      _snack('Could not update picture: $e');
    }
  }

  Future<void> _save() async {
    try {
      await supa
          .from('tg_profiles')
          .update({
            'display_name': _name.text.trim(),
            'username': _user.text.trim().toLowerCase(),
            'bio': _bio.text.trim(),
          })
          .eq('id', supa.auth.currentUser!.id);
      _snack('Profile saved');
    } catch (e) {
      _snack('Could not save (that username may be taken).');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: GestureDetector(
              onTap: _pickAvatar,
              child: Stack(
                children: [
                  Avatar(name: _name.text, url: _avatar, radius: 48),
                  const Positioned(
                    right: 0,
                    bottom: 0,
                    child: CircleAvatar(
                      radius: 14,
                      child: Icon(Icons.camera_alt, size: 16),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _user,
            decoration: const InputDecoration(
              labelText: 'Username',
              prefixText: '@',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bio,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Bio',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Save')),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await supa.auth.signOut();
              if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
            },
            child: const Text('Log out'),
          ),
        ],
      ),
    );
  }
}
