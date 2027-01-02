import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui_kit/ui_kit.dart';

/// Поиск по спискам панели. Сервер спрашиваем, когда человек допишет, а не
/// на каждую букву.
class StaffSearch extends StatefulWidget {
  const StaffSearch({super.key, required this.hint, required this.onSearch});

  final String hint;
  final ValueChanged<String> onSearch;

  @override
  State<StaffSearch> createState() => _StaffSearchState();
}

class _StaffSearchState extends State<StaffSearch> {
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  void _onChanged(String text) {
    _typing?.cancel();
    _typing = Timer(
      const Duration(milliseconds: 400),
      () => widget.onSearch(text),
    );
  }

  @override
  Widget build(BuildContext context) =>
      AppSearchField(hint: widget.hint, onChanged: _onChanged);
}
