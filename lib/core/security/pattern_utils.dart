/// Helpers for the 3x3 Android-style unlock pattern.
class PatternUtils {
  const PatternUtils._();

  static const int minLength = 4;
  static const int maxLength = 9;

  /// Stable, order-preserving representation stored as a hash input.
  static String encode(Iterable<int> pattern) => pattern.join('-');

  static bool isValid(Iterable<int> pattern) {
    final List<int> dots = pattern.toList();
    if (dots.length < minLength || dots.length > maxLength) return false;
    final Set<int> seen = <int>{};
    for (final int dot in dots) {
      if (dot < 0 || dot > 8) return false;
      if (!seen.add(dot)) return false;
    }
    return true;
  }
}
