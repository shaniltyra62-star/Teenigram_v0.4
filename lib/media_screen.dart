import 'package:flutter/material.dart';
import 'config.dart';

class MediaScreen extends StatefulWidget {
  const MediaScreen({super.key});
  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String _tab = 'Photos';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supa
          .from('tg_messages')
          .select('id,body,image_url,file_url,file_name,created_at,conversation_id')
          .or('image_url.not.is.null,file_url.not.is.null')
          .order('created_at', ascending: false)
          .limit(100);
      if (mounted) setState(() => _rows = rows.cast<Map<String, dynamic>>());
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows.where((r) {
      final photo = (r['image_url'] ?? '').toString().isNotEmpty;
      final file = (r['file_url'] ?? '').toString().isNotEmpty;
      return _tab == 'All' || (_tab == 'Photos' && photo) || (_tab == 'Files' && file);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Media gallery'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                for (final tab in ['Photos', 'Videos', 'Files', 'Links', 'All'])
                  Expanded(
                    child: TextButton(
                      onPressed: () => setState(() => _tab = tab),
                      child: Text(
                        tab,
                        style: TextStyle(fontWeight: _tab == tab ? FontWeight.bold : FontWeight.normal),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : (_tab == 'Videos' || _tab == 'Links')
                    ? Center(child: Text('No $_tab shared yet.'))
                    : rows.isEmpty
                        ? const Center(child: Text('No shared media yet'))
                        : GridView.builder(
                            padding: const EdgeInsets.all(8),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 5,
                              mainAxisSpacing: 5,
                            ),
                            itemCount: rows.length,
                            itemBuilder: (context, index) {
                              final row = rows[index];
                              final image = (row['image_url'] ?? '').toString();
                              if (image.isNotEmpty) {
                                return ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.network(
                                    image,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const ColoredBox(
                                      color: Colors.black12,
                                      child: Icon(Icons.broken_image),
                                    ),
                                  ),
                                );
                              }
                              return Container(
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.insert_drive_file_outlined, size: 34),
                                    Padding(
                                      padding: const EdgeInsets.all(5),
                                      child: Text(
                                        '${row['file_name'] ?? 'File'}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
