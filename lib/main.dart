import 'package:flutter/material.dart';

import 'app.dart';
import 'data/places.dart';
import 'data/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // До первого кадра: иначе мелькнул бы выбор роли.
  await session.restore();
  await places.restore();
  runApp(const UstaApp());
}
