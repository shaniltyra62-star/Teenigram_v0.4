import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const kSupabaseUrl = 'https://astqkrhebkiihrtpvqle.supabase.co';
// Publishable keys are designed to ship inside client apps.
const kSupabaseKey = 'sb_publishable_sNOUGD3u7AqqPBXlfsPVFQ_hdZ9XV4v';
const kRedirect = 'io.teenigram.app://login-callback/';

SupabaseClient get supa => Supabase.instance.client;

/// Total unread messages (shown as a badge on the Chats tab).
final unreadTotal = ValueNotifier<int>(0);

String hhmm(String iso) {
  final d = DateTime.parse(iso).toLocal();
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

bool isOnline(String? iso) {
  if (iso == null) return false;
  final d = DateTime.tryParse(iso);
  return d != null && DateTime.now().difference(d.toLocal()).inSeconds < 90;
}

String presenceText(String? iso) {
  if (iso == null) return 'last seen a long time ago';
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return 'last seen recently';
  final diff = DateTime.now().difference(d);
  if (diff.inSeconds < 90) return 'online';
  if (diff.inMinutes < 60) return 'last seen ${diff.inMinutes} min ago';
  if (diff.inHours < 24) return 'last seen today at ${hhmm(iso)}';
  return 'last seen recently';
}

/// Uploads a picked image to a Supabase Storage bucket and returns its public URL.
Future<String> uploadImage(String bucket, XFile f) async {
  final bytes = await f.readAsBytes();
  var ext = f.name.contains('.') ? f.name.split('.').last.toLowerCase() : 'jpg';
  if (ext.length > 5) ext = 'jpg';
  final mime = ext == 'jpg' ? 'jpeg' : ext;
  final path =
      '${supa.auth.currentUser!.id}/${DateTime.now().millisecondsSinceEpoch}.$ext';
  await supa.storage
      .from(bucket)
      .uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: 'image/$mime'),
      );
  return supa.storage.from(bucket).getPublicUrl(path);
}
