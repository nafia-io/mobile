/// Awaits [future] and swallows its failure.
///
/// For a pull-to-refresh `onRefresh`: the indicator should stay down until the
/// reload has come back, and a reload that failed is already shown by the
/// screen's own error state — letting it throw out of `onRefresh` would only
/// raise it again as an unhandled error.
Future<void> settled(Future<Object?> future) async {
  try {
    await future;
  } catch (_) {}
}
