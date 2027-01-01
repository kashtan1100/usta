import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/auth.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/account.dart';
import '../../models/user_role.dart';
import '../../ui_kit/ui_kit.dart';
import 'code_screen.dart';

/// Звать перед действием, для которого нужен вход:
///
/// ```dart
/// if (!await requireSignIn(context)) return;
/// ```
///
/// Если уже вошли, сразу true. false: человек передумал.
/// [role]: кем войти, если роль ещё не выбрана.
Future<bool> requireSignIn(BuildContext context, {UserRole? role}) async {
  if (session.isSignedIn) return true;
  if (session.isWaiting) {
    // Вход сохранён, не хватает только связи.
    await session.refresh();
    if (session.isSignedIn) return true;
    if (!context.mounted) return false;
    if (session.isWaiting) {
      showAppMessage(context, context.t('error.offline'));
      return false;
    }
  }
  final signedIn = await openScreen<bool>(context, PhoneScreen(role: role));
  return signedIn ?? false;
}

/// Вход: номер телефона, Telegram или Google, дальше код ([CodeScreen]).
/// Закрывается с true, если вошли.
///
/// С [link] добавляет номер к аккаунту, в который уже вошли.
class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key, this.role, this.link = false});

  final UserRole? role;
  final bool link;

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  String _phone = '';
  String? _error;

  /// Способ, ответа по которому ждём.
  LoginProvider? _starting;

  /// null, пока сервер не ответил. Тогда нажать можно, откажет он сам.
  ReadyLogins? _methods;

  /// Последний код на номер. Вернулись и просят его же: СМС ещё в пути,
  /// второе сервер раньше времени не отправит.
  LoginAttempt? _sent;

  @override
  void initState() {
    super.initState();
    _loadMethods();
  }

  Future<void> _loadMethods() async {
    try {
      final methods = await Auth.methods();
      if (mounted) setState(() => _methods = methods);
    } on ApiException {
      return;
    }
  }

  bool _isOff(LoginProvider provider) =>
      _methods?.ready.contains(provider) == false;

  Future<void> _getCode() async {
    if (_isOff(LoginProvider.phone)) return;
    if (_phone.length < phoneLength) {
      setState(() => _error = context.t('login.phoneError'));
      return;
    }
    await _start(LoginProvider.phone);
  }

  Future<void> _start(LoginProvider provider) async {
    if (_starting != null) return;
    setState(() {
      _starting = provider;
      _error = null;
    });
    final isPhone = provider == LoginProvider.phone;
    final sent = _sent;
    try {
      final LoginAttempt login;
      if (isPhone && sent?.phone == _phone && sent!.resendIn > Duration.zero) {
        login = sent;
      } else {
        login = await Auth.start(provider, phone: isPhone ? _phone : null);
      }
      if (!mounted) return;
      setState(() {
        _starting = null;
        if (isPhone) _sent = login;
      });
      final navigator = Navigator.of(context);
      final done = await openCode(
        navigator,
        login,
        role: widget.role,
        link: widget.link,
        onSent: (login) => _sent = login,
      );
      if (done && mounted) navigator.pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      final text = context.t.error(error);
      setState(() {
        _starting = null;
        if (isPhone) _error = text;
      });
      if (!isPhone) showAppMessage(context, text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    // Ссылка в переводе отмечена как <link>...</link>.
    final terms = t('login.terms').split(RegExp('</?link>'));

    return AppPage(
      title: t(widget.link ? 'login.linkPhone' : 'login.title'),
      gap: 24,
      bottom: AppButton(
        label: t('login.getCode'),
        loading: _starting == LoginProvider.phone,
        onPressed: _isOff(LoginProvider.phone) ? null : _getCode,
      ),
      children: [
        Text(t('login.hint'), style: context.text.lead),
        AppPhoneField(
          label: t('field.phone'),
          autofocus: true,
          errorText: _error,
          onChanged: (phone) => setState(() {
            _phone = phone;
            _error = null;
          }),
          onSubmitted: _getCode,
        ),
        if (!widget.link) _otherMethods(t),
        Text.rich(
          TextSpan(
            children: [
              for (final (index, part) in terms.indexed)
                TextSpan(
                  text: part,
                  // TODO: открывать условия сервиса (макета нет).
                  style: index == 1
                      ? context.text.captionStrong.copyWith(
                          color: context.colors.primary,
                        )
                      : null,
                ),
            ],
          ),
          style: context.text.caption,
        ),
      ],
    );
  }

  /// В макете их нет, только телефон.
  Widget _otherMethods(Translations t) {
    final onComputer = _methods?.onComputer ?? const <LoginProvider>{};
    final off = LoginProvider.values
        .where(_isOff)
        .where((provider) => !onComputer.contains(provider));
    String names(Iterable<LoginProvider> providers) =>
        providers.map((provider) => t(provider.labelKey)).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Text(
          t('common.or'),
          textAlign: TextAlign.center,
          style: context.text.caption,
        ),
        for (final provider in [LoginProvider.telegram, LoginProvider.google])
          AppButton(
            label: t('login.with', {'name': t(provider.labelKey)}),
            icon: provider.icon,
            kind: AppButtonKind.secondary,
            loading: _starting == provider,
            onPressed: _isOff(provider) ? null : () => _start(provider),
          ),
        if (off.isNotEmpty)
          Text(
            t('login.offMethods', {'names': names(off)}),
            textAlign: TextAlign.center,
            style: context.text.caption,
          ),
        if (onComputer.isNotEmpty)
          Text(
            t('login.onComputer', {'names': names(onComputer)}),
            textAlign: TextAlign.center,
            style: context.text.caption,
          ),
      ],
    );
  }
}
