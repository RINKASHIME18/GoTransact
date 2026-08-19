import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:geotransact_habit_tracker/theme/app_theme.dart';

/// Screen where a user links their Philippine mobile number.
/// Once linked, the "Mobile Linked" badge appears on their profile.
class PhoneVerificationScreen extends StatefulWidget {
  const PhoneVerificationScreen({super.key});

  @override
  State<PhoneVerificationScreen> createState() => _PhoneVerificationScreenState();
}

class _PhoneVerificationScreenState extends State<PhoneVerificationScreen> {
  final supabase = Supabase.instance.client;

  bool _loading = true;
  bool _isVerified = false;
  String _phone = '';
  final _phoneController = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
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
          .select('phone, is_phone_verified')
          .eq('id', user.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _isVerified = data?['is_phone_verified'] == true;
        _phone = data?['phone'] ?? '';
        if (_phone.isNotEmpty) _phoneController.text = _phone;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Error loading phone status: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Accepts 09XXXXXXXXX, 9XXXXXXXXX, 63XXXXXXXXXX, +63XXXXXXXXXX.
  String? _validatePhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 'Enter your mobile number';
    final ok = (digits.length == 11 && digits.startsWith('0')) ||
        (digits.length == 10 && digits.startsWith('9')) ||
        (digits.length == 12 && digits.startsWith('63')) ||
        (digits.length == 13 && digits.startsWith('639'));
    if (!ok) {
      return 'Enter a valid Philippine mobile number (e.g. 09123456789)';
    }
    return null;
  }

  /// Normalizes to international format +639XXXXXXXXX.
  String _normalize(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final last10 = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
    return '+63$last10';
  }

  Future<void> _save() async {
    if (_saving) return;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    final error = _validatePhone(_phoneController.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final normalized = _normalize(_phoneController.text);
      await supabase.from('users').update({
        'phone': normalized,
        'is_phone_verified': true,
      }).eq('id', user.id);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Mobile number linked successfully!'),
          backgroundColor: Colors.green,
        ),
      );
      await _loadStatus();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not save. $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _unlink() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1E263D)
            : Colors.white,
        title: Text('Remove number?',
            style: TextStyle(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white
                    : Colors.black87)),
        content: Text('Your "Mobile Linked" badge will be removed.',
            style: TextStyle(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white70
                    : Colors.black54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await supabase.from('users').update({
        'phone': null,
        'is_phone_verified': false,
      }).eq('id', user.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mobile number removed.')),
      );
      await _loadStatus();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove number: $e')),
        );
      }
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
          'Mobile Number',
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
                child: _isVerified
                    ? _buildVerifiedCard(isDark)
                    : _buildForm(isDark),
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
              ? [const Color(0xFF0E4D3F), const Color(0xFF0B3B32)]
              : [const Color(0xFFE8FBF1), const Color(0xFFD7F5E6)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          const Icon(Icons.phone_android_rounded, color: Color(0xFF00C853), size: 64),
          const SizedBox(height: 12),
          Text(
            'Mobile Linked',
            style: GoogleFonts.outfit(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0B5D3B),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _phone,
            style: GoogleFonts.outfit(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF0B5D3B),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your mobile number is linked. The "Mobile Linked" badge is visible on your profile.',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 14,
              height: 1.4,
              color: isDark ? Colors.white70 : const Color(0xFF0B5D3B).withOpacity(0.8),
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _unlink,
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Remove number'),
            style: OutlinedButton.styleFrom(
              foregroundColor: isDark ? Colors.white70 : const Color(0xFF0B5D3B),
              side: BorderSide(color: isDark ? Colors.white38 : const Color(0xFF0B5D3B)),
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
                  color: AppTheme.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.phone_android_rounded,
                    color: AppTheme.primary, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Link your mobile number to get the "Mobile Linked" badge. Other users feel safer trading with a verified member.',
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
            'Philippine mobile number',
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: GoogleFonts.outfit(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: '09123456789',
              hintStyle: GoogleFonts.outfit(
                  fontSize: 13, color: isDark ? Colors.white38 : Colors.black38),
              filled: true,
              fillColor: isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFF3F6FA),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: GoogleFonts.outfit(fontSize: 12, color: Colors.redAccent),
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                disabledBackgroundColor: AppTheme.primary.withOpacity(0.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : Text(
                      'Link Number',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
