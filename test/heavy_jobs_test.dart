import 'package:flutter_test/flutter_test.dart';
import 'package:movement_mobile/render/heavy_jobs.dart';

void main() {
  test('heavy jobs run one at a time, in order, and a failing one does not stop the rest', () async {
    HeavyJobs.queued = true;
    try {
      final order = <int>[];
      final a = HeavyJobs.run(() => 1).then(order.add);
      final b = HeavyJobs.run<int>(() => throw StateError('x')).catchError((_) => -1).then(order.add);
      final c = HeavyJobs.run(() => 3).then(order.add);
      await Future.wait([a, b, c]);
      expect(order, [1, -1, 3]);
      expect(HeavyJobs.pending, 0);
    } finally {
      HeavyJobs.queued = false;
    }
  });
}
