import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';

/// Поле ввода с подписью сверху.
///
/// Ошибка: `errorText`. Комментарий в несколько строк: `maxLines: 3`.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.errorText,
    this.keyboardType,
    this.inputFormatters,
    this.maxLines = 1,
    this.maxLength,
    this.enabled = true,
    this.autofocus = false,
    this.prefix,
    this.suffix,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;

  /// Неизменяемое начало, например «+998 ».
  final String? prefix;

  /// Что-нибудь справа внутри поля, например единицы.
  final Widget? suffix;
  final String? errorText;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;

  /// Длиннее не набрать.
  final int? maxLength;
  final bool enabled;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;

  /// Нажали Enter или «Готово» на клавиатуре.
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: context.text.caption.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            inputFormatters: [
              ...?inputFormatters,
              if (maxLength != null)
                LengthLimitingTextInputFormatter(maxLength),
            ],
            minLines: maxLines,
            maxLines: maxLines,
            autofocus: autofocus,
            autofillHints: autofillHints,
            textCapitalization: textCapitalization,
            textInputAction: textInputAction,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            style: enabled
                ? context.text.input
                : context.text.input.copyWith(
                    color: context.colors.textSecondary,
                  ),
            decoration: _decoration(context, hint: hint, errorText: errorText)
                .copyWith(
                  prefixText: prefix,
                  prefixStyle: context.text.input,
                  suffixIcon: suffix,
                  suffixIconConstraints: const BoxConstraints(
                    minHeight: AppSizes.control,
                  ),
                  // Иначе начало видно, только когда поле нажали.
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
          ),
        ),
      ],
    );
  }
}

/// Поле для суммы: только цифры, разряды отделяются сами, «500 000».
class AppAmountField extends StatefulWidget {
  const AppAmountField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
    this.errorText,
  });

  final String label;

  /// null значит «пусто».
  final int? value;
  final ValueChanged<int?> onChanged;
  final String? hint;
  final String? errorText;

  @override
  State<AppAmountField> createState() => _AppAmountFieldState();
}

class _AppAmountFieldState extends State<AppAmountField> {
  final _controller = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _showValue();
  }

  @override
  void didUpdateWidget(AppAmountField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Значение поменяли снаружи, например сбросили.
    if (widget.value != _parseAmount(_controller.text)) _showValue();
  }

  void _showValue() {
    final value = widget.value;
    _controller.text = value == null ? '' : context.t.number(value);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      label: widget.label,
      hint: widget.hint,
      errorText: widget.errorText,
      controller: _controller,
      keyboardType: TextInputType.number,
      inputFormatters: [_AmountFormatter(context.t.number)],
      onChanged: (text) => widget.onChanged(_parseAmount(text)),
    );
  }
}

final _digit = RegExp(r'\d');

String _onlyDigits(String text) => text.replaceAll(RegExp(r'\D'), '');

int? _parseAmount(String text) => int.tryParse(_onlyDigits(text));

/// Ставит пробелы между тысячами, пока человек печатает.
class _AmountFormatter extends TextInputFormatter {
  _AmountFormatter(this.format);

  static const _maxDigits = 10;

  final String Function(int value) format;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final value = _parseAmount(newValue.text);
    if (value == null) return TextEditingValue.empty;
    if ('$value'.length > _maxDigits) return oldValue;

    return _withSpaces(newValue, format(value));
  }
}

/// [text]: те же цифры, что в [typed], но с пробелами.
/// Курсор остаётся перед теми же цифрами, что и до расстановки пробелов.
TextEditingValue _withSpaces(TextEditingValue typed, String text) {
  final cursor = typed.selection.end;
  var digitsAfter = cursor < 0
      ? 0
      : _digit.allMatches(typed.text.substring(cursor)).length;
  var offset = text.length;
  while (offset > 0 && digitsAfter > 0) {
    offset--;
    if (_digit.hasMatch(text[offset])) digitsAfter--;
  }
  // Перед пробелом, чтобы Backspace стирал цифру, а не пробел.
  while (offset > 0 && !_digit.hasMatch(text[offset - 1])) {
    offset--;
  }
  return TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: offset),
  );
}

/// Выглядит как поле, но не печатается: нажатие открывает или прячет
/// варианты [child] под ним.
class AppSelectField extends StatefulWidget {
  const AppSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.child,
    this.errorText,
  });

  final String label;

  /// Что выбрано, готовой строкой.
  final String value;
  final String? errorText;

  /// Обычно `Wrap` с `AppChip`.
  final Widget child;

  @override
  State<AppSelectField> createState() => _AppSelectFieldState();
}

class _AppSelectFieldState extends State<AppSelectField> {
  bool _open = false;

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          label: '${widget.label}, ${widget.value}',
          onTap: _toggle,
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.xs,
            children: [
              Text(
                widget.label,
                style: context.text.caption.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              InkWell(
                onTap: _toggle,
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: InputDecorator(
                  decoration: _decoration(context, errorText: widget.errorText)
                      .copyWith(
                        suffixIconConstraints: const BoxConstraints(),
                        suffixIcon: Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.lg),
                          child: RotatedBox(
                            quarterTurns: _open ? 3 : 1,
                            child: AppIcon(
                              AppIcons.next,
                              size: 20,
                              color: context.colors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                  child: Text(widget.value, style: context.text.input),
                ),
              ),
            ],
          ),
        ),
        if (_open) widget.child,
      ],
    );
  }
}

