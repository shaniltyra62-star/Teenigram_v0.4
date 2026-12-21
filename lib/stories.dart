import 'dart:async';

import 'package:flutter/material.dart';

import 'config.dart';
import 'widgets.dart';

class StoryViewer extends StatefulWidget {
  final String name;
  final String? avatar;
  final List<Map<String, dynamic>> stories;
  final bool mine;
  const StoryViewer({
    super.key,
    required this.name,
    this.avatar,
    required this.stories,
    required this.mine,
  });
  @override
  State<StoryViewer> createState() => _StoryViewerState();
}

class _StoryViewerState extends State<StoryViewer> {
  int _i = 0;
  double _p = 0;
  Timer? _t;
  int? _viewCount;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Map<String, dynamic> get _s => widget.stories[_i];

  Future<void> _afterShow() async {
    try {
      if (widget.mine) {
        final v = await supa
            .from('tg_story_views')
            .select('viewer_id')
            .eq('story_id', _s['id']);
        if (mounted) setState(() => _viewCount = v.length);
      } else {
        await supa.from('tg_story_views').upsert({
          'story_id': _s['id'],
          'viewer_id': supa.auth.currentUser!.id,
        }, ignoreDuplicates: true);
      }
    } catch (_) {}
  }

  void _start() {
    _p = 0;
    _viewCount = null;
    _t?.cancel();
    _t = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted) return;
      setState(() => _p += 0.01);
      if (_p >= 1) _next();
    });
    _afterShow();
  }

  void _next() {
    if (_i < widget.stories.length - 1) {
      setState(() => _i++);
      _start();
    } else {
      _t?.cancel();
      if (mounted) Navigator.pop(context);
    }
  }

  void _prev() {
    if (_i > 0) setState(() => _i--);
    _start();
  }

  Future<void> _delete() async {
    _t?.cancel();
    await supa.from('tg_stories').delete().eq('id', _s['id']);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTapUp: (d) => d.localPosition.dx < w / 3 ? _prev() : _next(),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.network(
                _s['image_url'],
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Center(
                  child: Icon(Icons.broken_image, color: Colors.white),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: Row(
                      children: [
                        for (var i = 0; i < widget.stories.length; i++)
                          Expanded(
                            child: Container(
                              height: 3,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              child: LinearProgressIndicator(
                                value: i < _i
                                    ? 1
                                    : (i == _i ? _p.clamp(0, 1) : 0),
                                backgroundColor: Colors.white24,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  ListTile(
                    leading: Avatar(
                      name: widget.name,
                      url: widget.avatar,
                      radius: 18,
                    ),
                    title: Text(
                      widget.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      hhmm(_s['created_at']),
                      style: const TextStyle(color: Colors.white70),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.mine)
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.white,
                            ),
                            onPressed: _delete,
                          ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (widget.mine && _viewCount != null)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'Seen by $_viewCount',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
