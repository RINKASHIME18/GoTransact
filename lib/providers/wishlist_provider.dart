import 'package:flutter_riverpod/flutter_riverpod.dart';

class WishlistNotifier extends StateNotifier<List<String>> {
  WishlistNotifier() : super(['Mobile', 'Clothes', 'Book']);

  void addKeyword(String keyword) {
    if (!state.contains(keyword)) {
      state = [...state, keyword];
    }
  }

  void removeKeyword(String keyword) {
    state = state.where((k) => k != keyword).toList();
  }
}

final wishlistProvider = StateNotifierProvider<WishlistNotifier, List<String>>((ref) {
  return WishlistNotifier();
});
