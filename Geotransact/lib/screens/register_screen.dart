import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isConfirmVisible = false;
  bool _isLoading = false;

  final supabase = Supabase.instance.client;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_passwordController.text != _confirmController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Passwords do not match')));
      return;
    }

    setState(() => _isLoading = true);
    try {
      // 1. Create User in Supabase Auth
      // Gagamit tayo ng 'user_metadata' para ipasa ang name.
      // Ang paggawa ng row sa 'users' table ay dapat naka-trigger sa database level (mas proper).
      await supabase.auth.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
        data: {'full_name': _nameController.text.trim()},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Registration Successful! Please check your email or try logging in.')));
        Future.delayed(const Duration(milliseconds: 50), () {
          if (context.mounted) Navigator.pop(context);
        });
      }
    } on AuthException catch (e) {
      debugPrint('Supabase Auth Error: ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: ${e.message}')));
      }
    } catch (e) {
      debugPrint('General Error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Unknown error occurred: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          // Background (Satellite map image)
          Container(
            decoration: BoxDecoration(
              image: DecorationImage(
                image: const AssetImage('assets/images/Bbody.png'),
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(
                    isDark ? Colors.black87 : Colors.white.withOpacity(0.8),
                    isDark ? BlendMode.darken : BlendMode.lighten),
              ),
            ),
          ),

          // Decorative Pins
          Positioned(
            top: 40,
            right: 20,
            child: Opacity(
              opacity: 0.1,
              child: Icon(Icons.location_on,
                  size: 120, color: Colors.blue.shade100),
            ),
          ),
          Positioned(
            bottom: 20,
            left: 20,
            child: Opacity(
              opacity: 0.1,
              child: Icon(Icons.location_on,
                  size: 80, color: Colors.yellow.shade100),
            ),
          ),

          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 30),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 450),
                      child: Column(
                        children: [
                          SizedBox(height: constraints.maxHeight * 0.05),
                          Image.asset(
                            'assets/images/Logo.png',
                            height: 80,
                            fit: BoxFit.contain,
                          ),
                          const SizedBox(height: 30),
                          Text(
                            'Join now',
                            style: GoogleFonts.outfit(
                              color: isDark ? Colors.white : Colors.black87,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 30),

                          // Register Card
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 30),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withOpacity(0.05)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(
                                  color: isDark
                                      ? Colors.white.withOpacity(0.1)
                                      : Colors.black12),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black
                                      .withOpacity(isDark ? 0.3 : 0.05),
                                  blurRadius: 20,
                                  spreadRadius: 5,
                                )
                              ],
                            ),
                            child: Column(
                              children: [
                                _buildInput(
                                    controller: _nameController,
                                    hint: 'Full Name',
                                    icon: Icons.person_rounded),
                                const SizedBox(height: 15),
                                _buildInput(
                                    controller: _emailController,
                                    hint: 'Enter your email',
                                    icon: Icons.email_rounded),
                                const SizedBox(height: 15),
                                _buildInput(
                                  controller: _passwordController,
                                  hint: 'Password',
                                  icon: Icons.lock_rounded,
                                  isPassword: true,
                                  isPasswordVisible: _isPasswordVisible,
                                  onToggle: () => setState(() =>
                                      _isPasswordVisible = !_isPasswordVisible),
                                ),
                                const SizedBox(height: 15),
                                _buildInput(
                                  controller: _confirmController,
                                  hint: 'Confirm Password',
                                  icon: Icons.verified_user_rounded,
                                  isPassword: true,
                                  isPasswordVisible: _isConfirmVisible,
                                  onToggle: () => setState(() =>
                                      _isConfirmVisible = !_isConfirmVisible),
                                ),
                                const SizedBox(height: 35),
                                SizedBox(
                                  width: double.infinity,
                                  height: 48,
                                  child: ElevatedButton(
                                    onPressed: _isLoading ? null : _register,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isDark
                                          ? const Color(0xFF030D26)
                                          : Theme.of(context)
                                              .colorScheme
                                              .primary,
                                      foregroundColor: isDark
                                          ? AppTheme.primary
                                          : Colors.white,
                                      elevation: 5,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                    ),
                                    child: _isLoading
                                        ? SizedBox(
                                            height: 20,
                                            width: 20,
                                            child: CircularProgressIndicator(
                                                color: isDark
                                                    ? AppTheme.primary
                                                    : Colors.white,
                                                strokeWidth: 2),
                                          )
                                        : const Text(
                                            'Register',
                                            style: TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 16),
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 30),
                          TextButton(
                            onPressed: () {
                              Future.delayed(const Duration(milliseconds: 50),
                                  () {
                                if (context.mounted) Navigator.pop(context);
                              });
                            },
                            child: RichText(
                              text: TextSpan(
                                text: 'Already have an account? ',
                                style: TextStyle(
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black54,
                                    fontSize: 13),
                                children: [
                                  TextSpan(
                                    text: 'Sign in',
                                    style: TextStyle(
                                        color: isDark
                                            ? AppTheme.primary
                                            : Theme.of(context)
                                                .colorScheme
                                                .primary,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 40),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShieldLogo() {
    return const SizedBox.shrink();
  }

  Widget _buildInput({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool isPassword = false,
    bool isPasswordVisible = false,
    VoidCallback? onToggle,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E263D).withOpacity(0.5)
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: isDark ? Colors.white.withOpacity(0.05) : Colors.black12),
      ),
      child: Row(
        children: [
          const SizedBox(width: 15),
          Icon(icon, color: isDark ? Colors.white : Colors.black54, size: 24),
          const SizedBox(width: 15),
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: isPassword && !isPasswordVisible,
              style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87, fontSize: 14),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle:
                    TextStyle(color: isDark ? Colors.white38 : Colors.black38),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 15),
                suffixIcon: isPassword
                    ? IconButton(
                        icon: Icon(
                          isPasswordVisible
                              ? Icons.visibility
                              : Icons.visibility_off,
                          size: 18,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                        onPressed: onToggle,
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
