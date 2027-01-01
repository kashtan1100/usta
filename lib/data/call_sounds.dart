import 'package:audioplayers/audioplayers.dart';

/// Гудок и мелодия. Тесты подменяют.
CallSounds callSounds = CallSounds();

/// Звуки собраны программой `tool/call_sounds.py`, чужих записей здесь нет.
///
/// Браузер не даёт звучать странице, на которую ещё ни разу не нажали:
/// вызов тогда видно, но не слышно. Поэтому ошибки звонку не мешают.
class CallSounds {
  AudioPlayer? _player;

  /// Какой звук просили последним: пока включался, могли уже ответить.
  int _request = 0;

  /// Мелодия: звонят мне.
  Future<void> ring() =>
      _play('sounds/ringtone.wav', AndroidUsageType.notificationRingtone);

  /// Гудок: звоню я.
  Future<void> ringback() => _play(
    'sounds/ringback.wav',
    AndroidUsageType.voiceCommunicationSignalling,
  );

  /// Тишина.
  Future<void> stop() async {
    _request++;
    final player = _player;
    _player = null;
    try {
      await player?.dispose();
    } on Object {
      // Звук и не начинался.
    }
  }

  /// Играет по кругу, пока не позовут [stop].
  Future<void> _play(String asset, AndroidUsageType usage) async {
    await stop();
    final request = ++_request;
    try {
      final player = _player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setAudioContext(
        AudioContext(android: AudioContextAndroid(usageType: usage)),
      );
      if (request == _request) await player.play(AssetSource(asset));
    } on Object {
      // Без звука, но вызов на экране.
    }
  }
}
