import 'package:flutter/foundation.dart';

import 'package:cosmetix/services/product_comparison.dart';

/// The products the person chose to compare (in memory, up to three).
class CompareProvider extends ChangeNotifier {
  final List<int> _ids = [];

  List<int> get ids => List.unmodifiable(_ids);
  bool contains(int id) => _ids.contains(id);
  bool get full => _ids.length >= ProductComparison.maxItems;

  /// Adds or removes; false when the list is full and [id] is not in it.
  bool toggle(int id) {
    if (_ids.remove(id)) {
      notifyListeners();
      return true;
    }
    if (full) return false;
    _ids.add(id);
    notifyListeners();
    return true;
  }

  void clear() {
    _ids.clear();
    notifyListeners();
  }
}
