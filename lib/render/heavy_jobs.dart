import 'dart:async';
import 'dart:io' show Platform;
import 'dart:isolate';

/// Heavy picture work off the UI thread (keying, contours, dithering),
/// one job at a time: each job takes its own copy of a picture's pixels
/// (and makes more), so many at once - a project opened, its caches let
/// go - added up to more memory than the phone had.
class HeavyJobs {
  HeavyJobs._();

  static Future<void> _tail = Future.value();

  /// Jobs waiting or running.
  static int pending = 0;

  /// (Tests run each in their own clock: a job left over from one would
  /// hold up the next - there they run as they come.)
  static bool queued = !Platform.environment.containsKey('FLUTTER_TEST');

  static Future<T> run<T>(FutureOr<T> Function() job) {
    if (!queued) return Isolate.run(job);
    pending++;
    final done = Completer<T>();
    final prev = _tail;
    _tail = done.future.then<void>((_) {}, onError: (_) {});
    prev.whenComplete(() async {
      try {
        done.complete(await Isolate.run(job));
      } catch (e, st) {
        done.completeError(e, st);
      } finally {
        pending--;
      }
    });
    return done.future;
  }
}
