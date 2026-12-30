import 'package:flutter/material.dart';

import 'models/mux_settings.dart';
import 'models/user_info.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/crypto_service.dart';
import 'services/profile_storage.dart';
import 'services/ws_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = MuxSettings();
  await ProfileStorage.loadSettings(settings);
  runApp(MuxApp(settings: settings));
}

class MuxApp extends StatefulWidget {
  final MuxSettings settings;

  const MuxApp({super.key, required this.settings});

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

  void _onLoggedIn(String username, List<UserInfo> users) {
    setState(() {
      _me = username;
      _initialUsers = users;
    });
  }

  Future<void> _onLogout() async {
    await _ws.disconnect();
    _crypto.clear();
    if (!mounted) return;
    setState(() {
      _me = null;
      _initialUsers = const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settings,
      builder: (context, _) {
        return MaterialApp(
          title: 'mux',
          debugShowCheckedModeBanner: false,
          theme: buildMuxTheme(widget.settings),
          home: _me == null
              ? LoginScreen(
                  ws: _ws,
                  crypto: _crypto,
                  onLoggedIn: _onLoggedIn,
                )
              : HomeScreen(
                  ws: _ws,
                  crypto: _crypto,
                  settings: widget.settings,
                  me: _me!,
                  initialUsers: _initialUsers,
                  onLogout: _onLogout,
                ),
        );
      },
    );
  }
}
