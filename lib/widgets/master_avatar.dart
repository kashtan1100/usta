import 'package:flutter/material.dart';

import '../models/master.dart';
import '../ui_kit/ui_kit.dart';

/// Аватар мастера. Цвет зависит от id, поэтому на всех экранах одинаковый.
class MasterAvatar extends StatelessWidget {
  MasterAvatar(Master master, {super.key, this.size = 52})
    : id = master.id,
      name = master.name;

  /// Если под рукой только имя и номер: в записи.
  const MasterAvatar.person({
    super.key,
    required this.id,
    required this.name,
    this.size = 52,
  });

  final int id;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    const tones = AppAvatarTone.values;
    return AppAvatar(name: name, tone: tones[id % tones.length], size: size);
  }
}
