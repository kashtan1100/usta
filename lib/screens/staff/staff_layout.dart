import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/paged.dart';
import '../../data/staff/staff.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/live_data.dart';
import '../../widgets/paged_view.dart';
import 'staff_gate.dart';

/// Экран панели со списком. На компьютере слева список, справа открытая
/// карточка. Уже: только список, карточка открывается отдельным экраном.
class StaffSplit extends StatefulWidget {
  const StaffSplit({
    super.key,
    required this.title,
    required this.list,
    required this.detail,
    required this.screen,
  });

  final String title;

  /// Поиск, фильтры и сам список. [selected]: что открыто справа.
  final List<Widget> Function(int? selected, ValueChanged<int> onOpen) list;

  /// Карточка справа. Прокручивается сама.
  final Widget Function(int id) detail;

  /// Она же отдельным экраном.
  final Widget Function(int id) screen;

  @override
  State<StaffSplit> createState() => _StaffSplitState();
}

class _StaffSplitState extends State<StaffSplit> {
  int? _selected;

  void _open(int id) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (AppLayout.of(context).isDesktop) {
      setState(() => _selected = id);
    } else {
      openScreen(context, widget.screen(id));
    }
  }

  @override
  Widget build(BuildContext context) => StaffGate(
    child: AppLayout.of(context).isDesktop
        ? _wide(context)
        : AppPage(
            title: widget.title,
            gap: AppSpacing.xl,
            children: widget.list(null, _open),
          ),
  );

  Widget _wide(BuildContext context) {
    final selected = _selected;
    return AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 420,
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
                  bottom: AppSpacing.xxl,
                ),
                child: AppContent(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.xl,
                    children: [
                      Row(
                        spacing: AppSpacing.lg,
                        children: [
                          if (Navigator.of(context).canPop())
                            const AppBackButton(),
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                widget.title,
                                style: context.text.title,
                              ),
                            ),
                          ),
                        ],
                      ),
                      ...widget.list(selected, _open),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: selected == null
                  ? Center(
                      child: SingleChildScrollView(
                        child: AppEmpty(
                          icon: AppIcons.journal,
                          title: context.t('staff.select'),
                          hint: context.t('staff.selectHint'),
                        ),
                      ),
                    )
                  : KeyedSubtree(
                      key: ValueKey(selected),
                      child: widget.detail(selected),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Карточка отдельным экраном: «Назад», заголовок и она сама.
class StaffScreen extends StatelessWidget {
  const StaffScreen({super.key, required this.title, required this.child});

  final String title;

  /// Прокручивается сама.
  final Widget child;

  @override
  Widget build(BuildContext context) => StaffGate(
    child: AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(
        body: Column(
          children: [
            Padding(
              padding: EdgeInsets.only(
                top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
                bottom: AppSpacing.sm,
              ),
              child: AppContent(
                // Ровно над карточкой: она такой же ширины.
                maxWidth:
                    MediaQuery.sizeOf(context).width < StaffColumns.twoColumns
                    ? AppWidth.form
                    : AppWidth.page,
                child: Row(
                  spacing: AppSpacing.lg,
                  children: [
                    const AppBackButton(),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(title, style: context.text.title),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}

/// Части карточки: на широком месте двумя колонками, иначе одной.
class StaffColumns extends StatelessWidget {
  const StaffColumns({super.key, required this.main, required this.side});

  /// Главное: что случилось и деньги.
  final List<Widget> main;

  /// Подробности и история.
  final List<Widget> side;

  /// Уже этого колонка одна.
  static const twoColumns = 860.0;

  @override
  Widget build(BuildContext context) {
    Widget column(List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xl,
      children: children,
    );
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.page),
        child: constraints.maxWidth < twoColumns
            ? AppContent(
                maxWidth: AppWidth.form,
                child: column([...main, ...side]),
              )
            : AppContent(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xl,
                  children: [
                    Expanded(child: column(main)),
                    Expanded(child: column(side)),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Список панели: сам загружается, обновляется после каждого изменения
/// и раз в полминуты. Сменился фильтр: дать другой [key].
class StaffList<T> extends StatefulWidget {
  const StaffList({
    super.key,
    required this.load,
    required this.itemBuilder,
    required this.empty,
    this.emptyHint,
    this.icon = AppIcons.check,
    this.every = const Duration(seconds: 30),
  });

  final Future<ListPage<T>> Function(Object? before) load;
  final Widget Function(T item) itemBuilder;

  /// Что написать, когда список пуст.
  final String empty;
  final String? emptyHint;
  final AppIcons icon;
  final Duration every;

  @override
  State<StaffList<T>> createState() => _StaffListState<T>();
}

class _StaffListState<T> extends State<StaffList<T>> {
  late final _list = PagedList<T>(widget.load);
  int _version = staff.version;

  @override
  void initState() {
    super.initState();
    staff.addListener(_onStaff);
  }

  @override
  void dispose() {
    staff.removeListener(_onStaff);
    _list.dispose();
    super.dispose();
  }

  void _onStaff() {
    if (_version == staff.version) return;
    _version = staff.version;
    _list.reload();
  }

  @override
  Widget build(BuildContext context) => LiveData(
    every: widget.every,
    load: _list.reload,
    child: PagedView<T>(
      list: _list,
      itemBuilder: widget.itemBuilder,
      empty: AppEmpty(
        icon: widget.icon,
        title: widget.empty,
        hint: widget.emptyHint ?? '',
      ),
    ),
  );
}

/// Загружает карточку и показывает её: ожидание, ошибка с повтором. После
/// каждого изменения загружает заново. Другая карточка: другой [key].
class StaffLoader<T> extends StatefulWidget {
  const StaffLoader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<StaffLoader<T>> createState() => _StaffLoaderState<T>();
}

class _StaffLoaderState<T> extends State<StaffLoader<T>> {
  T? _value;
  ApiException? _error;
  bool _isLoaded = false;
  int _version = staff.version;

  /// Ответ, который опоздал, не затирает более новый.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    staff.addListener(_onStaff);
  }

  @override
  void dispose() {
    staff.removeListener(_onStaff);
    super.dispose();
  }

  void _onStaff() {
    if (_version == staff.version) return;
    _version = staff.version;
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    T? value;
    ApiException? error;
    try {
      value = await widget.load();
    } on ApiException catch (failure) {
      error = failure;
    } catch (_) {
      error = const ApiException(ApiException.server);
    }
    if (!mounted || request != _request) return;
    setState(() {
      _error = error;
      if (error == null) {
        _value = value;
        _isLoaded = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 30),
    load: _load,
    child: _content(context),
  );

  Widget _content(BuildContext context) {
    final t = context.t;
    final error = _error;
    // Показываем прежнее. Ошибку скажет действие, которое не выйдет.
    if (_isLoaded) return widget.builder(context, _value as T);
    if (error == null) return AppLoading(label: t('common.loading'));
    final isOffline = error.code == ApiException.offline;
    return Center(
      child: SingleChildScrollView(
        child: AppContent(
          maxWidth: AppWidth.form,
          child: AppEmpty(
            icon: isOffline ? AppIcons.offline : AppIcons.warning,
            title: t.error(error),
            hint: isOffline ? t('error.retryHint') : '',
            action: AppButton(label: t('common.retry'), onPressed: _load),
          ),
        ),
      ),
    );
  }
}
