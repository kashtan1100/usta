import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/auth.dart';
import '../../data/session.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/user_role.dart';
import '../../ui_kit/ui_kit.dart';
import '../master_form/master_form_screen.dart';

/// Код из СМС. Проверяется сам, как только введены все цифры.
class CodeScreen extends StatefulWidget {
  const CodeScreen({super.key, required this.phone});

  /// 9 цифр после +998.
  final String phone;

  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> {
  static const _length = 4;

  final _code = TextEditingController();
  Timer? _timer;
  Duration _wait = Auth.resendDelay;
  bool _checking = false;
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _wait = Auth.resendDelay;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      // tick считает и секунды, пропущенные, пока приложение было свёрнуто.
      final left = Auth.resendDelay - Duration(seconds: timer.tick);
      setState(() => _wait = left.isNegative ? Duration.zero : left);
      if (_wait == Duration.zero) timer.cancel();
    });
  }

  void _resend() {
    Auth.sendCode(widget.phone);
    _code.clear();
    setState(() {
      _wrong = false;
      _startTimer();
    });
  }

  Future<void> _submit() async {
    if (_checking || _code.text.length < _length) return;
    setState(() => _checking = true);
    final correct = await Auth.checkCode(widget.phone, _code.text);
    if (!mounted) return;
    if (!correct) {
      _code.clear();
      setState(() {
        _checking = false;
        _wrong = true;
      });
      return;
    }
    session
      ..phone = widget.phone
      ..role = UserRole.master;
    // Вход пройден: «Назад» из анкеты ведёт на главную, а не к коду.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const MasterFormScreen()),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('login.codeTitle'),
      gap: 24,
      bottom: AppButton(
        label: t('login.submit'),
        loading: _checking,
        onPressed: _code.text.length < _length ? null : _submit,
      ),
      children: [
        Text(
          t('login.codeSent', {'phone': t.phone(widget.phone)}),
          style: AppText.lead,
        ),
        AppCodeField(
          label: t('login.codeTitle'),
          controller: _code,
          length: _length,
          autofocus: true,
          errorText: _wrong ? t('login.codeError') : null,
          onChanged: (_) {
            setState(() => _wrong = false);
            _submit();
          },
          onSubmitted: _submit,
        ),
        if (_wait > Duration.zero)
          Text(
            t('login.resendIn', {'time': t.clock(_wait)}),
            style: AppText.body.copyWith(color: AppColors.textSecondary),
          )
        else
          AppButton(
            label: t('login.resend'),
            kind: AppButtonKind.secondary,
            onPressed: _resend,
          ),
      ],
    );
  }
}
