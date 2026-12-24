/// Runs async work one piece at a time, in order. A failure reaches its own
/// caller and does not stop the next piece.
class Serial {
  Future<void> _last = Future.value();

  Future<T> run<T>(Future<T> Function() work) {
    final result = _last.then((_) => work());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }
}
