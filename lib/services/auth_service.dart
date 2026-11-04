import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  final SupabaseClient _client = Supabase.instance.client;

  /// Sign‑up a new user and immediately send a 6‑digit email OTP.
  /// Returns `null` on success, otherwise an error message string.
  Future<String?> signUpAndSendOtp({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
  }) async {
    try {
      final fullName = '$firstName $lastName'.trim();
      await _client.auth.signUp(
        email: email,
        password: password,
        data: {
          'full_name': fullName,
          'first_name': firstName,
          'last_name': lastName,
        },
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

  /// Resend the signup confirmation OTP (6-digit code) to email.
  Future<String?> resendOtp({required String email}) async {
    try {
      await _client.auth.resend(
        type: OtpType.signup,
        email: email,
      );
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  /// Send a password reset email. Returns null on success, error string otherwise.
  Future<String?> sendPasswordReset({required String email}) async {
    try {
      await _client.auth.resetPasswordForEmail(email);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }
}
