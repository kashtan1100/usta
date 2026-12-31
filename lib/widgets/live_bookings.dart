import 'package:flutter/material.dart';

import '../data/bookings.dart';
import 'live_data.dart';

/// Обновляет записи, пока экран с ним открыт.
class LiveBookings extends StatelessWidget {
  const LiveBookings({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 5),
    load: bookings.load,
    child: child,
  );
}
