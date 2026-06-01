import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:geotransact_habit_tracker/theme/theme_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final supabase = Supabase.instance.client;
  final _nameController = TextEditingController();
  final _bioController = TextEditingController();

  File? _imageFile;
  bool _isSaving = false;
  String? _photoUrl;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  void _loadUserData() {
    final user = supabase.auth.currentUser;
    if (user != null) {
      _nameController.text = user.userMetadata?['full_name'] ?? '';
      _bioController.text = user.userMetadata?['bio'] ?? '';
      _photoUrl = user.userMetadata?['avatar_url'];
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );
    if (image != null) {
      setState(() {
        _imageFile = File(image.path);
      });
    }
  }

  Future<void> _saveChanges() async {
    setState(() => _isSaving = true);
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      String? finalPhotoUrl = _photoUrl;

      // Upload image if changed
      if (_imageFile != null) {
        final fileExtension = p.extension(_imageFile!.path);
        final fileName =
            '${user.id}-${DateTime.now().millisecondsSinceEpoch}$fileExtension';
        final path = 'avatars/$fileName';

        await supabase.storage.from('profile_pictures').upload(
              path,
              _imageFile!,
            );
        finalPhotoUrl =
            supabase.storage.from('profile_pictures').getPublicUrl(path);
      }

      // Update user metadata (and database if needed)
      await supabase.auth.updateUser(
        UserAttributes(
          data: {
            'full_name': _nameController.text.trim(),
            'bio': _bioController.text.trim(),
            'avatar_url': finalPhotoUrl,
          },
        ),
      );

      // Optional: Update your custom 'users' table if you have one
      try {
        await supabase.from('users').upsert({
          'id': user.id,
          'name': _nameController.text.trim(),
          'bio': _bioController.text.trim(),
          'avatar_url': finalPhotoUrl,
          'updated_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {}

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Settings saved!')),
        );
        Future.delayed(const Duration(milliseconds: 50), () {
          if (context.mounted) Navigator.pop(context);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving settings: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final isDarkMode = themeMode == ThemeMode.dark;

    return Scaffold(
      backgroundColor:
          isDarkMode ? AppTheme.background : const Color(0xFFF9FAFC),
      appBar: AppBar(
        backgroundColor: isDarkMode ? AppTheme.background : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back,
              color: isDarkMode ? Colors.white70 : Colors.black54),
          onPressed: () {
            Future.delayed(const Duration(milliseconds: 50), () {
              if (context.mounted) Navigator.pop(context);
            });
          },
        ),
        title: Text(
          'Settings',
          style: GoogleFonts.outfit(
            color: isDarkMode ? Colors.white : const Color(0xFF00384D),
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: CircleAvatar(
              radius: 18,
              backgroundColor: Colors.blue.withOpacity(0.1),
              child: const Text('M',
                  style: TextStyle(
                      color: Color(0xFF0091D5), fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Profile Section
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDarkMode ? AppTheme.surface : Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: isDarkMode ? Border.all(color: Colors.white10) : null,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.person_outline, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Profile',
                        style: GoogleFonts.outfit(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDarkMode
                              ? Colors.white
                              : const Color(0xFF00384D),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Stack(
                        children: [
                          GestureDetector(
                            onTap: _pickImage,
                            child: Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                color: isDarkMode
                                    ? Colors.white.withOpacity(0.05)
                                    : const Color(0xFFE1F5FE),
                                borderRadius: BorderRadius.circular(20),
                                image: _imageFile != null
                                    ? DecorationImage(
                                        image: FileImage(_imageFile!),
                                        fit: BoxFit.cover)
                                    : (_photoUrl != null
                                        ? DecorationImage(
                                            image: NetworkImage(_photoUrl!),
                                            fit: BoxFit.cover)
                                        : null),
                              ),
                              child: (_imageFile == null && _photoUrl == null)
                                  ? Center(
                                      child: Text('M',
                                          style: GoogleFonts.outfit(
                                              fontSize: 28,
                                              fontWeight: FontWeight.bold,
                                              color: const Color(0xFF0091D5))))
                                  : null,
                            ),
                          ),
                          Positioned(
                            bottom: -5,
                            right: -5,
                            child: GestureDetector(
                              onTap: _pickImage,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: const BoxDecoration(
                                  color: Color(0xFF0091D5),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.camera_alt,
                                    color: Colors.white, size: 16),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _nameController.text,
                              style: GoogleFonts.outfit(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: isDarkMode
                                    ? Colors.white
                                    : const Color(0xFF00384D),
                              ),
                            ),
                            Text(
                              supabase.auth.currentUser?.email ?? '',
                              style: GoogleFonts.outfit(
                                fontSize: 13,
                                color: isDarkMode
                                    ? Colors.white38
                                    : Colors.black38,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _buildLabel('Display Name'),
                  _buildTextField(_nameController, 'Your Name'),
                  const SizedBox(height: 6),
                  Text(
                    'First change is free · after that, once per month',
                    style: GoogleFonts.outfit(
                        fontSize: 11,
                        color: isDarkMode ? Colors.white38 : Colors.black38),
                  ),
                  const SizedBox(height: 24),
                  _buildLabel('Bio'),
                  _buildTextField(
                      _bioController, 'Tell others a bit about yourself...',
                      maxLines: 3),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${_bioController.text.length}/160',
                      style: GoogleFonts.outfit(
                          fontSize: 11,
                          color: isDarkMode ? Colors.white38 : Colors.black38),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Appearance Section
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDarkMode ? AppTheme.surface : Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: isDarkMode ? Border.all(color: Colors.white10) : null,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.wb_sunny_outlined, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Appearance',
                        style: GoogleFonts.outfit(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDarkMode
                              ? Colors.white
                              : const Color(0xFF00384D),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Dark Mode',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDarkMode ? Colors.white : Colors.black87,
                            ),
                          ),
                          Text(
                            'Switch between light and dark theme',
                            style: GoogleFonts.outfit(
                              fontSize: 13,
                              color:
                                  isDarkMode ? Colors.white38 : Colors.black38,
                            ),
                          ),
                        ],
                      ),
                      Switch(
                        value: isDarkMode,
                        onChanged: (val) {
                          ref.read(themeProvider.notifier).toggleTheme(val);
                        },
                        activeColor: const Color(0xFF0091D5),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),

            // Save Button
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _saveChanges,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0091D5),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                  elevation: 0,
                ),
                child: _isSaving
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text('Save Changes',
                        style: GoogleFonts.outfit(
                            fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    final isDarkMode = ref.watch(themeProvider) == ThemeMode.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(
        text,
        style: GoogleFonts.outfit(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDarkMode ? Colors.white70 : Colors.black87),
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String hint,
      {int maxLines = 1}) {
    final isDarkMode = ref.watch(themeProvider) == ThemeMode.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF2D3548) : const Color(0xFFF1F3F6),
        borderRadius: BorderRadius.circular(15),
      ),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        onChanged: (val) => setState(() {}),
        style: GoogleFonts.outfit(
            fontSize: 16, color: isDarkMode ? Colors.white : Colors.black87),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.outfit(
              color: isDarkMode ? Colors.white38 : Colors.black38,
              fontSize: 16),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          border: InputBorder.none,
        ),
      ),
    );
  }
}
