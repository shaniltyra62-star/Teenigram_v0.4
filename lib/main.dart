import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'auth_screens.dart';
import 'your_info_screen.dart';
import 'shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: kSupabaseUrl, anonKey: kSupabaseKey);
  runApp(const TeenigramApp());
}

ThemeData _theme(Brightness b) {
  final cs = ColorScheme.fromSeed(
    seedColor: const Color(0xFF8B35F4),
    brightness: b,
  );
  final dark = b == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: dark ? const Color(0xFF080611) : const Color(0xFFF2F2F7),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF080611) : const Color(0xFFF2F2F7),
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF17102B) : Colors.white,
      indicatorColor: cs.primary.withOpacity(0.15),
    ),
  );
}

class TeenigramApp extends StatelessWidget {
  const TeenigramApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Teenigram',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.dark),
      darkTheme: _theme(Brightness.dark),
      themeMode: ThemeMode.dark,
      home: const Gate(),
    );
  }
}

/// Decides what to show: welcome/login, the "Your Info" step, or the app.
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  StreamSubscription? _sub;
  Session? _session;
  bool? _onboarded;
  String? _error;

  @override
  void initState() {
    super.initState();
    _session = supa.auth.currentSession;
    _check();
    _sub = supa.auth.onAuthStateChange.listen((e) {
      final prev = _session?.user.id;
      _session = e.session;
      if (_session?.user.id != prev) {
        if (_session != null && mounted) {
          Navigator.of(context).popUntil((r) => r.isFirst);
        }
        _check();
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (_session == null) {
      if (mounted) setState(() => _onboarded = null);
      return;
    }
    if (mounted) {
      setState(() {
        _error = null;
        _onboarded = null;
      });
    }
    try {
      await supa.rpc('tg_ensure_profile');
      final p = await supa
          .from('tg_profiles')
          .select('onboarded')
          .eq('id', _session!.user.id)
          .maybeSingle();
      if (mounted) setState(() => _onboarded = p?['onboarded'] == true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_session == null) return const WelcomeScreen();
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Could not load your account.\nDid you run schema.sql in Supabase?',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: _check, child: const Text('Try again')),
                TextButton(
                  onPressed: () => supa.auth.signOut(),
                  child: const Text('Log out'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_onboarded == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_onboarded == false) {
      return YourInfoScreen(onDone: () => setState(() => _onboarded = true));
    }
    return const Shell();
  }
}
