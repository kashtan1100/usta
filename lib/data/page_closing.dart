/// Окно браузера закрывают или обновляют. Flutter в браузере об этом молчит,
/// на остальных устройствах хватает `AppLifecycleState.detached`.
library;

export 'page_closing_other.dart'
    if (dart.library.js_interop) 'page_closing_web.dart';
