import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import 'package:geotransact_habit_tracker/theme/app_theme.dart';

/// Philippine government IDs accepted for identity verification.
const List<String> kPhilippineIdTypes = [
  'National ID (PhilSys)',
  "Driver's License (LTO)",
  'Passport (DFA)',
  'UMID (SSS / GSIS)',
  'PhilHealth ID',
  'Postal ID (PHLPost)',
  'PRC ID',
  "Voter's ID (COMELEC)",
  'Senior Citizen ID',
  'PWD ID',
];

/// Screen where a user verifies their identity with a Philippine ID.
/// Once an admin approves the request, the verified badge appears
/// next to their name everywhere in the app.
class IdVerificationScreen extends StatefulWidget {
  const IdVerificationScreen({super.key});

  @override
  State<IdVerificationScreen> createState() => _IdVerificationScreenState();
}

class _IdVerificationScreenState extends State<IdVerificationScreen> {
  final supabase = Supabase.instance.client;
  final _picker = ImagePicker();

  // Current verification state: 'loading', 'none', 'pending', 'approved', 'rejected'
  String _status = 'loading';
  String _rejectionReason = '';

  // Form state
  String _selectedIdType = kPhilippineIdTypes.first;
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _idNumberController = TextEditingController();
  File? _frontImage;
  File? _selfieImage;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _idNumberController.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _status = 'none');
      return;
    }

    try {
      final userData = await supabase
          .from('users')
          .select('is_id_verified')
          .eq('id', user.id)
          .maybeSingle();

      final isVerified = userData?['is_id_verified'] == true;

      if (isVerified) {
        if (mounted) setState(() => _status = 'approved');
        return;
      }

      final latest = await supabase
          .from('verification_requests')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (!mounted) return;
      setState(() {
        if (latest == null) {
          _status = 'none';
        } else {
          _status = latest['status'] ?? 'pending';
          _rejectionReason = latest['rejection_reason'] ?? '';
          // Pre-fill the form from the previous attempt (if rejected).
          _selectedIdType = latest['id_type'] ?? kPhilippineIdTypes.first;
          // Pre-fill first/last from stored full_name_on_id (split on first space)
          final storedName = (latest['full_name_on_id'] as String?) ?? '';
          final spaceIdx = storedName.indexOf(' ');
          if (spaceIdx > 0) {
            _firstNameController.text = storedName.substring(0, spaceIdx).trim();
            _lastNameController.text = storedName.substring(spaceIdx + 1).trim();
          } else {
            _firstNameController.text = storedName;
          }
          _idNumberController.text = latest['id_number'] ?? '';
        }
      });
    } catch (e) {
      debugPrint('Error loading verification status: $e');
      if (mounted) setState(() => _status = 'none');
    }
  }

  Future<void> _pickImage({required bool isFront}) async {
    final source = await _showImageSourcePicker();
    if (source == null) return;

    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (file == null) return;
      if (mounted) {
        setState(() {
          if (isFront) {
            _frontImage = File(file.path);
          } else {
            _selfieImage = File(file.path);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
    }
  }

  Future<ImageSource?> _showImageSourcePicker() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.surface : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Add photo',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded, color: AppTheme.primary),
              title: Text('Take a photo',
                  style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: AppTheme.primary),
              title: Text('Choose from gallery',
                  style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  Future<String> _uploadImage(File file, String suffix) async {
    final user = supabase.auth.currentUser;
    if (user == null) throw Exception('Not logged in');

    final ext = file.path.split('.').last.isEmpty ? 'jpg' : file.path.split('.').last;
    final fileName = '${DateTime.now().millisecondsSinceEpoch}_$suffix.$ext';
    final path = '${user.id}/$fileName';

    await supabase.storage.from('id_verifications').upload(path, file);
    return supabase.storage.from('id_verifications').getPublicUrl(path);
  }

  Future<void> _submit() async {
    if (_submitting) return;

    final user = supabase.auth.currentUser;
    if (user == null) return;

    if (_frontImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please upload a photo of your ID (front).')),
      );
      return;
    }

    setState(() => _submitting = true);

    try {
      final frontUrl = await _uploadImage(_frontImage!, 'front');
      final selfieUrl = _selfieImage != null ? await _uploadImage(_selfieImage!, 'selfie') : null;

      final firstName = _firstNameController.text.trim();
      final lastName = _lastNameController.text.trim();
      final fullName = '$firstName $lastName'.trim();

      await supabase.from('verification_requests').insert({
        'user_id': user.id,
        'id_type': _selectedIdType,
        'full_name_on_id': fullName,
        'id_number': _idNumberController.text.trim(),
        'id_front_url': frontUrl,
        'selfie_url': selfieUrl,
        'status': 'pending',
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Verification submitted! An admin will review your ID shortly.'),
          backgroundColor: Colors.green,
        ),
      );
      await _loadStatus();
    } catch (e) {
      final msg = e.toString().toLowerCase();
      String friendly = 'Could not submit verification. Please try again.';
      if (msg.contains('bucket') || msg.contains('not found') || msg.contains('404')) {
        friendly =
            'Storage bucket "id_verifications" not found. Go to Supabase → Storage → New bucket → name it "id_verifications" → enable Public, then retry.';
      } else if (msg.contains('policy') || msg.contains('permission') || msg.contains('unauthorized') || msg.contains('403')) {
        friendly =
            'Upload permission denied. In Supabase → Storage → id_verifications → Policies, add an INSERT policy allowing authenticated users.';
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendly), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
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
          'ID Verification',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF00384D),
          ),
        ),
      ),
      body: SafeArea(
        child: _status == 'loading'
            ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_status == 'approved')
                      _buildApprovedCard(isDark)
                    else if (_status == 'pending')
                      _buildPendingCard(isDark)
                    else if (_status == 'rejected') ...[
                      _buildRejectedCard(isDark),
                      const SizedBox(height: 16),
                      _buildForm(isDark),
                    ] else ...[
                      _buildIntro(isDark),
                      const SizedBox(height: 16),
                      _buildForm(isDark),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildIntro(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: isDark ? Border.all(color: Colors.white10) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.badge_rounded, color: AppTheme.primary, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Get the verified badge',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Verify with any Philippine government ID so other users feel safe trading with you. Your ID is reviewed by a GoTransact admin before the badge appears.',
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    height: 1.4,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildApprovedCard(bool isDark) {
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
          const Icon(Icons.verified_rounded, color: Color(0xFF00C853), size: 64),
          const SizedBox(height: 12),
          Text(
            'ID Verified',
            style: GoogleFonts.outfit(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0B5D3B),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your Philippine ID has been verified. The verified badge is now visible on your profile.',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 14,
              height: 1.4,
              color: isDark ? Colors.white70 : const Color(0xFF0B5D3B).withOpacity(0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingCard(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: isDark ? Border.all(color: Colors.white10) : null,
      ),
      child: Column(
        children: [
          const Icon(Icons.hourglass_top_rounded, color: Colors.amber, size: 64),
          const SizedBox(height: 12),
          Text(
            'Under Review',
            style: GoogleFonts.outfit(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your ID is being reviewed by an admin. This usually takes a few hours. You will see the verified badge once approved.',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 14,
              height: 1.4,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRejectedCard(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF3A1D1D) : const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.redAccent.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.cancel_rounded, color: Colors.redAccent, size: 28),
              const SizedBox(width: 12),
              Text(
                'Verification Rejected',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          if (_rejectionReason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Reason: $_rejectionReason',
              style: GoogleFonts.outfit(
                fontSize: 13,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'You can correct your details and resubmit below.',
            style: GoogleFonts.outfit(
              fontSize: 13,
              color: isDark ? Colors.white70 : Colors.black54,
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
          Text(
            'Select your ID type',
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _selectedIdType,
            dropdownColor: isDark ? const Color(0xFF1E263D) : Colors.white,
            style: GoogleFonts.outfit(
              color: isDark ? Colors.white : Colors.black87,
              fontSize: 14,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFF3F6FA),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
            items: kPhilippineIdTypes
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _selectedIdType = v);
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildTextField(
                  controller: _firstNameController,
                  label: 'First name',
                  hint: 'e.g. Juan',
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildTextField(
                  controller: _lastNameController,
                  label: 'Last name',
                  hint: 'e.g. Dela Cruz',
                  isDark: isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: _idNumberController,
            label: 'ID number',
            hint: 'ID / license / passport number',
            isDark: isDark,
          ),
          const SizedBox(height: 24),
          Text(
            'Photo of your ID (front) *',
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          _buildImageSlot(
            label: 'Upload ID front',
            image: _frontImage,
            isDark: isDark,
            onTap: () => _pickImage(isFront: true),
          ),
          const SizedBox(height: 16),
          Text(
            'Selfie (optional, helps matching)',
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          _buildImageSlot(
            label: 'Upload selfie',
            image: _selfieImage,
            isDark: isDark,
            onTap: () => _pickImage(isFront: false),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _submitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                disabledBackgroundColor: AppTheme.primary.withOpacity(0.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : Text(
                      'Submit for Review',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'GoTransact never shares your ID publicly. Only admins reviewing your application can see it.',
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

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required bool isDark,
  }) {
    return TextField(
      controller: controller,
      style: GoogleFonts.outfit(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: GoogleFonts.outfit(fontSize: 13, color: isDark ? Colors.white54 : Colors.black54),
        hintStyle: GoogleFonts.outfit(fontSize: 13, color: isDark ? Colors.white38 : Colors.black38),
        filled: true,
        fillColor: isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFF3F6FA),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _buildImageSlot({
    required String label,
    required File? image,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 180,
        width: double.infinity,
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFF3F6FA),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: image != null ? AppTheme.primary : (isDark ? Colors.white12 : Colors.black12),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: image != null
            ? Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(image, fit: BoxFit.cover),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.refresh_rounded, color: Colors.white, size: 16),
                    ),
                  ),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_a_photo_rounded,
                    size: 36,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    style: GoogleFonts.outfit(
                      color: isDark ? Colors.white54 : Colors.black54,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
