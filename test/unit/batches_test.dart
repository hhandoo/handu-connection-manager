import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/utilities/batches.dart';

void main() {
  test('runs a few at a time, and returns every result in order', () async {
    var running = 0, most = 0;
    final out = await inBatches(List.generate(100, (i) => i), (i) async {
      running++;
      most = running > most ? running : most;
      // Later items finish first: the order must not follow finishing.
      await Future<void>.delayed(Duration(microseconds: 100 - i));
      running--;
      return i * 2;
    }, size: 8);
    expect(out, List.generate(100, (i) => i * 2));
    expect(most, 8);
  });

  test('nothing to do returns nothing, and a failure is reported', () async {
    expect(await inBatches(const <int>[], (i) async => i), isEmpty);
    await expectLater(inBatches([1, 2, 3], (i) async => i == 2 ? throw StateError('no') : i), throwsStateError);
  });
}
