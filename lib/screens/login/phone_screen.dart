import 'package:flutter/material.dart';

import '../../data/auth.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import 'code_screen.dart';

/// Вход мастера: номер телефона, дальше код из СМС.
class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key});

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  String _phone = '';
  bool _showError = false;
  bool _sending = false;

  Future<void> _getCode() async {
    if (_sending) return;
    if (_phone.length < phoneLength) {
      setState(() => _showError = true);
      return;
    }
    setState(() => _sending = true);
    await Auth.sendCode(_phone);
    if (!mounted) return;
    setState(() => _sending = false);
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => CodeScreen(phone: _phone)));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    // Ссылка в переводе отмечена как <link>...</link>.
    final terms = t('login.terms').split(RegExp('</?link>'));

    return AppPage(
      title: t('login.title'),
      gap: 24,
      bottom: AppButton(
        label: t('login.getCode'),
        loading: _sending,
        onPressed: _getCode,
      ),
      children: [
        Text(t('login.hint'), style: AppText.lead),
        AppPhoneField(
          label: t('field.phone'),
          autofocus: true,
          errorText: _showError ? t('login.phoneError') : null,
          onChanged: (phone) => setState(() {
            _phone = phone;
            _showError = false;
          }),
          onSubmitted: _getCode,
        ),
        Text.rich(
          TextSpan(
            children: [
              for (final (index, part) in terms.indexed)
                TextSpan(
                  text: part,
                  // TODO: открывать условия сервиса (макета нет).
                  style: index == 1
                      ? AppText.captionStrong.copyWith(color: AppColors.primary)
                      : null,
                ),
            ],
          ),
          style: AppText.caption,
        ),
      ],
    );
  }
}
