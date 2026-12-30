import 'dart:async';

import 'package:flutter/material.dart';

import '../models/user_info.dart';
import '../services/ws_service.dart';
import '../theme/app_theme.dart';
import '../services/crypto_service.dart';


class LoginScreen extends StatefulWidget {
  final WsService ws;
  final void Function(String username, List<UserInfo> initialUsers) onLoggedIn;
  final CryptoService crypto;

  const LoginScreen({
    super.key,
    required this.ws,
    required this.onLoggedIn,
    required this.crypto
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _nickCtrl = TextEditingController();
  final _urlCtrl = TextEditingController(text: 'ws://127.0.0.1:8080');

  late final AnimationController _animCtrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  StreamSubscription<List<UserInfo>>? _usersSub;
  StreamSubscription<String>? _errorsSub;

  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();

    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _fade = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(_fade);
    _animCtrl.forward();

    // Server replies with {"type":"users",...} on accepted register
    _usersSub = widget.ws.users.listen((list) {
      if (!_loading || !mounted) return;
      final nick = _nickCtrl.text.trim();
      setState(() => _loading = false);
      widget.onLoggedIn(nick, list);
    });

    // Server replies with {"type":"error","reason":"username taken"} on reject
    _errorsSub = widget.ws.errors.listen((reason) {
      if (!_loading || !mounted) return;
      setState(() {
        _error = reason;
        _loading = false;
      });
      widget.ws.disconnect();
    });
  }

  @override
  void dispose() {
    _usersSub?.cancel();
    _errorsSub?.cancel();
    _nickCtrl.dispose();
    _urlCtrl.dispose();
    _animCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;

    final nick = _nickCtrl.text.trim();
    final url = _urlCtrl.text.trim();

    if (nick.isEmpty) {
      setState(() => _error = 'Введи ник');
      return;
    }
    if (!url.startsWith('ws://') && !url.startsWith('wss://')) {
      setState(() => _error = 'Адрес должен начинаться с ws:// или wss://');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final pubkey = widget.crypto.generateKeyPair();
      await widget.ws.connect(url, nick, pubkey: pubkey);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось подключиться: $e';
        _loading = false;
      });
    }
  }

  InputDecoration _fieldDecoration({
    required String label,
    required String hint,
    required IconData icon,
  }) {
    final baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: MuxColors.border),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: const TextStyle(color: MuxColors.textMuted),
      prefixIcon: Icon(icon, color: MuxColors.textMuted, size: 20),
      filled: true,
      fillColor: MuxColors.surfaceElevated,
      border: baseBorder,
      enabledBorder: baseBorder,
      focusedBorder: baseBorder.copyWith(
        borderSide: const BorderSide(color: MuxColors.accent, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: FadeTransition(
            opacity: _fade,
            child: SlideTransition(
              position: _slide,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: MuxColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: MuxColors.border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Text(
                            'mux',
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.8,
                              color: MuxColors.textPrimary,
                            ),
                          ),
                          SizedBox(width: 10),
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: MuxColors.accent,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'private encrypted relay',
                        style: TextStyle(
                          fontSize: 13,
                          color: MuxColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 28),
                      TextField(
                        controller: _nickCtrl,
                        autofocus: true,
                        enabled: !_loading,
                        textInputAction: TextInputAction.next,
                        style: const TextStyle(color: MuxColors.textPrimary),
                        decoration: _fieldDecoration(
                          label: 'Ник',
                          hint: 'alice',
                          icon: Icons.alternate_email_rounded,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _urlCtrl,
                        enabled: !_loading,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        style: const TextStyle(color: MuxColors.textPrimary),
                        decoration: _fieldDecoration(
                          label: 'Сервер',
                          hint: 'ws://127.0.0.1:8080',
                          icon: Icons.dns_outlined,
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: MuxColors.error.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: MuxColors.error.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: MuxColors.error,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: _loading ? null : _submit,
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: MuxColors.bg,
                                  ),
                                )
                              : const Text(
                                  'Войти',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
