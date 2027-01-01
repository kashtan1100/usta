import 'dart:js_interop';

@JS('window.addEventListener')
external void _listen(String type, JSFunction action);

/// Зовёт [action], когда вкладку закрывают.
void onPageClosing(void Function() action) =>
    _listen('pagehide', ((JSAny? _) => action()).toJS);
