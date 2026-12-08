import 'package:flutter/widgets.dart';

import '../data/book_store.dart';
import '../data/device.dart';

/// Hands the book and the device down the tree, and rebuilds the screens
/// above it when the book changes. One [InheritedNotifier] instead of a
/// state-management package: there is exactly one piece of shared state.
class StoreScope extends InheritedNotifier<BookStore> {
  const StoreScope({
    required BookStore super.notifier,
    required this.device,
    required super.child,
    super.key,
  });

  final DeviceCapture device;

  static BookStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<StoreScope>()
        ?.notifier;
    assert(store != null, 'No StoreScope above this widget');
    return store!;
  }

  /// For callbacks that only need to act, not rebuild.
  static BookStore read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<StoreScope>();
    assert(scope?.notifier != null, 'No StoreScope above this widget');
    return scope!.notifier!;
  }

  static DeviceCapture deviceOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<StoreScope>();
    assert(scope != null, 'No StoreScope above this widget');
    return scope!.device;
  }
}
