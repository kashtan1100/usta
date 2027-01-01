import 'dart:math';

import 'package:flutter/material.dart';

import '../ui_kit/ui_kit.dart';

/// Первые вопросы приложения: язык и роль.
///
/// На телефоне и планшете обложка сверху, на компьютере слева.
class WelcomePage extends StatelessWidget {
  const WelcomePage({
    super.key,
    required this.title,
    required this.hint,
    required this.button,
    required this.options,
    this.onBack,
    this.coverHeight = 300,
  });

  final String title;
  final String hint;
  final Widget button;
  final List<Widget> options;

  /// null: возвращаться некуда, кнопки «Назад» нет.
  final VoidCallback? onBack;

  /// На телефоне. На низком экране обложка ещё ниже.
  final double coverHeight;

  static const _cover = 'bathroom_cover';

  @override
  Widget build(BuildContext context) {
    final isDesktop = AppLayout.of(context).isDesktop;
    return AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(
        body: isDesktop ? _desktop(context) : _phone(context),
        bottomNavigationBar: isDesktop ? null : AppBottomBar(child: button),
      ),
    );
  }

  Widget _phone(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            AnnotatedRegion(
              value: AppSystemBars.photo(context),
              child: AppImage(
                _cover,
                height: min(
                  coverHeight,
                  MediaQuery.sizeOf(context).height * 0.36,
                ),
                radius: 0,
              ),
            ),
            ?_backButton(context),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(
            top: AppSpacing.section,
            bottom: AppSpacing.xxl,
          ),
          child: AppContent(maxWidth: AppWidth.form, child: _choice(context)),
        ),
      ],
    ),
  );

  Widget _desktop(BuildContext context) => Stack(
    children: [
      Center(
        child: SingleChildScrollView(
          // Сверху и снизу место под кнопку «Назад».
          padding: const EdgeInsets.symmetric(vertical: 72),
          child: AppContent(
            child: Row(
              spacing: AppSpacing.section,
              children: [
                const Expanded(
                  child: AppImage(_cover, height: 400, radius: AppRadius.card),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.section,
                    children: [_choice(context), button],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ?_backButton(context),
    ],
  );

  /// В макете её нет, но на iPhone и на компьютере иначе не вернуться.
  Widget? _backButton(BuildContext context) => onBack == null
      ? null
      : Positioned(
          left: 0,
          right: 0,
          top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
          child: AppContent(
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppBackButton(onPressed: onBack),
            ),
          ),
        );

  Widget _choice(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(header: true, child: Text(title, style: context.text.display)),
      const SizedBox(height: AppSpacing.xs),
      Text(hint, style: context.text.lead),
      const SizedBox(height: AppSpacing.xl),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: options,
      ),
    ],
  );
}
