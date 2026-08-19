import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:geotransact_habit_tracker/theme/app_theme.dart';

/// Screen for Face-to-Face (F2F) verification.
/// The badge is earned automatically when a secure handshake is completed,
/// or by confirming here that the user has completed an in-person meetup.
class F2fVerificationScreen extends StatefulWidget {
  const F2fVerificationScreen({super.key});

  @override
  State<F2fVerificationScreen> createState() => _F2fVerificationScreenState();
}

class _F2fVerificationScreenState extends State<F2fVerificationScreen> {
  final supabase = Supabase.instance.client;

  bool _loading = true;
  bool _isVerified = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final data = await supabase
          .from('users')
          .select('is_f2f_verified')
          .eq('id', user.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _isVerified = data?['is_f2f_verified'] == true;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Error loading F2F status: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirm() async {
    if (_saving) return;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    setState(() => _saving = true);
    try {
      await supabase
          .from('users')
          .update({'is_f2f_verified': true})
          .eq('id', user.id);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Face-to-Face verified!'),
          backgroundColor: Colors.green,
        ),
      );
      await _loadStatus();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not verify: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark ? AppTheme.background : const Color(0xFFF9FAFC);

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : Colors.black87, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Face-to-Face Verification',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF00384D),
          ),
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: _isVerified ? _buildVerifiedCard(isDark) : _buildForm(isDark),
              ),
      ),
    );
  }

  Widget _buildVerifiedCard(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF3A2E0A), const Color(0xFF2E2508)]
              : [const Color(0xFFFFF8E1), const Color(0xFFFFF0C2)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          const Icon(Icons.handshake_rounded, color: Color(0xFFFFA000), size: 64),
          const SizedBox(height: 12),
          Text(
            'Face-to-Face Verified',
            style: GoogleFonts.outfit(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF7A5A00),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'You have completed an in-person meetup. The "Face-to-Face" badge is visible on your profile.',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 14,
              height: 1.4,
              color: isDark ? Colors.white70 : const Color(0xFF7A5A00).withOpacity(0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: isDark ? Border.all(color: Colors.white10) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFA000).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.handshake_rounded, color: Color(0xFFFFA000), size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'The Face-to-Face badge shows other users you have safely met and traded in person.',
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    height: 1.4,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'How to earn it',
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          _buildBullet(
            isDark,
            'Complete a "Secure Handshake" with another user — the badge is added automatically.',
            Icons.handshake_rounded,
          ),
          const SizedBox(height: 12),
          _buildBullet(
            isDark,
            'Or confirm below if you have already completed an in-person meetup.',
            Icons.verified_user_rounded,
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _saving ? null : _confirm,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.handshake_rounded),
              label: Text(
                "I've completed a face-to-face meetup",
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFA000),
                disabledBackgroundColor: const Color(0xFFFFA000).withOpacity(0.5),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Only confirm this if it is true — it is a trust signal for other members.',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 11,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBullet(bool isDark, String text, IconData icon) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: const Color(0xFFFFA000)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.outfit(
              fontSize: 13,
              height: 1.4,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
        ),
      ],
    );
  }
}
