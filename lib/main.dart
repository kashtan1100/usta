import 'package:flutter/material.dart';

import 'app.dart';
import 'data/appearance.dart';
import 'data/places.dart';
import 'data/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // До первого кадра: иначе мелькнула бы другая тема или выбор роли.
  await appearance.restore();
  await session.restore();
  await places.restore();
  runApp(const UstaApp());
}
