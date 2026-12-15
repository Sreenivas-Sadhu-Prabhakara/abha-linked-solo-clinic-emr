import 'package:flutter/widgets.dart';

import '../data/chart_store.dart';

/// Hands the chart down the widget tree and rebuilds the screens above it when
/// it changes.
///
/// One small [InheritedNotifier] instead of a state-management package: the
/// app has exactly one piece of shared state, and a dependency that has to be
/// justified in the README should buy more than this.
class ChartScope extends InheritedNotifier<ChartStore> {
  const ChartScope({
    required ChartStore super.notifier,
    required super.child,
    super.key,
  });

  static ChartStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<ChartScope>()
        ?.notifier;
    assert(store != null, 'No ChartScope above this widget');
    return store!;
  }

  /// For callbacks that only need to act, not rebuild.
  static ChartStore read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<ChartScope>();
    assert(scope?.notifier != null, 'No ChartScope above this widget');
    return scope!.notifier!;
  }
}
