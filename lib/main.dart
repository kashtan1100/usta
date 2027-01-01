import 'package:flutter/material.dart';

import 'app.dart';
import 'data/appearance.dart';
import 'data/catalog.dart';
import 'data/city.dart';
import 'data/language.dart';
import 'data/map_source.dart';
import 'data/places.dart';
import 'data/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // До первого кадра: иначе мелькнула бы другая тема, язык или выбор роли.
  await appearance.restore();
  await session.restore();
  await language.restore(isNew: session.role == null);
  await homeCity.restore();
  await places.restore();
  // Каталог загрузился: значит, сервер отвечает.
  catalog.addListener(loadMapSource);
  runApp(const UstaApp());
}
