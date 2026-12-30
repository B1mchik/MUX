import 'package:flutter/material.dart';

class ChatFolder {
  final String id;
  final String name;
  final IconData icon;
  final bool isSystem;
  final bool includeDirect;
  final bool includeGroups;
  final Set<String> chatIds;

  const ChatFolder({
    required this.id,
    required this.name,
    required this.icon,
    this.isSystem = false,
    this.includeDirect = false,
    this.includeGroups = false,
    this.chatIds = const {},
  });

  bool matches(String chatId, {required bool isGroup}) {
    if (chatIds.contains(chatId)) return true;
    if (!isGroup && includeDirect) return true;
    if (isGroup && includeGroups) return true;
    return false;
  }

  static const all = ChatFolder(
    id: 'all',
    name: 'Все',
    icon: Icons.all_inbox_rounded,
    isSystem: true,
    includeDirect: true,
    includeGroups: true,
  );

  static const direct = ChatFolder(
    id: 'direct',
    name: 'Личные',
    icon: Icons.person_outline_rounded,
    isSystem: true,
    includeDirect: true,
  );

  static const groups = ChatFolder(
    id: 'groups',
    name: 'Группы',
    icon: Icons.group_outlined,
    isSystem: true,
    includeGroups: true,
  );
}
