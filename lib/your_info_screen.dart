import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'config.dart';
import 'widgets.dart';

class YourInfoScreen extends StatefulWidget {
  final VoidCallback onDone;
  const YourInfoScreen({super.key, required this.onDone});
  @override
  State<YourInfoScreen> createState() => _YourInfoScreenState();
}

class _YourInfoScreenState extends State<YourInfoScreen> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  XFile? _photo;
  bool _busy = false;

  Future<void> _pick() async {
    final f = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 800,
    );
    if (f != null) setState(() => _photo = f);
  }

  Future<void> _continue() async {
    final name = '${_first.text.trim()} ${_last.text.trim()}'.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please enter your name.')));
      return;
    }
    setState(() => _busy = true);
    try {
      final update = <String, dynamic>{'display_name': name, 'onboarded': true};
      if (_photo != null)
        update['avatar_url'] = await uploadImage('tg-avatars', _photo!);
      await supa
          .from('tg_profiles')
          .update(update)
          .eq('id', supa.auth.currentUser!.id);
      widget.onDone();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: TextButton(
          onPressed: () => supa.auth.signOut(),
          child: const Text('Cancel'),
        ),
        leadingWidth: 80,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              GestureDetector(
                onTap: _pick,
                child: CircleAvatar(
                  radius: 48,
                  backgroundColor: cs.primary.withOpacity(0.12),
                  backgroundImage: _photo == null
                      ? null
                      : NetworkImage(_photo!.path),
                  child: _photo == null
                      ? Icon(Icons.camera_alt, size: 36, color: cs.primary)
                      : null,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Your Info',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text('Enter your name and add a profile photo.'),
              const SizedBox(height: 20),
              Section(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: _first,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        hintText: 'First name',
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: _last,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        hintText: 'Last name (optional)',
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _busy ? null : _continue,
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Continue'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
