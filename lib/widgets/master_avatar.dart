import 'package:flutter/material.dart';

import '../models/master.dart';
import '../ui_kit/ui_kit.dart';

/// Аватар мастера. Цвет зависит от id, поэтому на всех экранах одинаковый.
class MasterAvatar extends StatelessWidget {
  const MasterAvatar(this.master, {super.key, this.size = 52});

  final Master master;
  final double size;

  @override
  Widget build(BuildContext context) {
    const tones = AppAvatarTone.values;
    return AppAvatar(
      name: master.name,
      tone: tones[master.id % tones.length],
      size: size,
    );
  }
}
