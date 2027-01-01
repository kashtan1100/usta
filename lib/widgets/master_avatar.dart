import 'package:flutter/material.dart';

import '../data/photos.dart';
import '../models/avatar.dart';
import '../models/chat.dart';
import '../models/master.dart';
import '../ui_kit/ui_kit.dart';

/// Аватар мастера или клиента: фото, готовая картинка или буква имени.
/// Цвет под буквой зависит от id, поэтому на всех экранах одинаковый.
class MasterAvatar extends StatelessWidget {
  MasterAvatar(Master master, {super.key, this.size = 52})
    : id = master.id,
      name = master.name,
      avatar = master.avatar;

  /// Собеседник или вторая сторона записи: `ChatPeer.booking(booking)`.
  /// [name] отдельно: вместо пустого имени экран показывает «Клиент».
  MasterAvatar.peer(
    ChatPeer peer, {
    super.key,
    required this.name,
    this.size = 52,
  }) : id = peer.id,
       avatar = peer.avatar;

  const MasterAvatar.person({
    super.key,
    this.id = 0,
    required this.name,
    required this.avatar,
    this.size = 52,
  });

  final int id;
  final String name;
  final Avatar? avatar;
  final double size;

  @override
  Widget build(BuildContext context) {
    const tones = AppAvatarTone.values;
    final file = avatar?.file;
    return AppAvatar(
      name: name,
      tone: tones[id % tones.length],
      size: size,
      picture: avatar?.preset?.name,
      photo: file == null ? null : photoImage(file, isLarge: size > 80),
    );
  }
}
