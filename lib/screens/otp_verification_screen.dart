// lib/screens/otp_verification_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pin_code_fields/pin_code_fields.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import '../../services/auth_service.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String email;
  const OtpVerificationScreen({Key? key, required this.email}) : super(key: key);

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final AuthService _auth = AuthService();
  final TextEditingController _pinCtrl = TextEditingController();

  bool _isVerifying = false;
  bool _isResending = false;
  int _secondsLeft = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _startCountdown() {
    _secondsLeft = 60;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_secondsLeft == 0) {
        t.cancel();
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _verify() async {
    final otp = _pinCtrl.text.trim();
    if (otp.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter the 6‑digit code')),
      );
      return;
    }
    setState(() => _isVerifying = true);
    final (user, err) = await _auth.verifyOtp(email: widget.email, otp: otp);
    setState(() => _isVerifying = false);
    if (err != null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $err')));
      }
      return;
    }
    // Navigate to MainNavigationWrapper (not bare HomeScreen)
    if (user != null && mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/main', (route) => false);
    }
  }

  Future<void> _resend() async {
    setState(() => _isResending = true);
    final err = await _auth.resendOtp(email: widget.email);
    setState(() => _isResending = false);
    if (err != null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Resend failed: $err')));
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ New code sent — check your inbox'),
            backgroundColor: Colors.green,
          ),
        );
        _startCountdown();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.background : AppTheme.backgroundLight;
    final primary = isDark ? AppTheme.primary : AppTheme.primaryLight;
    final textColor = isDark ? Colors.white : const Color(0xFF1A1F36);
    final subColor = isDark ? Colors.white54 : Colors.black54;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white70 : Colors.black54, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 20),

              // Icon
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: primary.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.mark_email_read_rounded,
                    size: 40, color: primary),
              ),
              const SizedBox(height: 28),

              Text(
                'Check Your Email',
                style: GoogleFonts.outfit(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'We sent a 6-digit verification code to',
                style: GoogleFonts.outfit(fontSize: 14, color: subColor),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                widget.email,
                style: GoogleFonts.outfit(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: primary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 40),

              // PIN input — dynamically sized to fit available width
              LayoutBuilder(
                builder: (context, constraints) {
                  // 6 fields with ~10px spacing between each (5 gaps)
                  final maxFieldWidth = (constraints.maxWidth - 5 * 10) / 6;
                  final fieldWidth = maxFieldWidth.clamp(36.0, 52.0);
                  final fieldHeight = (fieldWidth * 1.2).clamp(44.0, 58.0);

                  return PinCodeTextField(
                    appContext: context,
                    length: 6,
                    controller: _pinCtrl,
                    animationType: AnimationType.fade,
                    enableActiveFill: true,
                    backgroundColor: Colors.transparent,
                    cursorColor: primary,
                    keyboardType: TextInputType.number,
                    pinTheme: PinTheme(
                      shape: PinCodeFieldShape.box,
                      borderRadius: BorderRadius.circular(14),
                      fieldHeight: fieldHeight,
                      fieldWidth: fieldWidth,
                      activeFillColor: isDark
                          ? Colors.white.withOpacity(0.08)
                          : Colors.white,
                      selectedFillColor: isDark
                          ? Colors.white.withOpacity(0.12)
                          : primary.withOpacity(0.06),
                      inactiveFillColor: isDark
                          ? Colors.white.withOpacity(0.05)
                          : const Color(0xFFF3F6FA),
                      activeColor: primary,
                      selectedColor: primary,
                      inactiveColor: isDark ? Colors.white12 : Colors.black12,
                    ),
                    textStyle: GoogleFonts.outfit(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                    onChanged: (_) {},
                    onCompleted: (_) => _verify(),
                  );
                },
              ),
              const SizedBox(height: 32),

              // Verify button
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: _isVerifying ? null : _verify,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    elevation: 4,
                    shadowColor: primary.withOpacity(0.4),
                  ),
                  child: _isVerifying
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Verify Email',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: isDark ? Colors.black : Colors.white,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 24),

              // Resend row
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _secondsLeft > 0
                        ? 'Resend code in ${_secondsLeft}s'
                        : "Didn't receive the code?",
                    style: GoogleFonts.outfit(
                      color: subColor,
                      fontSize: 13,
                    ),
                  ),
                  if (_secondsLeft == 0) ...[
                    const SizedBox(width: 6),
                    TextButton(
                      onPressed: _isResending ? null : _resend,
                      child: _isResending
                          ? SizedBox(
                              height: 16,
                              width: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: primary),
                            )
                          : Text(
                              'Resend',
                              style: GoogleFonts.outfit(
                                color: primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 32),

              // Info note
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withOpacity(0.04)
                      : Colors.blue.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? Colors.white10 : Colors.blue.withOpacity(0.15),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 18,
                        color: isDark ? Colors.white38 : Colors.blue.shade400),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Check your spam or junk folder if you don\'t see it in your inbox. The code expires in 10 minutes.',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: isDark ? Colors.white38 : Colors.black45,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
