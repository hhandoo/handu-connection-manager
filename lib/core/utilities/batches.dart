import 'dart:math';

/// Runs [task] for every item, [size] at a time, and returns the results in
/// the items' order.
///
/// For requests that each wait on a round trip to a server: asked together,
/// a few hundred take about as long as a few, rather than one after another.
Future<List<R>> inBatches<T, R>(List<T> items, Future<R> Function(T item) task, {int size = 32}) async {
  assert(size > 0);
  final out = <R>[];
  for (var i = 0; i < items.length; i += size) {
    out.addAll(await Future.wait(items.sublist(i, min(i + size, items.length)).map(task)));
  }
  return out;
}
