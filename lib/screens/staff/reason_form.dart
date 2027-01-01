import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Открывает форму [ReasonForm] в панели снизу и показывает, чем кончилось.
/// true: получилось.
Future<bool> showReasonForm(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) async {
  // Панель закроется, а сообщение должно остаться на экране под ней.
  final screen = Navigator.of(context).context;
  final message = await showAppSheet<String>(
    context,
    title: title,
    builder: builder,
  );
  if (message != null && screen.mounted) showAppMessage(screen, message);
  return message != null;
}

/// Вопрос перед опасным действием: что произойдёт, простыми словами.
typedef ReasonConfirm = ({String title, String text});

/// Любое изменение в панели: что меняем ([children]), причина и кнопка.
/// Одна на все действия, своих форм не заводить.
///
/// Отказ сервера оставляет форму открытой: причину второй раз не набирать.
class ReasonForm extends StatefulWidget {
  const ReasonForm({
    super.key,
    this.about,
    this.children = const [],
    this.reasonLabel,
    this.reasonHint,
    required this.button,
    this.isDanger = false,
    this.check,
    this.confirm,
    required this.send,
    this.onRefused,
    this.errorText,
  });

  /// Что произойдёт, одним-двумя предложениями.
  final String? about;
  final List<Widget> children;

  /// null: «Причина».
  final String? reasonLabel;

  /// Кто её прочитает. null: останется в журнале.
  final String? reasonHint;
  final String button;
  final bool isDanger;

  /// Всё ли заполнено. Ошибки под своими полями показывает тот, кто дал
  /// [children].
  final bool Function()? check;

  /// О чём переспросить. null: не переспрашивать.
  final ReasonConfirm Function()? confirm;

  /// Отправляет и возвращает, что сказать человеку.
  final Future<String> Function(String reason) send;

  /// Сервер отказал: пора обновить числа в форме. Сама она ничего повторно
  /// не отправляет.
  final Future<void> Function(ApiException error)? onRefused;

  /// Свои слова для отказа. null в ответ: обычный текст ошибки.
  final String? Function(ApiException error)? errorText;

  /// Короче этого сервер не примет.
  static const minLength = 3;
  static const maxLength = 500;

  @override
  State<ReasonForm> createState() => _ReasonFormState();
}

class _ReasonFormState extends State<ReasonForm> {
  final _reason = TextEditingController();
  bool _sending = false;
  bool _showError = false;
  String? _error;

  String get _text => _reason.text.trim();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending) return;
    final isReady = widget.check?.call() ?? true;
    final hasReason = _text.length >= ReasonForm.minLength;
    setState(() {
      _showError = !hasReason;
      _error = null;
    });
    if (!isReady || !hasReason) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final t = context.t;
    final navigator = Navigator.of(context);
    if (widget.confirm?.call() case final confirm?) {
      final isSure = await showAppConfirm(
        context,
        title: confirm.title,
        text: confirm.text,
        confirmLabel: widget.button,
        cancelLabel: t('common.cancel'),
        isDanger: widget.isDanger,
      );
      if (!isSure || !mounted) return;
    }
    setState(() => _sending = true);
    String? message;
    String? error;
    try {
      message = await widget.send(_text);
    } on ApiException catch (failure) {
      error = widget.errorText?.call(failure) ?? t.error(failure);
      await widget.onRefused?.call(failure);
    } catch (_) {
      error = t('error.server');
    }
    if (!mounted) return;
    if (message != null) {
      navigator.pop(message);
    } else {
      setState(() {
        _sending = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        if (widget.about case final about?)
          Text(about, style: context.text.body),
        ...widget.children,
        AppTextField(
          label: widget.reasonLabel ?? t('staff.reason'),
          hint: widget.reasonHint ?? t('staff.reasonHint'),
          controller: _reason,
          maxLines: 2,
          maxLength: ReasonForm.maxLength,
          textCapitalization: TextCapitalization.sentences,
          errorText: _showError ? t('error.reasonRequired') : null,
          onChanged: (_) {
            if (_showError) setState(() => _showError = false);
          },
        ),
        if (_error case final error?) AppErrorText(error),
        AppButton(
          label: widget.button,
          kind: widget.isDanger ? AppButtonKind.danger : AppButtonKind.primary,
          loading: _sending,
          onPressed: _submit,
        ),
      ],
    );
  }
}
