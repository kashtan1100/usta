import 'package:flutter/material.dart';

import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';
import 'app_content.dart';
import 'app_message.dart';
import 'app_section.dart';

/// Панель, которая выезжает снизу: короткая форма или выбор, ради которых
/// незачем открывать экран. Клавиатура её не закрывает.
///
/// Закрыть с ответом: `Navigator.of(context).pop(value)`. null: передумали.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: AppWidth.form),
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: AppContent(
        child: AppSection(
          title: title,
          child: Builder(builder: builder),
        ),
      ),
    ),
  ),
);

/// Форма в панели снизу, которая сама отправляет и закрывается с готовым
/// сообщением: `Navigator.of(context).pop(message)`. Его и показываем, уже на
/// экране под ней. true: форму отправили, а не просто закрыли.
///
/// [buttonRows]: сколько строк кнопок внизу этого экрана, см. [showAppMessage].
Future<bool> showAppFormSheet(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  int buttonRows = 1,
}) async {
  // Панель закроется, а сообщение должно остаться на экране под ней.
  final screen = Navigator.of(context).context;
  final message = await showAppSheet<String>(
    context,
    title: title,
    builder: builder,
  );
  if (message == null) return false;
  if (screen.mounted) {
    showAppMessage(screen, message, buttonRows: buttonRows);
  }
  return true;
}
