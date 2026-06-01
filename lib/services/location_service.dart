import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LocationService {
  final SupabaseClient _client = Supabase.instance.client;
  
  // Stream controller to listen to location updates throughout the app
  StreamSubscription<Position>? _positionStreamSubscription;

  /// Check permissions and request them if needed
  Future<bool> handleLocationPermission() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      // Location services are disabled.
      return false;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        // Permissions are denied
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      // Permissions are denied forever
      return false;
    }

    return true;
  }

  /// Get the current one-time location
  Future<Position?> getCurrentLocation() async {
    final hasPermission = await handleLocationPermission();
    if (!hasPermission) return null;

    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  }

  /// Start tracking location (foreground/background depending on OS config)
  /// Automatically updates the profile's location in Supabase when moved significantly
  Future<void> startLocationTracking() async {
    final hasPermission = await handleLocationPermission();
    if (!hasPermission) return;

    final LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 50, // update every 50 meters
    );

    _positionStreamSubscription = Geolocator.getPositionStream(locationSettings: locationSettings).listen(
      (Position? position) async {
        if (position != null) {
          await _updateUserLocationInDB(position.latitude, position.longitude);
        }
      },
    );
  }

  /// Stop tracking location
  void stopLocationTracking() {
    _positionStreamSubscription?.cancel();
    _positionStreamSubscription = null;
  }

  /// Update the PostGIS GEOGRAPHY location for the authenticated user
  Future<void> _updateUserLocationInDB(double lat, double lon) async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    try {
      // Using PostGIS ST_SetSRID and ST_MakePoint. 
      // Supabase PostgREST allows raw string casting to geography for updates
      final locationString = 'SRID=4326;POINT($lon $lat)';
      
      await _client.from('profiles').update({
        'location': locationString,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', user.id);
    } catch (e) {
      print('Failed to update location in DB: $e');
    }
  }

  /// Calculate distance between two coordinates in meters
  double calculateDistance(double startLat, double startLng, double endLat, double endLng) {
    return Geolocator.distanceBetween(startLat, startLng, endLat, endLng);
  }

  /// Check if a coordinate is within a specific radius (Geofencing basic check)
  bool isWithinRadius(double targetLat, double targetLng, double currentLat, double currentLng, double radiusInMeters) {
    double distance = calculateDistance(currentLat, currentLng, targetLat, targetLng);
    return distance <= radiusInMeters;
  }
}
