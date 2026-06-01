import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:geotransact_habit_tracker/screens/register_screen.dart';
import 'package:google_fonts/google_fonts.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isPasswordVisible = false;
  bool _isLoading = false;

  final supabase = Supabase.instance.client;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    // BACKDOOR: Admin Login para sa testing
    if (email == 'admin' && password == 'admin') {
      Future.delayed(const Duration(milliseconds: 50), () {
        if (context.mounted) Navigator.pushReplacementNamed(context, '/admin');
      });
      return;
    }

    setState(() => _isLoading = true);
    try {
      await supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );
      if (mounted) {
        Future.delayed(const Duration(milliseconds: 50), () {
          if (context.mounted) Navigator.pushReplacementNamed(context, '/main');
        });
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('An unexpected error occurred')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    try {
      await supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'geotransact://login-callback', // Change this to your app's scheme
      );
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to sign in with Google')));
      }
    }
  }

  Future<void> _signInWithFacebook() async {
    try {
      await supabase.auth.signInWithOAuth(
        OAuthProvider.facebook,
        redirectTo: 'geotransact://login-callback',
      );
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to sign in with Facebook')));
      }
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
            top: 100,
            left: 40,
            child: Opacity(
              opacity: 0.15,
              child: Icon(Icons.location_on,
                  size: 80, color: Colors.blue.shade200),
            ),
          ),
          Positioned(
            bottom: 60,
            right: 40,
            child: Opacity(
              opacity: 0.15,
              child: Icon(Icons.location_on,
                  size: 100, color: Colors.yellow.shade200),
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
                          SizedBox(height: constraints.maxHeight * 0.08),
                          Image.asset(
                            'assets/images/Logo.png',
                            height: 100,
                            fit: BoxFit.contain,
                          ),
                          const SizedBox(height: 25),
                          Text(
                            'WELCOME.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.outfit(
                              color: AppTheme.primary,
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Text(
                              'SIGN IN TO MANAGE YOUR TRANSACTIONS AND LIVE TRACKING.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 40),

                          // Login Card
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
                                Text(
                                  'Welcome Back!',
                                  style: TextStyle(
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w900),
                                ),
                                const SizedBox(height: 35),
                                _buildInput(
                                  controller: _emailController,
                                  hint: 'Enter your email',
                                  icon: Icons.email_rounded,
                                ),
                                const SizedBox(height: 20),
                                _buildInput(
                                  controller: _passwordController,
                                  hint: 'Enter your password',
                                  icon: Icons.lock_rounded,
                                  isPassword: true,
                                  isPasswordVisible: _isPasswordVisible,
                                  onToggle: () => setState(() =>
                                      _isPasswordVisible = !_isPasswordVisible),
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: () {},
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: Text(
                                      'Forgot Password?',
                                      style: TextStyle(
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.black54,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 25),
                                SizedBox(
                                  width: double.infinity,
                                  height: 48,
                                  child: ElevatedButton(
                                    onPressed: _isLoading ? null : _login,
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
                                            'Login now',
                                            style: TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 16),
                                          ),
                                  ),
                                ),
                                const SizedBox(height: 25),
                                Row(
                                  children: [
                                    Expanded(
                                        child: Divider(
                                            color: isDark
                                                ? Colors.white24
                                                : Colors.black12)),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16),
                                      child: Text(
                                        'OR',
                                        style: TextStyle(
                                            color: isDark
                                                ? Colors.white38
                                                : Colors.black38,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    Expanded(
                                        child: Divider(
                                            color: isDark
                                                ? Colors.white24
                                                : Colors.black12)),
                                  ],
                                ),
                                const SizedBox(height: 25),
                                // Social Buttons
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildSocialButton(
                                        label: 'Google',
                                        icon: Icons.g_mobiledata,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.white,
                                        textColor: Colors.black87,
                                        onPressed: _signInWithGoogle,
                                      ),
                                    ),
                                    const SizedBox(width: 15),
                                    Expanded(
                                      child: _buildSocialButton(
                                        label: 'Facebook',
                                        icon: Icons.facebook,
                                        color: const Color(0xFF1877F2),
                                        textColor: Colors.white,
                                        onPressed: _signInWithFacebook,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 40),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text("Don't have an account? ",
                                  style: TextStyle(
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54,
                                      fontSize: 13)),
                              GestureDetector(
                                onTap: () {
                                  Future.delayed(
                                      const Duration(milliseconds: 50), () {
                                    if (context.mounted)
                                      Navigator.pushNamed(context, '/register');
                                  });
                                },
                                child: const Text(
                                  'Create account',
                                  style: TextStyle(
                                      color: AppTheme.primary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13),
                                ),
                              ),
                            ],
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

  Widget _buildSocialButton({
    required String label,
    required IconData icon,
    required Color color,
    required Color textColor,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      height: 48,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, color: textColor, size: 24),
        label: Text(
          label,
          style: TextStyle(
            color: textColor,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: color == Colors.white
                ? const BorderSide(color: Colors.black12)
                : BorderSide.none,
          ),
        ),
      ),
    );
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
          Icon(icon, color: isDark ? Colors.white : Colors.black54, size: 28),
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
                          size: 20,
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
