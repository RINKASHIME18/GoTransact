import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/foundation.dart';

class PermissionUtils {
  static Future<void> requestAppPermissions() async {
    // Permissions are mostly applicable to mobile platforms
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows) {
      return;
    }

    try {
      // Request Location, Camera, Photos/Storage, and Notifications
      Map<Permission, PermissionStatus> statuses = await [
        Permission.location,
        Permission.camera,
        Permission.photos,
        Permission.storage, 
        Permission.notification,
      ].request();

      // You can add logging or additional handling here if a specific permission is denied
      if (kDebugMode) {
        print("Location permission: ${statuses[Permission.location]}");
        print("Camera permission: ${statuses[Permission.camera]}");
        print("Photos permission: ${statuses[Permission.photos]}");
        print("Notification permission: ${statuses[Permission.notification]}");
      }
    } catch (e) {
      if (kDebugMode) {
        print("Error requesting permissions: $e");
      }
    }
  }
}
