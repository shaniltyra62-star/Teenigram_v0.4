import 'dart:async';
import 'package:flutter/material.dart';
import 'config.dart';
import 'contacts_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'explore_screen.dart';
import 'calls_screen.dart';

class Shell extends StatefulWidget { const Shell({super.key}); @override State<Shell> createState()=>_ShellState(); }
class _ShellState extends State<Shell>{ int _tab=0; Timer? _timer;
@override void initState(){super.initState();_touch();_timer=Timer.periodic(const Duration(seconds:45),(_)=>_touch());}
@override void dispose(){_timer?.cancel();super.dispose();}
Future<void> _touch() async {try{await supa.rpc('tg_touch');}catch(_){}}
@override Widget build(BuildContext context)=>Scaffold(body:IndexedStack(index:_tab,children:const [HomeScreen(),ContactsScreen(),ExploreScreen(),CallsScreen(),SettingsScreen()]),bottomNavigationBar:NavigationBar(selectedIndex:_tab,onDestinationSelected:(i)=>setState(()=>_tab=i),destinations:[
NavigationDestination(icon:ValueListenableBuilder<int>(valueListenable:unreadTotal,builder:(_,n,__)=>Badge(isLabelVisible:n>0,label:Text(n>99?'99+':'$n'),child:const Icon(Icons.chat_bubble_outline))),selectedIcon:const Icon(Icons.chat_bubble),label:'Chats'),
const NavigationDestination(icon:Icon(Icons.people_outline),selectedIcon:Icon(Icons.people),label:'Contacts'),
const NavigationDestination(icon:Icon(Icons.explore_outlined),selectedIcon:Icon(Icons.explore),label:'Explore'),
const NavigationDestination(icon:Icon(Icons.call_outlined),selectedIcon:Icon(Icons.call),label:'Calls'),
const NavigationDestination(icon:Icon(Icons.settings_outlined),selectedIcon:Icon(Icons.settings),label:'Settings'),
]));}
