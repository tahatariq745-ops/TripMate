import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

abstract interface class TravelCache {
  Future<Map<String, dynamic>?> read(String userId);
  Future<void> write(String userId, Map<String, dynamic> value);
  Future<void> remove(String userId);
}

class PreferencesTravelCache implements TravelCache {
  const PreferencesTravelCache({required this.project});
  final String project;
  String key(String id) => 'tripmate.v8.$project.$id';
  @override
  Future<Map<String, dynamic>?> read(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(key(userId));
    if (text == null) return null;
    try {
      final data = jsonDecode(text);
      if (data is! Map || data['version'] != 1 || data['user_id'] != userId) {
        return null;
      }
      return Map<String, dynamic>.from(data);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String userId, Map<String, dynamic> value) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(key(userId), jsonEncode(value))) {
      throw StateError('Local changes could not be saved on this device.');
    }
  }

  @override
  Future<void> remove(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key(userId));
  }
}

class MemoryTravelCache implements TravelCache {
  final Map<String, String> _values = {};
  @override
  Future<Map<String, dynamic>?> read(String userId) async {
    final value = _values[userId];
    return value == null
        ? null
        : Map<String, dynamic>.from(jsonDecode(value) as Map);
  }

  @override
  Future<void> write(String userId, Map<String, dynamic> value) async =>
      _values[userId] = jsonEncode(value);
  @override
  Future<void> remove(String userId) async {
    _values.remove(userId);
  }
}
