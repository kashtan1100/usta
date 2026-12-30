import 'package:flutter/material.dart';

import 'app.dart';
import 'data/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // До первого кадра: иначе мелькнул бы выбор роли.
  await session.restore();
  runApp(const UstaApp());
}