/// Номер телефона: «+998» стоит сразу, пробелы расставляются сами.
/// Можно вставить номер целиком, с +998 или без.
class AppPhoneField extends StatelessWidget {
  const AppPhoneField({
    super.key,
    required this.label,
    required this.onChanged,
    this.errorText,
    this.autofocus = false,
    this.onSubmitted,
  });

  final String label;

  /// Только цифры после +998. Полный номер: [phoneLength] цифр.
  final ValueChanged<String> onChanged;
  final String? errorText;
  final bool autofocus;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final format = context.t.localPhone;
    return AppTextField(
      label: label,
      prefix: context.t.phone(''),
      hint: format('901234567'),
      errorText: errorText,
      autofocus: autofocus,
      keyboardType: TextInputType.phone,
      autofillHints: const [AutofillHints.telephoneNumber],
      textInputAction: TextInputAction.done,
      inputFormatters: [_PhoneFormatter(format)],
      onChanged: (text) => onChanged(_onlyDigits(text)),
      onSubmitted: (_) => onSubmitted?.call(),
    );
  }
}

/// Расставляет пробелы в номере, пока человек печатает.
class _PhoneFormatter extends TextInputFormatter {
  _PhoneFormatter(this.format);

  static const _country = '998';

  final String Function(String digits) format;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = _onlyDigits(newValue.text);
    // Номер вставили или набрали вместе с кодом страны.
    if (digits.startsWith(_country) &&
        (digits.length > phoneLength ||
            newValue.text.trimLeft().startsWith('+'))) {
      digits = digits.substring(_country.length);
    }
    if (digits.length > phoneLength) return oldValue;
    return _withSpaces(newValue, format(digits));
  }
}

/// Поле поиска с лупой. [compact]: в шапке рядом с кнопками, 44 и без лупы.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.hint,
    this.controller,
    this.onChanged,
    this.compact = false,
    this.autofocus = false,
  });

  final String hint;
  final bool compact;
  final bool autofocus;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final decoration = _decoration(context, hint: hint);
    return TextField(
      controller: controller,
      onChanged: onChanged,
      autofocus: autofocus,
      textInputAction: TextInputAction.search,
      style: context.text.input,
      decoration: compact
          ? decoration.copyWith(
              isDense: true,
              // 11 + строка 22 + 11 = высота 44.
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 11,
              ),
            )
          : decoration.copyWith(
              contentPadding: const EdgeInsets.fromLTRB(0, 15, 16, 15),
              prefixIcon: const Padding(
                padding: EdgeInsets.only(left: 16, right: 10),
                child: AppIcon(AppIcons.search, size: 22),
              ),
              prefixIconConstraints: const BoxConstraints(),
            ),
    );
  }
}

/// Поле сообщения на белой панели, 48. Растёт вместе с текстом.
/// Enter отправляет, курсор остаётся в поле.
class AppMessageField extends StatelessWidget {
  const AppMessageField({
    super.key,
    required this.hint,
    required this.controller,
    required this.onSubmitted,
    this.onChanged,
    this.maxLength,
  });

  final String hint;
  final TextEditingController controller;
  final VoidCallback onSubmitted;
  final ValueChanged<String>? onChanged;

  /// Длиннее не набрать.
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      minLines: 1,
      maxLines: 4,
      // С типом multiline Enter переносил бы строку.
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.send,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
      onChanged: onChanged,
      onEditingComplete: () {},
      onSubmitted: (_) => onSubmitted(),
      style: context.text.input,
      decoration: _decoration(context, hint: hint).copyWith(
        isDense: true,
        fillColor: context.colors.background,
        // 13 + строка 22 + 13 = высота 48.
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 13,
        ),
      ),
    );
  }
}

/// Выглядит как поле поиска, но это кнопка: открывает экран поиска.
class AppSearchButton extends StatelessWidget {
  const AppSearchButton({super.key, required this.hint, required this.onTap});

  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Row(
              spacing: AppSpacing.md,
              children: [
                const AppIcon(AppIcons.search, size: 22),
                Expanded(
                  child: Text(
                    hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.input.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Общий вид всех полей ввода.
InputDecoration _decoration(
  BuildContext context, {
  String? hint,
  String? errorText,
}) {
  OutlineInputBorder border([Color? color]) => OutlineInputBorder(
    gapPadding: 0,
    borderRadius: BorderRadius.circular(AppRadius.control),
    borderSide: color == null
        ? BorderSide.none
        : BorderSide(color: color, width: 2),
  );

  return InputDecoration(
    hintText: hint,
    hintStyle: context.text.input.copyWith(color: context.colors.textSecondary),
    errorText: errorText,
    errorStyle: context.text.small.copyWith(color: context.colors.danger),
    errorMaxLines: 3,
    filled: true,
    fillColor: context.colors.surface,
    // 15 + строка 22 + 15 = высота 52.
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    enabledBorder: border(),
    disabledBorder: border(),
    focusedBorder: border(context.colors.primary),
    errorBorder: border(context.colors.danger),
    focusedErrorBorder: border(context.colors.danger),
  );
}
