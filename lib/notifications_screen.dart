import 'package:flutter/material.dart';
import 'config.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}
class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String,dynamic>> _rows = [];
  bool _loading = true;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try { final r = await supa.from('tg_notifications').select().eq('user_id',supa.auth.currentUser!.id).order('created_at',ascending:false).limit(100); if (mounted) setState(() { _rows=r.cast<Map<String,dynamic>>(); _loading=false; }); }
    catch (_) { if (mounted) setState(() => _loading=false); }
  }
  Future<void> _read(Map<String,dynamic> n) async { try { await supa.from('tg_notifications').update({'read_at':DateTime.now().toUtc().toIso8601String()}).eq('id',n['id']).eq('user_id',supa.auth.currentUser!.id); await _load(); } catch (_) {} }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Notifications'), actions:[IconButton(onPressed:_load,icon:const Icon(Icons.refresh))]), body:_loading?const Center(child:CircularProgressIndicator()):_rows.isEmpty?const Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.notifications_none,size:64,color:Colors.grey),SizedBox(height:12),Text('You are all caught up.')])):ListView.separated(itemCount:_rows.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(c,i){final n=_rows[i]; final unread=n['read_at']==null; return ListTile(leading:CircleAvatar(backgroundColor:unread?Theme.of(context).colorScheme.primaryContainer:null,child:Icon(Icons.notifications_active_outlined,color:unread?Theme.of(context).colorScheme.primary:null)),title:Text('${n['title']??'Teenigram notification'}',style:TextStyle(fontWeight:unread?FontWeight.bold:FontWeight.normal)),subtitle:Text('${n['body']??''}'),trailing:unread?const Icon(Icons.circle,size:9,color:Color(0xFFB44CFF)):null,onTap:()=>_read(n));}));
}
