import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Окно «Поделиться» устройства. Тесты подменяют.
Future<ShareResult> Function(ShareParams params) shareWith =
    SharePlus.instance.share;

/// Делится текстом через окно устройства. true: такого окна нет, и текст
/// теперь в буфере обмена.
///
/// Ссылки пока нет: у приложения ещё нет адреса в интернете. [from]: где
/// стоит кнопка, на iPad окно открывается у неё.
Future<bool> shareText(String text, {Rect? from}) async {
  try {
    await shareWith(
      ShareParams(
        text: text,
        sharePositionOrigin: from,
        // Вместо окна открылась бы почта: скопировать полезнее.
        mailToFallbackEnabled: false,
      ),
    );
    return false;
  } on Object {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  }
}
