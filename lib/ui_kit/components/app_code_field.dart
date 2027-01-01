import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';

/// Код из СМС: по клетке на цифру.
///
/// Внутри одно невидимое поле поверх клеток. Поэтому сами работают переход
/// к следующей цифре, удаление назад, вставка кода и подсказка из СМС.
class AppCodeField extends StatefulWidget {
  const AppCodeField({
    super.key,
    required this.label,
    required this.controller,
    this.length = 4,
    this.errorText,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
  });

  /// Читает экранный диктор.
  final String label;
  final TextEditingController controller;
  final int length;
  final String? errorText;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;

  @override
  State<AppCodeField> createState() => _AppCodeFieldState();
}

class _AppCodeFieldState extends State<AppCodeField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_cursorToEnd);
  }

  @override
  void didUpdateWidget(AppCodeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_cursorToEnd);
    widget.controller.addListener(_cursorToEnd);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_cursorToEnd);
    _focus.dispose();
    super.dispose();
  }

  /// Куда бы ни нажали, ввод и удаление идут с конца.
  void _cursorToEnd() {
    final TextEditingValue(:text, :selection) = widget.controller.value;
    if (selection.isCollapsed && selection.baseOffset != text.length) {
      widget.controller.selection = TextSelection.collapsed(
        offset: text.length,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final errorText = widget.errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: ListenableBuilder(
                  listenable: Listenable.merge([widget.controller, _focus]),
                  builder: (context, _) => _cells(widget.controller.text),
                ),
              ),
            ),
            Semantics(label: widget.label, child: _input()),
          ],
        ),
        if (errorText != null)
          Semantics(
            liveRegion: true,
            child: Text(
              errorText,
              style: context.text.small.copyWith(color: context.colors.danger),
            ),
          ),
      ],
    );
  }

  Widget _cells(String code) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.md,
    children: [
      for (var i = 0; i < widget.length; i++)
        Expanded(
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                width: 2,
                color: widget.errorText != null
                    ? context.colors.danger
                    : i < code.length
                    ? context.colors.primary
                    : context.colors.surface,
              ),
            ),
            child: i < code.length
                ? Text(code[i], style: _digitStyle)
                : i == code.length && _focus.hasFocus
                // Курсор: сюда встанет следующая цифра.
                ? Container(width: 2, height: 28, color: context.colors.primary)
                : null,
          ),
        ),
    ],
  );

  TextStyle get _digitStyle =>
      context.text.display.copyWith(fontWeight: FontWeight.w700);

  Widget _input() => TextSelectionTheme(
    data: const TextSelectionThemeData(
      selectionColor: Colors.transparent,
      selectionHandleColor: Colors.transparent,
    ),
    child: TextField(
      controller: widget.controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      autofillHints: const [AutofillHints.oneTimeCode],
      inputFormatters: [_CodeFormatter(widget.length)],
      onChanged: widget.onChanged,
      // Своё действие, чтобы поле не теряло курсор после неверного кода.
      onEditingComplete: () => widget.onSubmitted?.call(),
      showCursor: false,
      style: _digitStyle.copyWith(color: Colors.transparent),
      decoration: const InputDecoration(
        border: InputBorder.none,
        // 19 + строка 34 + 19 = высота 72.
        contentPadding: EdgeInsets.symmetric(vertical: 19),
      ),
    ),
  );
}

/// Оставляет только цифры, не больше длины кода.
class _CodeFormatter extends TextInputFormatter {
  _CodeFormatter(this.length);

  final int length;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var code = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (code.length > length) {
      // Поверх набранного вставили код целиком: берём его, а не остатки.
      if (code.length - oldValue.text.length != length) return oldValue;
      code = code.substring(code.length - length);
    }
    return TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
  }
}
