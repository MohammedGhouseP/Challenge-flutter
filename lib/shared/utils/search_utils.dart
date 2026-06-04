/// Escapes user input before interpolating it into a PostgreSQL ILIKE
/// pattern. The caller owns adding any surrounding `%` wildcards.
String sanitizeSearchQuery(String input, {int maxLength = 60}) {
  var value = input.trim();
  if (value.length > maxLength) {
    value = value.substring(0, maxLength);
  }

  return value
      .replaceAll('\\', r'\\')
      .replaceAll('_', r'\_')
      .replaceAll('%', r'\%')
      .replaceAll(RegExp(r'[,()]'), ' ')
      .trim();
}
