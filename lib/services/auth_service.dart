import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';

class AuthService {
  final SupabaseClient _client = Supabase.instance.client;

  /// Sign‑up a new user and immediately send a 6‑digit email OTP.
  /// Returns `null` on success, otherwise an error message string.
  Future<String?> signUpAndSendOtp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      // 1️⃣ Create the user. 
      // Supabase automatically sends the 6-digit signup OTP if "Confirm Email" is enabled.
      await _client.auth.signUp(
        email: email,
        password: password,
        data: {'full_name': fullName},
      );

      return null; // success
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<(User?, String?)> verifyOtp({
    required String email,
    required String otp,
  }) async {
    try {
      final res = await _client.auth.verifyOTP(
        email: email,
        token: otp,
        type: OtpType.signup,
      );
      return (res.user, null);
    } on AuthException catch (e) {
      return (null, e.message);
    } catch (e) {
      return (null, e.toString());
    }
  }

  /// Resend OTP to email without recreating user
  Future<String?> resendOtp({required String email}) async {
    try {
      await _client.auth.signInWithOtp(email: email);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

}
