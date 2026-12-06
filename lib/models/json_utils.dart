/// Accepts an ISO-8601 string (JSON) or a [DateTime] (Firestore documents are
/// converted to DateTime by the repository before reaching the models).
DateTime? parseDate(Object? value) => switch (value) {
  final DateTime d => d,
  final String s => DateTime.tryParse(s),
  _ => null,
};

List<String> parseStringList(Object? value) => [
  if (value is List)
    for (final v in value) '$v',
];
