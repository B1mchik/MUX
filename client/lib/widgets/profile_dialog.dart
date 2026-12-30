import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../theme/app_theme.dart';

class ProfileDialog extends StatefulWidget {
  final String username;
  final UserProfile initial;

  const ProfileDialog({
    super.key,
    required this.username,
    required this.initial,
  });

  @override
  State<ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<ProfileDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _statusCtrl;
  late PresenceStatus _presence;
  late Color _avatarColor;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initial.displayName);
    _bioCtrl = TextEditingController(text: widget.initial.bio);
    _statusCtrl = TextEditingController(text: widget.initial.statusText);
    _presence = widget.initial.presence;
    _avatarColor = widget.initial.avatarColor;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    _statusCtrl.dispose();
    super.dispose();
  }

  String get _previewInitial {
    final name = _nameCtrl.text.trim();
    final source = name.isNotEmpty ? name : widget.username;
    return source.isEmpty ? '?' : source[0].toUpperCase();
  }

  Color get _presenceColor {
    return switch (_presence) {
      PresenceStatus.online => MuxColors.success,
      PresenceStatus.dnd => MuxColors.error,
      PresenceStatus.away => MuxColors.warning,
    };
  }

  InputDecoration _decoration(String label, String hint) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: MuxColors.border),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: const TextStyle(color: MuxColors.textMuted),
      filled: true,
      fillColor: MuxColors.surfaceElevated,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: MuxColors.accent, width: 1.4),
      ),
    );
  }

  void _save() {
    Navigator.of(context).pop(
      UserProfile(
        displayName: _nameCtrl.text.trim(),
        bio: _bioCtrl.text.trim(),
        statusText: _statusCtrl.text.trim(),
        presence: _presence,
        avatarColor: _avatarColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: MuxColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: MuxColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: _avatarColor.withValues(alpha: 0.22),
                        child: Text(
                          _previewInitial,
                          style: TextStyle(
                            color: _avatarColor,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: _presenceColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: MuxColors.surface,
                              width: 2.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Мой профиль',
                          style: TextStyle(
                            color: MuxColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '@${widget.username}',
                          style: const TextStyle(
                            color: MuxColors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // Avatar color picker
              const Text(
                'Цвет аватарки',
                style: TextStyle(color: MuxColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final color in UserProfile.avatarPalette)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => setState(() => _avatarColor = color),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: _avatarColor == color
                                ? Border.all(
                                    color: MuxColors.textPrimary,
                                    width: 2.5,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _nameCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: MuxColors.textPrimary),
                decoration: _decoration('Отображаемое имя', widget.username),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _bioCtrl,
                maxLines: 2,
                style: const TextStyle(color: MuxColors.textPrimary),
                decoration: _decoration('О себе', 'пишу мессенджер на C++'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _statusCtrl,
                style: const TextStyle(color: MuxColors.textPrimary),
                decoration: _decoration('Статус', 'в коде / кофе / сплю'),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in const [
                    (PresenceStatus.online, 'в сети', MuxColors.success),
                    (PresenceStatus.away, 'отошёл', MuxColors.warning),
                    (PresenceStatus.dnd, 'не беспокоить', MuxColors.error),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: _presence == entry.$1,
                      onSelected: (_) => setState(() => _presence = entry.$1),
                      backgroundColor: MuxColors.surfaceElevated,
                      selectedColor: entry.$3.withValues(alpha: 0.2),
                      side: BorderSide(
                        color: _presence == entry.$1
                            ? entry.$3.withValues(alpha: 0.6)
                            : MuxColors.border,
                      ),
                      labelStyle: TextStyle(
                        color: _presence == entry.$1
                            ? entry.$3
                            : MuxColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Отмена'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _save,
                    child: const Text('Сохранить'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
