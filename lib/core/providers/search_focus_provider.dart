import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bumped to ask the product catalogue to focus its search field (the
/// centre search button in the phone navigation bar).
class SearchFocusRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

final searchFocusRequestProvider = NotifierProvider<SearchFocusRequest, int>(
  SearchFocusRequest.new,
);
