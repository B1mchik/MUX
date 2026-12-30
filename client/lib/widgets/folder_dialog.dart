import 'package:flutter/material.dart';

import '../models/chat_folder.dart';
import '../theme/app_theme.dart';

class FolderDialog extends StatefulWidget {
  final List<String> availableChats;

  const FolderDialog({
    super.key,
    required this.availableChats,
  });

  @override
  State<FolderDialog> createState() => _FolderDialogState();
}

class _FolderDialogState extends State<FolderDialog> {
  static const _icons = <IconData>[
    Icons.folder_outlined,
    Icons.code_rounded,
    Icons.work_outline_rounded,
    Icons.star_outline_rounded,
    Icons.bookmark_outline_rounded,
    Icons.shield_outlined,
  ];

  final _nameCtrl = TextEditingController();
  final _selectedChats = <String>{};
  IconData _selectedIcon = _icons.first;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _create() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    Navigator.of(context).pop(
      ChatFolder(
        id: 'folder_${DateTime.now().microsecondsSinceEpoch}',
        name: name,
        icon: _selectedIcon,
        chatIds: Set<String>.from(_selectedChats),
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
        constraints: const BoxConstraints(maxWidth: 380, maxHeight: 500),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Новая папка',
                style: TextStyle(
                  color: MuxColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameCtrl,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: MuxColors.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Название папки',
                  hintText: 'Работа / Друзья',
                  hintStyle: const TextStyle(color: MuxColors.textMuted),
                  filled: true,
                  fillColor: MuxColors.surfaceElevated,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: MuxColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: MuxColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: MuxColors.accent,
                      width: 1.4,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Иконка',
                style: TextStyle(color: MuxColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final icon in _icons)
                    IconButton(
                      onPressed: () => setState(() => _selectedIcon = icon),
                      style: IconButton.styleFrom(
                        backgroundColor: _selectedIcon == icon
                            ? MuxColors.accent.withValues(alpha: 0.2)
                            : MuxColors.surfaceElevated,
                        foregroundColor: _selectedIcon == icon
                            ? MuxColors.accent
                            : MuxColors.textMuted,
                      ),
                      icon: Icon(icon, size: 20),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Чаты в папке',
                style: TextStyle(color: MuxColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 6),
              if (widget.availableChats.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Пока нет чатов — можно добавить позже',
                    style: TextStyle(color: MuxColors.textMuted, fontSize: 13),
                  ),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final chat in widget.availableChats)
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: _selectedChats.contains(chat),
                          activeColor: MuxColors.accent,
                          checkColor: MuxColors.bg,
                          title: Text(
                            chat,
                            style: const TextStyle(
                              color: MuxColors.textPrimary,
                              fontSize: 14,
                            ),
                          ),
                          onChanged: (checked) {
                            setState(() {
                              if (checked == true) {
                                _selectedChats.add(chat);
                              } else {
                                _selectedChats.remove(chat);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Отмена'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _nameCtrl.text.trim().isEmpty ? null : _create,
                    child: const Text('Создать'),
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
