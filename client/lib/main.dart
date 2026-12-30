import 'screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'services/crypto_service.dart';

import 'models/user_info.dart';
import 'screens/login_screen.dart';
import 'services/ws_service.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const MuxApp());
}

class MuxApp extends StatefulWidget {
  const MuxApp({super.key});

  @override
  State<MuxApp> createState() => _MuxAppState();
}

class _MuxAppState extends State<MuxApp> {
  final _ws = WsService();
  final _crypto = CryptoService();
  String? _me;
  List<UserInfo> _initialUsers = const [];

  @override
  void dispose() {
    _ws.dispose();
    _crypto.clear();
    super.dispose();
  }

  Future<void> _logout() async {
    await _ws.disconnect();
    if (!mounted) return;
    setState(() {
      _me = null;
      _initialUsers = const [];
    });
    _crypto.clear();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'mux',
      debugShowCheckedModeBanner: false,
      theme: buildMuxTheme(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        child: _me == null
            ? LoginScreen(
                key: const ValueKey('login'),
                ws: _ws,
                crypto: _crypto,
                onLoggedIn: (username, initialUsers) {
                  setState(() {
                    _me = username;
                    _initialUsers = initialUsers;
                  });
                },
              )
             : HomeScreen(
                key: const ValueKey('home'),
                ws: _ws,
                crypto: _crypto,
                me: _me!,
                initialUsers: _initialUsers,
                onLogout: _logout,
              ),
      ),
    );  

}
}
