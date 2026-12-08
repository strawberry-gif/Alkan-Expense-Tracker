/// Pure validation for user-created category names.
class CategoryRules {
  CategoryRules._();

  static const int maxLength = 24;

  /// Collapses runs of whitespace and trims.
  static String normalize(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Returns an error message, or null when [raw] can be added next to
  /// [existing] (case-insensitive uniqueness).
  static String? validate(String raw, Iterable<String> existing) {
    final name = normalize(raw);
    if (name.isEmpty) return 'Enter a name.';
    if (name.length > maxLength) return 'Keep it under $maxLength characters.';
    final lower = name.toLowerCase();
    if (existing.any((e) => e.toLowerCase() == lower)) {
      return '"$name" already exists.';
    }
    return null;
  }
}
