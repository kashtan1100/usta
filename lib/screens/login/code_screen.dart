import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/api.dart';
import '../../data/auth.dart';
import '../../data/links.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/account.dart';
import '../../models/user_role.dart';
import '../../ui_kit/ui_kit.dart';

/// Открывает ввод кода, а для Telegram и Google сначала их самих.
/// true: код подошёл. Остальное как в [CodeScreen].
Future<bool> openCode(
  NavigatorState navigator,
  LoginAttempt login, {
  UserRole? role,
  bool link = false,
  ValueChanged<LoginAttempt>? onSent,
}) async =>
    await navigator.push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            CodeScreen(login: login, role: role, link: link, onSent: onSent),
      ),
    ) ??
    false;

/// Код из СМС, Telegram или браузера. Проверяется сам, как только введены
/// все цифры. Закрывается с true, если подошёл.
class CodeScreen extends StatefulWidget {
  const CodeScreen({
    super.key,
    required this.login,
    this.role,
    this.link = false,
    this.onSent,
  });

  final LoginAttempt login;

  /// Кем войти, если роль ещё не выбрана.
  final UserRole? role;

  /// Не войти, а добавить способ входа к своему аккаунту.
  final bool link;

  /// Запросили новый код.
  final ValueChanged<LoginAttempt>? onSent;

  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> {
  static const _length = 4;

  late LoginAttempt _login = widget.login;
  final _code = TextEditingController();
  Timer? _timer;
  Duration _wait = Duration.zero;
  bool _checking = false;
  bool _sending = false;
  bool _expired = false;
  String? _error;

  bool get _isPhone => _login.provider == LoginProvider.phone;

  @override
  void initState() {
    super.initState();
    if (_isPhone) {
      _startTimer(_login.resendIn);
    } else {
      // После первого кадра: ошибке нужен готовый экран.
      WidgetsBinding.instance.addPostFrameCallback((_) => _openLink());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startTimer(Duration wait) {
    _timer?.cancel();
    _wait = wait;
    if (wait <= Duration.zero) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      // tick считает и секунды, пропущенные, пока приложение было свёрнуто.
      final left = wait - Duration(seconds: timer.tick);
      setState(() => _wait = left.isNegative ? Duration.zero : left);
      if (_wait == Duration.zero) timer.cancel();
    });
  }

  Future<void> _openLink() async {
    var opened = false;
    try {
      opened = await openLink(_login.url!);
    } on Exception {
      // Открыть нечем, скажем об этом ниже.
    }
    if (!opened && mounted) {
      showAppMessage(context, context.t('error.openLink'));
    }
  }

  /// Новая попытка вместо прежней: старый код больше не подойдёт.
  Future<void> _restart() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final login = await Auth.start(_login.provider, phone: _login.phone);
      widget.onSent?.call(login);
      if (!mounted) return;
      _code.clear();
      setState(() {
        _login = login;
        _sending = false;
        _expired = false;
        _error = null;
        if (_isPhone) _startTimer(Auth.resendDelay);
      });
      if (!_isPhone) await _openLink();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = context.t.error(error);
        if (error.wait case final wait?) _startTimer(wait);
      });
    }
  }

  /// Ссылка на бота работает, пока код не устарел: по ней он пришлёт новый.
  /// Ссылка Google одноразовая.
  void _openAgain() => _login.provider == LoginProvider.telegram && !_expired
      ? _openLink()
      : _restart();

  /// Вернулись со скопированным кодом: одно нажатие вместо четырёх цифр.
  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on Exception {
      // Браузер не разрешил, введут руками.
    }
    if (!mounted) return;
    final code = text?.replaceAll(RegExp(r'\s'), '') ?? '';
    if (!RegExp('^\\d{$_length}\$').hasMatch(code)) {
      showAppMessage(context, context.t('login.pasteEmpty'));
      return;
    }
    _code.text = code;
    setState(() => _error = null);
    await _submit();
  }

  Future<void> _submit() async {
    if (_checking || _code.text.length < _length) return;
    setState(() => _checking = true);
    try {
      if (widget.link) {
        await session.link(_login, _code.text);
      } else {
        await session.signIn(_login, _code.text, role: widget.role);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      _code.clear();
      setState(() {
        _checking = false;
        _expired = error.code == 'codeExpired';
        // Код уже потрачен, например способ занят другим аккаунтом.
        _error = error.code == 'wrongCode' && _isPhone
            ? context.t('login.codeError')
            : context.t.error(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final provider = _login.provider.name;
    final title = t(_isPhone ? 'login.codeTitle' : 'login.${provider}Title');
    final devCode = _login.devCode;
    return AppPage(
      title: title,
      gap: 24,
      bottom: AppButton(
        label: t(widget.link ? 'account.connect' : 'login.submit'),
        loading: _checking,
        onPressed: _code.text.length < _length ? null : _submit,
      ),
      children: [
        Text(
          _isPhone
              ? t('login.codeSent', {'phone': t.phone(_login.phone!)})
              : t('login.${provider}Hint'),
          style: context.text.lead,
        ),
        if (devCode != null)
          AppCard(
            child: AppListRow(
              title: t('login.testMode'),
              subtitle: t('login.testCode', {'code': devCode}),
            ),
          ),
        AppCodeField(
          label: title,
          controller: _code,
          length: _length,
          autofocus: true,
          errorText: _error,
          onChanged: (_) {
            setState(() => _error = null);
            _submit();
          },
          onSubmitted: _submit,
        ),
        if (!_isPhone)
          AppButton(
            label: t('login.paste'),
            kind: AppButtonKind.secondary,
            onPressed: _checking ? null : _paste,
          ),
        if (_isPhone && _wait > Duration.zero)
          Text(
            t('login.resendIn', {'time': t.clock(_wait)}),
            style: context.text.body.copyWith(
              color: context.colors.textSecondary,
            ),
          )
        else
          AppButton(
            label: t(_isPhone ? 'login.resend' : 'login.${provider}Open'),
            icon: _isPhone ? null : _login.provider.icon,
            kind: AppButtonKind.secondary,
            loading: _sending,
            onPressed: _isPhone ? _restart : _openAgain,
          ),
      ],
    );
  }
}
