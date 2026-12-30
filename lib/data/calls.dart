import 'package:flutter/foundation.dart';

import '../models/master.dart';
import 'chats.dart';

/// ТЕСТОВАЯ ЗАГЛУШКА вместо голосовой связи: никому не звонит, звук
/// не передаёт и микрофон не включает. Считает, что мастер ответил сразу.
///
/// Настоящий звонок и разрешение на микрофон подключать здесь: экраны знают
/// только [calls].
// TODO: подключить сервис голосовой связи, когда появится сервер.
final calls = Calls();

class Calls extends ChangeNotifier {
  Master? _master;
  Duration _elapsed = Duration.zero;
  bool _microphone = true;
  bool _speaker = false;

  /// С кем говорим. null, если звонка нет. Звонок бывает только один.
  Master? get master => _master;
  Duration get elapsed => _elapsed;
  bool get microphone => _microphone;
  bool get speaker => _speaker;

  void start(Master master) {
    _master = master;
    _elapsed = Duration.zero;
    _microphone = true;
    _speaker = false;
    notifyListeners();
  }

  /// Прошла секунда. Таймер живёт на экране звонка и гаснет вместе с ним.
  void tick() {
    _elapsed += const Duration(seconds: 1);
    notifyListeners();
  }

  void toggleMicrophone() {
    _microphone = !_microphone;
    notifyListeners();
  }

  void toggleSpeaker() {
    _speaker = !_speaker;
    notifyListeners();
  }

  /// Завершает звонок и отмечает его в переписке с мастером.
  void end() {
    final master = _master;
    if (master == null) return;
    _master = null;
    notifyListeners();
    chats.addCall(chats.withMaster(master), _elapsed);
  }
}
