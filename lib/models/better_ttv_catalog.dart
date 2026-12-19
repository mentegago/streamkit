import 'package:flutter/foundation.dart';

/// Session emotes are shared by messages, including those received before
/// the room's catalog finished loading.
class BetterTtvCatalog extends ChangeNotifier {
  Map<String, String> _global = const {};
  final _rooms = <String, Map<String, String>>{};

  String? imageFor(String? roomId, String code) =>
      _rooms[roomId]?[code] ?? _global[code];

  void update(String? roomId, Map<String, String> images) {
    if (images.isEmpty) return;
    if (roomId == null) {
      _global = Map.unmodifiable(images);
    } else {
      _rooms[roomId] = Map.unmodifiable(images);
    }
    notifyListeners();
  }

  void clear() {
    _global = const {};
    _rooms.clear();
    notifyListeners();
  }
}
