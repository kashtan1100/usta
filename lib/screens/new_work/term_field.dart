import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Срок: число и единица, «9 дней» или «3 часа». Единицу выбирают в меню.
class TermField extends StatefulWidget {
  const TermField({
    super.key,
    required this.onChanged,
    required this.inHours,
    this.errorText,
  });

  /// null вместо числа значит «пусто».
  final void Function(int? value, bool inHours) onChanged;
  final bool inHours;
  final String? errorText;

  @override
  State<TermField> createState() => _TermFieldState();
}

class _TermFieldState extends State<TermField> {
  final _controller = TextEditingController();

  int? get _value => int.tryParse(_controller.text);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Слово в форме для введённого числа: «день», «дня», «дней».
  String _unit(bool inHours) =>
      context.t.word(inHours ? 'common.hours' : 'common.days', _value ?? 0);

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      label: context.t('field.term'),
      controller: _controller,
      errorText: widget.errorText,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
      ],
      onChanged: (_) => widget.onChanged(_value, widget.inHours),
      suffix: PopupMenuButton<bool>(
        tooltip: '',
        initialValue: widget.inHours,
        onSelected: (inHours) => widget.onChanged(_value, inHours),
        itemBuilder: (_) => [
          for (final inHours in [false, true])
            PopupMenuItem(
              value: inHours,
              // Свой context: меню остаётся открытым и при смене темы.
              child: Builder(
                builder: (context) =>
                    Text(_unit(inHours), style: context.text.input),
              ),
            ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.control),
          child: Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.sm,
              right: AppSpacing.lg,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xxs,
              children: [
                Text(_unit(widget.inHours), style: context.text.input),
                RotatedBox(
                  quarterTurns: 1,
                  child: AppIcon(
                    AppIcons.next,
                    size: 16,
                    color: context.colors.textSecondary,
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
