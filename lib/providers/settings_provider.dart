import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Provider for Geofence Radius
final geofenceRadiusProvider = StateNotifierProvider<GeofenceRadiusNotifier, double>((ref) {
  return GeofenceRadiusNotifier();
});

class GeofenceRadiusNotifier extends StateNotifier<double> {
  GeofenceRadiusNotifier() : super(5.0) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getDouble('geofence_radius') ?? 5.0;
  }

  Future<void> setRadius(double radius) async {
    state = radius;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('geofence_radius', radius);
    
    // Also save to Supabase if logged in
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      try {
        await Supabase.instance.client
            .from('users')
            .update({'geofence_radius': radius})
            .eq('id', user.id);
      } catch (e) {
        // Handle error silently or log
      }
    }
  }
}

// Provider for Notification Sensitivity
final notificationSensitivityProvider = StateNotifierProvider<NotificationSensitivityNotifier, String>((ref) {
  return NotificationSensitivityNotifier();
});

class NotificationSensitivityNotifier extends StateNotifier<String> {
  NotificationSensitivityNotifier() : super('Medium') {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getString('notification_sensitivity') ?? 'Medium';
  }

  Future<void> setSensitivity(String sensitivity) async {
    state = sensitivity;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('notification_sensitivity', sensitivity);
    
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      try {
        await Supabase.instance.client
            .from('users')
            .update({'notification_sensitivity': sensitivity})
            .eq('id', user.id);
      } catch (_) {}
    }
  }
}

// Provider for Blocked Users
final blockedUsersProvider = StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  final supabase = Supabase.instance.client;
  final user = supabase.auth.currentUser;
  if (user == null) return Stream.value([]);

  return supabase
      .from('blocked_users')
      .stream(primaryKey: ['id'])
      .eq('blocker_id', user.id)
      .map((data) => List<Map<String, dynamic>>.from(data));
});
