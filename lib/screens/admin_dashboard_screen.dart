import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:geotransact_habit_tracker/screens/item_detail_screen.dart';
import 'package:geotransact_habit_tracker/screens/analytics_section.dart';
import 'package:geotransact_habit_tracker/screens/admin_reports_screen.dart';
import 'package:geotransact_habit_tracker/utils/responsive.dart';
import 'package:geotransact_habit_tracker/providers/language_provider.dart';
import 'package:geotransact_habit_tracker/widgets/report_card.dart';
import 'dart:async';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final supabase = Supabase.instance.client;
  String _activeSection = 'Overview'; // 'Overview', 'Users', 'Posts', 'Security'
  String _userFilter = 'All Users'; // 'All Users', 'Admins', 'Shadow Banned'
  String _postFilter = 'Pending Moderation'; // 'Pending Moderation', 'Approved Posts', 'Rejected / Flagged'
  
  // Access control
  bool _isCheckingRole = true;
  bool _isAdmin = false;

  // Stats
  int _activePosts = 0;
  int _totalUsers = 0;
  int _pendingReports = 0;
  int _pendingModerationCount = 0;
  int _pendingVerifications = 0;
  bool _isLoadingStats = true;
  String? _statsError;
  String? _roleError;
  // Safe setState to avoid MouseTracker assertion
  void _safeSetState(VoidCallback fn) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(fn);
    });
  }
  // Search & Filters
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _reports = [];
  List<Map<String, dynamic>> _securityLogs = [];
  List<Map<String, dynamic>> _verificationRequests = [];
  String? _postsError;
  String? _usersError;
  String? _reportsError;
  String? _securityError;
  String? _verificationsError;
  bool _isLoadingPosts = true;
  bool _isLoadingUsers = true;
  bool _isLoadingReports = true;
  bool _isLoadingSecurity = true;
  bool _isLoadingVerifications = true;

  // Security Stats
  int _logins24h = 0;
  int _failedAttempts = 0;
  int _apiCalls = 0;

  // Selection
  final Set<String> _selectedPostIds = {};
  bool _isAllSelected = false;
  
  // Realtime Subscriptions
  StreamSubscription<List<Map<String, dynamic>>>? _securityStreamSub;

  @override
  void initState() {
    super.initState();
    // Defer role checking to after first frame to avoid setState during build/mouse updates
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAdminRole();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _securityStreamSub?.cancel();
    super.dispose();
  }

  Future<void> _checkAdminRole() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) {
        setState(() {
          _isAdmin = false;
          _isCheckingRole = false;
        });
      }
      return;
    }
    try {
      final userData = await supabase.from('users').select('role').eq('id', user.id).maybeSingle();
      final isAdmin = userData?['role'] == 'admin';
      if (mounted) {
        setState(() {
          _isAdmin = isAdmin;
          _isCheckingRole = false;
        });
      }
      if (isAdmin) _refreshAll();
    } catch (e) {
      debugPrint('Admin role check failed: $e');
      if (mounted) {
        setState(() {
          _isAdmin = false;
          _isCheckingRole = false;
          _roleError = e.toString();
        });
      }
    }
  }

  void _refreshAll() {
    _statsError = null;
    _postsError = null;
    _usersError = null;
    _reportsError = null;
    _securityError = null;
    _verificationsError = null;
    _loadStats();
    _loadPosts();
    _loadUsers();
    _loadReports();
    _loadSecurityData();
    _loadVerifications();
  }

  Future<void> _loadStats() async {
    if (!mounted) return;
    setState(() {
      _isLoadingStats = true;
      _statsError = null;
    });
    try {
      final counts = await Future.wait([
        supabase.from('posts').select('id').eq('status', 'active').neq('is_completed', true).count(CountOption.exact).then((r) => r.count),
        supabase.from('users').select('id').count(CountOption.exact).then((r) => r.count),
        supabase.from('user_reports').select('report_id').eq('status', 'Pending').count(CountOption.exact).then((r) => r.count),
        supabase.from('posts').select('id').eq('approval_status', 'pending').count(CountOption.exact).then((r) => r.count),
        supabase.from('verification_requests').select('id').eq('status', 'pending').count(CountOption.exact).then((r) => r.count),
      ]);
      
      if (mounted) {
        setState(() {
          _activePosts = counts[0];
          _totalUsers = counts[1];
          _pendingReports = counts[2];
          _pendingModerationCount = counts[3];
          _pendingVerifications = counts[4];
          _isLoadingStats = false;
        });
      }
    } catch (e) {
      debugPrint('Dashboard stats error: $e');
      if (mounted) {
        setState(() {
          _isLoadingStats = false;
          _statsError = e.toString();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not load dashboard metrics: $e'),
            backgroundColor: Colors.redAccent,
            duration: const Duration(seconds: 10),
            action: SnackBarAction(label: 'Retry', textColor: Colors.white, onPressed: _refreshAll),
          ),
        );
      }
    }
  }

  Future<void> _loadPosts() async {
    if (mounted) setState(() => _isLoadingPosts = true);
    try {
      final data = await supabase.from('posts').select().order('created_at', ascending: false);
      if (mounted) {
        setState(() {
          _posts = List<Map<String, dynamic>>.from(data);
          _postsError = null;
          _isLoadingPosts = false;
        });
      }
    } catch (e) {
      debugPrint('Load posts error: $e');
      if (mounted) {
        setState(() {
          _postsError = e.toString();
          _isLoadingPosts = false;
        });
      }
    }
  }

  Future<void> _loadUsers() async {
    if (mounted) setState(() => _isLoadingUsers = true);
    try {
      final data = await supabase.from('users').select().order('created_at', ascending: true);
      if (mounted) {
        setState(() {
          _users = List<Map<String, dynamic>>.from(data);
          _usersError = null;
          _isLoadingUsers = false;
        });
      }
    } catch (e) {
      debugPrint('Load users error: $e');
      if (mounted) {
        setState(() {
          _usersError = e.toString();
          _isLoadingUsers = false;
        });
      }
    }
  }

  Future<void> _loadVerifications() async {
    if (mounted) setState(() => _isLoadingVerifications = true);
    try {
      final data = await supabase
          .from('verification_requests')
          .select()
          .order('created_at', ascending: false);

      final rows = List<Map<String, dynamic>>.from(data);
      for (var r in rows) {
        final uid = r['user_id'];
        if (uid != null) {
          try {
            final u = await supabase.from('users').select('name, avatar_url').eq('id', uid).maybeSingle();
            r['user_name'] = u?['name'] ?? 'Unknown user';
            r['user_avatar'] = u?['avatar_url'];
          } catch (_) {
            r['user_name'] = 'Unknown user';
          }
        }
      }

      if (mounted) {
        setState(() {
          _verificationRequests = rows;
          _verificationsError = null;
          _isLoadingVerifications = false;
        });
      }
    } catch (e) {
      debugPrint('Load verifications error: $e');
      if (mounted) {
        setState(() {
          _verificationsError = e.toString();
          _isLoadingVerifications = false;
        });
      }
    }
  }

  Future<void> _reviewVerification(Map<String, dynamic> request, bool approve) async {
    String? reason;
    if (!approve) {
      reason = await _promptRejectionReason();
      if (reason == null) return; // cancelled
      if (reason.isEmpty) reason = 'Not provided';
    }

    try {
      await supabase.rpc('admin_review_verification', params: {
        'p_request_id': request['id'],
        'p_approve': approve,
        'p_reason': reason,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(approve ? '✅ ID approved — verified badge granted.' : '❌ ID rejected.'),
            backgroundColor: approve ? Colors.green : Colors.redAccent,
          ),
        );
      }
      await _loadVerifications();
      await _loadUsers();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Review failed: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  Future<String?> _promptRejectionReason() async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E263D),
        title: const Text('Reject verification', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Reason (e.g. blurry photo, name mismatch)',
            hintStyle: TextStyle(color: Colors.white38),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Reject', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  Future<void> _loadReports() async {
    if (mounted) setState(() => _isLoadingReports = true);
    try {
      final reportsData = await supabase.from('user_reports')
          .select()
          .order('created_at', ascending: false);
          
      final List<Map<String, dynamic>> fullReports = [];
      for (var report in reportsData) {
        final reporterId = report['reporter_id'];
        final reportedId = report['reported_user_id'];
        
        Map<String, dynamic>? reporterData;
        Map<String, dynamic>? reportedData;

        if (reporterId != null) {
          reporterData = await supabase.from('users').select('name').eq('id', reporterId).maybeSingle();
        }
        if (reportedId != null) {
          reportedData = await supabase.from('users').select('name').eq('id', reportedId).maybeSingle();
        }

        fullReports.add({
          ...report,
          'reporter': reporterData,
          'reported': reportedData,
          'report_id': report['report_id'] ?? report['id'],
        });
      }
      
      if (mounted) {
        setState(() {
          _reports = fullReports;
          _reportsError = null;
          _isLoadingReports = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading user_reports: $e');
      if (mounted) {
        setState(() {
          _reportsError = e.toString();
          _isLoadingReports = false;
        });
      }
    }
  }

  void _loadSecurityData() {
    try {
      if (mounted) {
        setState(() {
          _securityError = null;
          _isLoadingSecurity = true;
        });
      }
      _securityStreamSub?.cancel();
      // Listen to real-time changes on the security_logs table
      _securityStreamSub = supabase
          .from('security_logs')
          .stream(primaryKey: ['id'])
          .order('created_at') // Ascending order required by stream
          .limit(50)
          .listen((data) {
        if (!mounted) return;
        
        // Sort descending locally to show newest on top
        final sortedData = List<Map<String, dynamic>>.from(data)
          ..sort((a, b) {
            final tA = DateTime.parse(a['created_at'] ?? DateTime.now().toIso8601String());
            final tB = DateTime.parse(b['created_at'] ?? DateTime.now().toIso8601String());
            return tB.compareTo(tA);
          });

        setState(() {
          _securityLogs = sortedData;
          _securityError = null;
          _isLoadingSecurity = false;
        });

        // Trigger metrics recalculation whenever a new log arrives
        _updateSecurityMetrics();
      }, onError: (err) {
        debugPrint('Security stream error: $err');
        if (mounted) {
          setState(() {
            _securityError = err.toString();
            _isLoadingSecurity = false;
          });
        }
      });
    } catch (e) {
      debugPrint('Error starting security stream: $e');
      if (mounted) {
        setState(() {
          _securityError = e.toString();
          _isLoadingSecurity = false;
        });
      }
    }
  }

  Future<void> _updateSecurityMetrics() async {
    try {
      final since = DateTime.now().toUtc().subtract(const Duration(hours: 24)).toIso8601String();
      final counts = await Future.wait([
        supabase.from('security_logs').select('id')
            .inFilter('event_type', ['login_success', 'user_login'])
            .gte('created_at', since).count(CountOption.exact).then((r) => r.count),
        supabase.from('security_logs').select('id')
            .inFilter('event_type', ['login_failed', 'failed_login_attempt'])
            .gte('created_at', since).count(CountOption.exact).then((r) => r.count),
        supabase.from('security_logs').select('id')
            .eq('event_type', 'api_call')
            .gte('created_at', since).count(CountOption.exact).then((r) => r.count),
      ]);
      if (mounted) {
        setState(() {
          _logins24h = counts[0];
          _failedAttempts = counts[1];
          _apiCalls = counts[2];
        });
      }
    } catch (e) {
      debugPrint('Security metrics error: $e');
      if (mounted) setState(() => _securityError = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_isCheckingRole) return const Scaffold(backgroundColor: Color(0xFF0A0E21), body: Center(child: CircularProgressIndicator()));
    return ResponsiveLayout(
      mobile: _isAdmin ? _buildMobileLayout(isDark) : _buildLockedScreen(isDark),
      desktop: _isAdmin ? _buildDesktopLayout(isDark) : _buildLockedScreen(isDark),
    );
  }

  Widget _buildMobileLayout(bool isDark) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E21),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0E21),
        title: Text(L10n.translate(context, en: _activeSection, tl: _getFilipinoLabel(_activeSection)), 
          style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _refreshAll,
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: const Color(0xFF1E263D),
        child: _buildSidebar(isDark, isDrawer: true),
      ),
      body: _buildSectionContent(),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF1E263D),
        selectedItemColor: AppTheme.primary,
        unselectedItemColor: Colors.white54,
        type: BottomNavigationBarType.fixed,
        currentIndex: _getSectionIndex(_activeSection),
        onTap: (index) {
          setState(() => _activeSection = _getSectionLabel(index));
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard_rounded), label: 'Overview'),
          BottomNavigationBarItem(icon: Icon(Icons.people_alt_rounded), label: 'Users'),
          BottomNavigationBarItem(icon: Icon(Icons.flag_rounded), label: 'Reports'),
          BottomNavigationBarItem(icon: Icon(Icons.bar_chart_rounded), label: 'Analytics'),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout(bool isDark) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E21),
      body: Row(
        children: [
          _buildSidebar(isDark),
          Expanded(
            child: Column(
              children: [
                _buildHeader(isDark),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _buildSectionContent(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  int _getSectionIndex(String label) {
    switch (label) {
      case 'Overview': return 0;
      case 'Users': return 1;
      case 'Reports': return 2;
      case 'Analytics': return 3;
      default: return 0;
    }
  }

  String _getSectionLabel(int index) {
    switch (index) {
      case 0: return 'Overview';
      case 1: return 'Users';
      case 2: return 'Reports';
      case 3: return 'Analytics';
      default: return 'Overview';
    }
  }

  String _getFilipinoLabel(String en) {
    switch (en) {
      case 'Overview': return 'Pangkalahatang-ideya';
      case 'Users': return 'Mga User';
      case 'Posts': return 'Mga Post';
      case 'Analytics': return 'Analitika';
      case 'Reports': return 'Mga Ulat';
      case 'Security Logs': return 'Security Logs';
      case 'Verifications': return 'Mga Veripikasyon';
      default: return en;
    }
  }

  Widget _buildSidebar(bool isDark, {bool isDrawer = false}) {
    return Container(
      width: isDrawer ? null : 260,
      height: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF1E263D),
        border: Border(right: BorderSide(color: Colors.white.withOpacity(0.05))),
      ),
      child: SingleChildScrollView(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Image.asset('assets/images/Logo.png', height: 32, width: 32),
                  ),
                  const SizedBox(width: 12),
                  Text('GEOTRANSACT', 
                    style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18, letterSpacing: 1.5)),
                ],
              ),
            ),
            const SizedBox(height: 32),
            const Divider(color: Colors.white10, thickness: 1, indent: 20, endIndent: 20),
            const SizedBox(height: 10),
            _buildSidebarItem(Icons.dashboard_rounded, 'Overview'),
            _buildSidebarItem(Icons.people_alt_rounded, 'Users'),
            _buildSidebarItem(Icons.badge_rounded, 'Verifications'),
            _buildSidebarItem(Icons.grid_view_rounded, 'Posts'),
            _buildSidebarItem(Icons.bar_chart_rounded, 'Analytics'),
            _buildSidebarItem(Icons.flag_rounded, 'Reports'),
            _buildSidebarItem(Icons.security_rounded, 'Security Logs'),
            const SizedBox(height: 20),
            _buildSidebarItem(Icons.logout_rounded, 'Logout', isLogout: true),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebarItem(IconData icon, String label, {bool isLogout = false}) {
    final isSelected = _activeSection == label;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: InkWell(
        onTap: () {
          if (isLogout) {
            supabase.auth.signOut();
            Navigator.of(context).pushReplacementNamed('/login');
          } else {
            setState(() => _activeSection = label);
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primary.withOpacity(0.1) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: isSelected ? Border.all(color: AppTheme.primary.withOpacity(0.2)) : null,
          ),
          child: Row(
            children: [
              Icon(icon, color: isSelected ? AppTheme.primary : Colors.white70, size: 20),
              const SizedBox(width: 12),
              Text(label, style: GoogleFonts.outfit(color: isSelected ? Colors.white : Colors.white70, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, fontSize: 14)),
              if (isSelected) ...[
                const Spacer(),
                Container(width: 4, height: 4, decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle)),
              ]
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────── HEADER ───────────────────────────

  Widget _buildHeader(bool isDark) {
    return Container(
      height: 80,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0E21),
        border: Border(bottom: BorderSide(color: Colors.white.withOpacity(0.05))),
      ),
      child: Row(
        children: [
          Text(_activeSection, style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
          const Spacer(),
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 40, vertical: 18),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E263D),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withOpacity(0.05)),
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: const InputDecoration(
                  icon: Icon(Icons.search, color: Colors.white38, size: 20),
                  hintText: 'Search anything...',
                  hintStyle: TextStyle(color: Colors.white38),
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
          _buildAdminProfile(),
        ],
      ),
    );
  }

  Widget _buildAdminProfile() {
    return Row(
      children: [
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('ADMIN PANEL', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13, letterSpacing: 1)),
            Text('Root Privileges', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11)),
          ],
        ),
        const SizedBox(width: 16),
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppTheme.primary, width: 2)),
          child: const CircleAvatar(radius: 18, backgroundColor: AppTheme.surface, child: Icon(Icons.person, color: Colors.white, size: 18)),
        ),
      ],
    );
  }

  Widget _buildSectionContent() {
    switch (_activeSection) {
      case 'Overview': return _buildOverview(key: const ValueKey('Overview'));
      case 'Users': return _buildUserManagement(key: const ValueKey('Users'));
      case 'Posts': return _buildPostModeration(key: const ValueKey('Posts'));
      case 'Analytics': return AnalyticsSection(key: const ValueKey('Analytics'));
      case 'Reports': return AdminReportsScreen(key: const ValueKey('Reports'));
      case 'Security Logs': return _buildSecurityLogs(key: const ValueKey('SecurityLogs'));
      case 'Verifications': return _buildVerificationReview(key: const ValueKey('Verifications'));
      default: return Center(key: const ValueKey('Default'), child: const Text('Coming Soon', style: TextStyle(color: Colors.white)));
    }
  }

  // ─────────────────────────── SECTION: OVERVIEW ───────────────────────────

  Widget _buildOverview({Key? key}) {
    return SingleChildScrollView(
      key: key,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ResponsiveLayout(
            mobile: Column(
              children: [
                _buildStatCard('Total Users', _isLoadingStats ? '...' : '$_totalUsers', Icons.people_rounded, Colors.blue),
                const SizedBox(height: 12),
                _buildStatCard('Pending Moderation', _isLoadingStats ? '...' : '$_pendingModerationCount', Icons.rate_review_rounded, Colors.amber),
                const SizedBox(height: 12),
                _buildStatCard('Active Listings', _isLoadingStats ? '...' : '$_activePosts', Icons.shopping_bag_rounded, Colors.green),
                const SizedBox(height: 12),
                _buildStatCard('Risk Alerts', _isLoadingStats ? '...' : '$_pendingReports', Icons.warning_rounded, Colors.redAccent),
                const SizedBox(height: 12),
                _buildStatCard('Pending Verifications', _isLoadingStats ? '...' : '$_pendingVerifications', Icons.badge_rounded, Colors.cyanAccent),
              ],
            ),
            desktop: Row(
              children: [
                Expanded(child: _buildStatCard('Total Users', _isLoadingStats ? '...' : '$_totalUsers', Icons.people_rounded, Colors.blue)),
                const SizedBox(width: 20),
                Expanded(child: _buildStatCard('Pending Moderation', _isLoadingStats ? '...' : '$_pendingModerationCount', Icons.rate_review_rounded, Colors.amber)),
                const SizedBox(width: 20),
                Expanded(child: _buildStatCard('Active Listings', _isLoadingStats ? '...' : '$_activePosts', Icons.shopping_bag_rounded, Colors.green)),
                const SizedBox(width: 20),
                Expanded(child: _buildStatCard('Risk Alerts', _isLoadingStats ? '...' : '$_pendingReports', Icons.warning_rounded, Colors.redAccent)),
                const SizedBox(width: 20),
                Expanded(child: _buildStatCard('Pending Verifications', _isLoadingStats ? '...' : '$_pendingVerifications', Icons.badge_rounded, Colors.cyanAccent)),
              ],
            ),
          ),
          if (_statsError != null) ...[
            const SizedBox(height: 12),
            _buildLoadError('Metrics could not be loaded: $_statsError', _loadStats),
          ],
          const SizedBox(height: 32),
          ResponsiveLayout(
            mobile: Column(
              children: [
                _buildRiskQueue(),
              ],
            ),
            desktop: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _buildRiskQueue()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E263D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 16),
          Text(value, style: GoogleFonts.outfit(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
          Text(label, style: GoogleFonts.outfit(fontSize: 13, color: Colors.white38)),
        ],
      ),
    );
  }

  Widget _buildLoadError(String message, VoidCallback onRetry) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.redAccent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.redAccent.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(message, style: const TextStyle(color: Colors.redAccent))),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }

  Widget _buildRiskQueue() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1E263D),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Risk Queue (Severity Ranked)', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
              TextButton(onPressed: () => setState(() => _activeSection = 'Posts'), child: const Text('View All')),
            ],
          ),
          const SizedBox(height: 20),
          if (_reportsError != null)
            _buildLoadError('Reports could not be loaded: $_reportsError', _loadReports)
          else if (_isLoadingReports)
            const Center(child: CircularProgressIndicator())
          else if (_reports.isEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(40), child: Text('No high-risk alerts detected.', style: TextStyle(color: Colors.white38))))
          else
            ..._reports.take(5).map((r) => ReportCard(
              report: r, 
              onResolve: () => _resolveReport(r['report_id']),
              onBan: r['reported_user_id'] != null ? () => _toggleShadowBan(r['reported_user_id'], false) : null,
            )),
        ],
      ),
    );
  }

  Widget _buildRiskItem(Map<String, dynamic> report) {
    final severity = report['severity_score'] ?? 1;
    final reportedUser = report['reported_user'];
    final isUserReport = reportedUser != null;
    
    Color color = Colors.green;
    String label = 'Low';
    if (severity >= 4) { color = Colors.red; label = 'Critical'; }
    else if (severity >= 3) { color = Colors.orange; label = 'High'; }
    else if (severity >= 2) { color = Colors.amber; label = 'Medium'; }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.02),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.1)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(6)),
            child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(
                children: [
                  Icon(isUserReport ? Icons.person_outline_rounded : Icons.inventory_2_outlined, 
                    size: 14, color: isUserReport ? Colors.cyan : Colors.amber),
                  const SizedBox(width: 6),
                  Text(isUserReport ? 'USER REPORT' : 'POST REPORT', 
                    style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.w900, 
                    color: isUserReport ? Colors.cyan : Colors.amber, letterSpacing: 1)),
                ],
              ),
              const SizedBox(height: 4),
              Text(report['reason'] ?? 'Flagged Content', 
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
              Text(
                isUserReport 
                  ? 'Reporter: ${report['reporter']?['name']} ➔ Against: ${reportedUser['name']}'
                  : 'By ${report['reporter']?['name']} on "${report['post']?['content'] ?? 'Item'}"', 
                style: const TextStyle(color: Colors.white38, fontSize: 11)
              ),
            ]),
          ),
          if (isUserReport) ...[
            _buildActionBtn(Icons.gavel_rounded, 'Shadow Ban', Colors.redAccent, () => _toggleShadowBan(report['reported_user_id'], false)),
            const SizedBox(width: 4),
            _buildActionBtn(Icons.check_circle_outline_rounded, 'Clear Report', Colors.green, () => _resolveReport(report['id'])),
          ] else
            IconButton(icon: const Icon(Icons.chevron_right, color: Colors.white24), onPressed: () {}),
        ],
      ),
    );
  }

  Future<void> _resolveReport(String reportId) async {
    try {
      await supabase.from('user_reports').update({'status': 'Resolved'}).eq('report_id', reportId);
      _loadReports();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report marked as resolved')));
    } catch (e) {
      debugPrint('Error resolving report: $e');
    }
  }

  // Geofence mini-card removed.

  Widget _buildControlRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white38, fontSize: 13)),
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }

// Helper to show confirmation dialog for delete/suspend actions
Future<void> _showUserActionDialog(BuildContext ctx, Map<String, dynamic> targetUser, String action) async {
  final TextEditingController reasonCtrl = TextEditingController();
  bool isConfirmEnabled = false;
  await showDialog(
    context: ctx,
    barrierDismissible: false,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setState) {
          return Dialog(
            backgroundColor: const Color(0xFF1E263D),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${action == 'delete' ? 'Delete' : 'Suspend'} Account for ${targetUser['name'] ?? targetUser['email']}',
                    style: GoogleFonts.outfit(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: reasonCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Provide a reason for this action (required)',
                      labelStyle: const TextStyle(color: Colors.white38),
                      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                      focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.cyan)),
                    ),
                    onChanged: (v) => setState(() => isConfirmEnabled = v.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: isConfirmEnabled
                            ? () async {
                                Navigator.of(context).pop();
                                await _executeUserAction(targetUser['id'], action, reasonCtrl.text.trim());
                              }
                            : null,
                        style: ElevatedButton.styleFrom(backgroundColor: action == 'delete' ? Colors.redAccent : Colors.orange),
                        child: const Text('Confirm Action'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

// Executes Supabase transaction to update status and log the action
Future<void> _executeUserAction(String userId, String action, String reason) async {
  final String status = action == 'delete' ? 'soft_deleted' : 'suspended';
  final String eventType = action == 'delete' ? 'USER_DELETION' : 'USER_SUSPENSION';
  try {
    // Call a Supabase RPC that performs both operations atomically
    final result = await supabase.rpc('admin_user_action', params: {
      'p_user_id': userId,
      'p_status': status,
      'p_event_type': eventType,
      'p_reason': reason,
    });
    if (mounted) {
      _safeSetState(() {}); // trigger UI refresh if needed
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('User action applied successfully')),
      );
    }
  } catch (e) {
    debugPrint('User action error: $e');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to apply action: $e'), backgroundColor: Colors.redAccent),
      );
    }
  }
}


  // New: Show Suspend Dialog with duration picker
Future<void> _showSuspendDialog(BuildContext ctx, Map<String, dynamic> targetUser) async {
  final TextEditingController reasonCtrl = TextEditingController();
  final TextEditingController customDaysCtrl = TextEditingController();

  // UI state
  String? _selectedDuration = '3 Days';
  bool _isCustom = false;
  bool _canConfirm = false;

  // Helper to refresh confirm button state
  void _refreshCanConfirm() {
    final hasReason = reasonCtrl.text.trim().isNotEmpty;
    final hasDays = !_isCustom || (customDaysCtrl.text.trim().isNotEmpty && int.tryParse(customDaysCtrl.text.trim()) != null);
    _canConfirm = hasReason && hasDays;
  }

  await showDialog(
    context: ctx,
    barrierDismissible: false,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) {
        _refreshCanConfirm();
        return Dialog(
          backgroundColor: const Color(0xFF1E263D),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Suspend Account for \\${targetUser['name'] ?? targetUser['email']}',
                  style: GoogleFonts.outfit(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                // Duration dropdown
                DropdownButtonFormField<String>(
                  value: _selectedDuration,
                  decoration: InputDecoration(
                    labelText: 'Duration',
                    labelStyle: const TextStyle(color: Colors.white38),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.cyan)),
                  ),
                  dropdownColor: const Color(0xFF1E263D),
                  style: const TextStyle(color: Colors.white),
                  items: const [
                    DropdownMenuItem(value: '3 Days', child: Text('3 Days')),
                    DropdownMenuItem(value: '7 Days', child: Text('7 Days')),
                    DropdownMenuItem(value: '30 Days', child: Text('30 Days')),
                    DropdownMenuItem(value: 'Custom', child: Text('Custom')),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedDuration = value;
                      _isCustom = value == 'Custom';
                      if (!_isCustom) customDaysCtrl.clear();
                    });
                  },
                ),
                if (_isCustom) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: customDaysCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Custom days',
                      labelStyle: const TextStyle(color: Colors.white38),
                      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                      focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.cyan)),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                const SizedBox(height: 16),
                // Reason field
                TextField(
                  controller: reasonCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Provide a reason for this action (required)',
                    labelStyle: const TextStyle(color: Colors.white38),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.cyan)),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: _canConfirm
                          ? () async {
                              Navigator.of(context).pop();
                              final int days = _isCustom
                                  ? int.parse(customDaysCtrl.text.trim())
                                  : int.parse(_selectedDuration!.split(' ').first);
                              await _executeSuspendAction(targetUser['id'], reasonCtrl.text.trim(), days);
                            }
                          : null,
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                      child: const Text('Confirm Action'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

// New: Execute suspension with calculated expiry
Future<void> _executeSuspendAction(String userId, String reason, int days) async {
  final DateTime suspendedUntil = DateTime.now().add(Duration(days: days));
  try {
    await supabase.rpc('admin_user_action', params: {
      'p_user_id': userId,
      'p_status': 'suspended',
      'p_event_type': 'USER_SUSPENSION',
      'p_reason': reason,
      'p_suspended_until': suspendedUntil.toUtc().toIso8601String(),
      'p_days': days,
    });
    if (mounted) {
      _safeSetState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('User suspended successfully')),
      );
    }
  } catch (e) {
    debugPrint('Suspend RPC error: $e');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to suspend user: $e'), backgroundColor: Colors.redAccent),
      );
    }
  }
}

Widget _buildUserManagement({Key? key}) {
    return Column(
      key: key,
      children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              Text('System Users', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
              const Spacer(),
              _buildFilterPill('All Users', _userFilter == 'All Users'),
              _buildFilterPill('Admins', _userFilter == 'Admins'),
              _buildFilterPill('Shadow Banned', _userFilter == 'Shadow Banned'),
            ],
          ),
        ),
        Expanded(
          child: _usersError != null
              ? Center(child: _buildLoadError('Users could not be loaded: $_usersError', _loadUsers))
              : _isLoadingUsers
                  ? const Center(child: CircularProgressIndicator())
              : _filteredUsers.isEmpty
                  ? const Center(
                      child: Text('No users match this filter.', style: TextStyle(color: Colors.white38)),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      itemCount: _filteredUsers.length,
                      itemBuilder: (context, index) => _buildUserRow(_filteredUsers[index]),
                    ),
        ),
      ],
    );
  }

  List<Map<String, dynamic>> get _filteredUsers {
    if (_userFilter == 'Admins') {
      return _users.where((u) => u['role'] == 'admin').toList();
    } else if (_userFilter == 'Shadow Banned') {
      return _users.where((u) => u['is_shadow_banned'] == true).toList();
    }
    return _users;
  }

  Widget _buildUserRow(Map<String, dynamic> user) {
    final karma = user['karma_points'] ?? 0;
    final trust = user['trust_score'] ?? 100;
    final isBanned = user['is_shadow_banned'] == true;
    final role = user['role'] ?? 'user';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E263D),
        borderRadius: BorderRadius.circular(16),
        border: isBanned ? Border.all(color: Colors.redAccent.withOpacity(0.3)) : Border.all(color: Colors.white.withOpacity(0.03)),
      ),
      child: Row(
        children: [
          CircleAvatar(radius: 20, backgroundColor: AppTheme.primary.withOpacity(0.1), child: const Icon(Icons.person, color: Colors.white, size: 20)),
          const SizedBox(width: 16),
          Expanded(
            flex: 2,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(user['name'] ?? 'User', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              Text(user['email'] ?? 'No email', style: const TextStyle(color: Colors.white38, fontSize: 11)),
            ]),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Geo Points', style: TextStyle(color: Colors.white38, fontSize: 10)),
              Text('$karma', style: const TextStyle(color: Colors.cyan, fontWeight: FontWeight.bold)),
            ]),
          ),
          Expanded(
            flex: 2,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Trust Score', style: TextStyle(color: Colors.white38, fontSize: 10)),
                Text('$trust%', style: TextStyle(color: trust > 70 ? Colors.green : Colors.orange, fontSize: 10, fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: trust / 100, backgroundColor: Colors.white10, color: trust > 70 ? Colors.green : Colors.orange, minHeight: 4),
              ),
            ]),
          ),
          const SizedBox(width: 24),
    // Action button for Delete Account
    _buildActionBtn(Icons.delete_forever, 'Delete', Colors.redAccent, () => _showUserActionDialog(context, user, 'delete')),
    const SizedBox(width: 4),
    // Action button for Suspend User
    _buildActionBtn(Icons.pause_circle_filled, 'Suspend', Colors.orange, () => _showSuspendDialog(context, user)),
    const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _buildFilterPill(String label, bool active) {
    return InkWell(
      onTap: () => setState(() => _userFilter = label),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        margin: const EdgeInsets.only(left: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppTheme.primary : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(20),
          border: active ? null : Border.all(color: Colors.white.withOpacity(0.05)),
        ),
        child: Text(label, style: TextStyle(color: active ? Colors.white : Colors.white54, fontSize: 12, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildActionBtn(IconData icon, String tip, Color color, VoidCallback onTap) {
    return Tooltip(
      message: tip,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, color: color, size: 18),
        ),
      ),
    );
  }

  // ─────────────────────────── SECTION: POST MODERATION ───────────────────────────

  Widget _buildPostFilterPill(String label, String filterVal) {
    final active = _postFilter == filterVal;
    return InkWell(
      onTap: () => setState(() => _postFilter = filterVal),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        margin: const EdgeInsets.only(left: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppTheme.primary : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(20),
          border: active ? null : Border.all(color: Colors.white.withOpacity(0.05)),
        ),
        child: Text(label, style: TextStyle(color: active ? Colors.white : Colors.white54, fontSize: 12, fontWeight: FontWeight.bold)),
      ),
    );
  }

  List<Map<String, dynamic>> get _filteredPosts {
    final search = _searchController.text.toLowerCase().trim();
    List<Map<String, dynamic>> filteredList = _posts;
    
    // 1. Tab/Category Filter
    if (_postFilter == 'Pending Moderation') {
      filteredList = _posts.where((p) => p['approval_status'] == 'pending').toList();
    } else if (_postFilter == 'Approved Posts') {
      filteredList = _posts.where((p) => p['approval_status'] == 'approved').toList();
    } else if (_postFilter == 'Rejected / Flagged') {
      filteredList = _posts.where((p) => p['approval_status'] == 'rejected' || p['status'] == 'deleted').toList();
    }

    // 2. Search query filter if present
    if (search.isNotEmpty) {
      filteredList = filteredList.where((p) {
        final title = (p['content'] ?? '').toString().toLowerCase();
        final desc = (p['description'] ?? '').toString().toLowerCase();
        final loc = (p['location_name'] ?? '').toString().toLowerCase();
        return title.contains(search) || desc.contains(search) || loc.contains(search);
      }).toList();
    }
    
    return filteredList;
  }

  Future<void> _approvePost(String postId) async {
    try {
      final user = supabase.auth.currentUser;
      await supabase.from('posts').update({
        'approval_status': 'approved',
        'reviewed_by': user?.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', postId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Post approved successfully!')),
        );
      }
      
      setState(() {
        final index = _posts.indexWhere((p) => p['id'] == postId);
        if (index != -1) {
          _posts[index]['approval_status'] = 'approved';
        }
        _selectedPostIds.remove(postId);
      });
      _loadStats();
    } catch (e) {
      debugPrint('Error approving post: $e');
    }
  }

  void _showRejectDialog(Map<String, dynamic> post) {
    final reasonController = TextEditingController();
    final postId = post['id'] as String;
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E263D),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Reject Post', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Provide a reason for rejection (optional):', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 14)),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF2D3548),
                borderRadius: BorderRadius.circular(12),
              ),
              child: TextField(
                controller: reasonController,
                maxLines: 3,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText: 'e.g. Terms of Service violation, illegal item...',
                  hintStyle: TextStyle(color: Colors.white38),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.all(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final user = supabase.auth.currentUser;
                await supabase.from('posts').update({
                  'approval_status': 'rejected',
                  'rejection_reason': reasonController.text.trim(),
                  'reviewed_by': user?.id,
                  'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                  'status': 'deleted',
                }).eq('id', postId);

                Navigator.pop(ctx);
                
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Post rejected.')),
                  );
                }
                
                setState(() {
                  final index = _posts.indexWhere((p) => p['id'] == postId);
                  if (index != -1) {
                    _posts[index]['approval_status'] = 'rejected';
                    _posts[index]['status'] = 'deleted';
                  }
                  _selectedPostIds.remove(postId);
                });
                _loadStats();
              } catch (e) {
                debugPrint('Error rejecting post: $e');
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Reject', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildPostModeration({Key? key}) {
    final pendingCount = _posts.where((p) => p['approval_status'] == 'pending').length;
    return Column(
      key: key,
      children: [
        // Tab Filter Bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Row(
            children: [
              _buildPostFilterPill('Pending Moderation ($pendingCount)', 'Pending Moderation'),
              const SizedBox(width: 8),
              _buildPostFilterPill('Approved Posts', 'Approved Posts'),
              const SizedBox(width: 8),
              _buildPostFilterPill('Rejected / Flagged', 'Rejected / Flagged'),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Row(
            children: [
              Checkbox(
                value: _isAllSelected, 
                onChanged: (val) {
                  setState(() {
                    _isAllSelected = val ?? false;
                    if (_isAllSelected) {
                      _selectedPostIds.addAll(_filteredPosts.map((p) => p['id'] as String));
                    } else {
                      _selectedPostIds.clear();
                    }
                  });
                },
                activeColor: AppTheme.primary,
                side: const BorderSide(color: Colors.white24),
              ),
              const SizedBox(width: 8),
              Text('Feed Control', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
              if (_selectedPostIds.isNotEmpty) ...[
                const SizedBox(width: 16),
                Text('(${_selectedPostIds.length} selected)', style: GoogleFonts.outfit(fontSize: 14, color: AppTheme.primary)),
              ],
              const Spacer(),
              _buildActionBtn(Icons.delete_outline_rounded, 'Bulk Delete/Reject', Colors.red, _bulkDelete),
              const SizedBox(width: 8),
              _buildActionBtn(Icons.check_circle_outline_rounded, 'Bulk Approve', Colors.green, _bulkApprove),
            ],
          ),
        ),
        Expanded(
          child: _filteredPosts.isEmpty
              ? _postsError != null
                  ? Center(child: _buildLoadError('Posts could not be loaded: $_postsError', _loadPosts))
                  : _isLoadingPosts
                      ? const Center(child: CircularProgressIndicator())
                  : Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 64, color: Colors.white24),
                      const SizedBox(height: 16),
                      Text(
                        _postFilter == 'Pending Moderation'
                            ? 'All caught up! No pending posts to review.'
                            : 'No posts found matching filter.',
                        style: GoogleFonts.outfit(color: Colors.white38, fontSize: 16),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  itemCount: _filteredPosts.length,
                  itemBuilder: (context, index) => _buildPostRow(_filteredPosts[index]),
                ),
        ),
      ],
    );
  }

  Future<void> _bulkDelete() async {
    if (_selectedPostIds.isEmpty) return;
    try {
      final user = supabase.auth.currentUser;
      await supabase.from('posts').update({
        'status': 'deleted',
        'approval_status': 'rejected',
        'rejection_reason': 'Bulk Moderated Rejection',
        'reviewed_by': user?.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).inFilter('id', _selectedPostIds.toList());
      
      setState(() {
        for (var id in _selectedPostIds) {
          final index = _posts.indexWhere((p) => p['id'] == id);
          if (index != -1) {
            _posts[index]['status'] = 'deleted';
            _posts[index]['approval_status'] = 'rejected';
          }
        }
        _selectedPostIds.clear();
        _isAllSelected = false;
      });
      _loadStats();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Selected posts deleted and rejected')));
    } catch (e) {
      debugPrint('Bulk Delete Error: $e');
    }
  }

  Future<void> _bulkApprove() async {
    if (_selectedPostIds.isEmpty) return;
    try {
      final user = supabase.auth.currentUser;
      await supabase.from('posts').update({
        'status': 'active',
        'approval_status': 'approved',
        'reviewed_by': user?.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).inFilter('id', _selectedPostIds.toList());
      
      setState(() {
        for (var id in _selectedPostIds) {
          final index = _posts.indexWhere((p) => p['id'] == id);
          if (index != -1) {
            _posts[index]['status'] = 'active';
            _posts[index]['approval_status'] = 'approved';
          }
        }
        _selectedPostIds.clear();
        _isAllSelected = false;
      });
      _loadStats();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Selected posts approved')));
    } catch (e) {
      debugPrint('Bulk Approve Error: $e');
    }
  }

  Widget _buildPostRow(Map<String, dynamic> post) {
    final status = post['status'] ?? 'active';
    final approvalStatus = post['approval_status'] ?? 'approved';
    final isCompleted = post['is_completed'] == true;
    Color statusColor = Colors.green;
    String label = 'Active';

    if (isCompleted) { statusColor = Colors.purple; label = 'Completed'; }
    else if (approvalStatus == 'pending') { statusColor = Colors.amber; label = 'Pending'; }
    else if (approvalStatus == 'rejected' || status == 'deleted') { statusColor = Colors.red; label = 'Rejected'; }

    final postId = post['id'] as String;
    final isSelected = _selectedPostIds.contains(postId);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E263D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isSelected ? AppTheme.primary.withOpacity(0.5) : Colors.white.withOpacity(0.03)),
      ),
      child: Row(
        children: [
          Checkbox(
            value: isSelected, 
            onChanged: (val) {
              setState(() {
                if (val == true) {
                  _selectedPostIds.add(postId);
                } else {
                  _selectedPostIds.remove(postId);
                  _isAllSelected = false;
                }
              });
            },
            activeColor: AppTheme.primary,
            side: const BorderSide(color: Colors.white24),
          ),
          const SizedBox(width: 12),
          Container(
            width: 50, height: 50,
            decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(8)),
            child: post['image_url'] != null ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(post['image_url'], fit: BoxFit.cover)) : const Icon(Icons.image, color: Colors.white10),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(post['content'] ?? 'Untitled', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                Text(post['location_name'] ?? 'Unknown Location', style: const TextStyle(color: Colors.white38, fontSize: 11)),
              ],
            ),
          ),
          _buildStatusTag(label, statusColor),
          const SizedBox(width: 24),
          _buildActionBtn(Icons.location_searching_rounded, 'Verify Geotag', Colors.cyan, () {}),
          const SizedBox(width: 8),
          _buildActionBtn(Icons.visibility_rounded, 'View', Colors.white54, () {
            Navigator.push(context, MaterialPageRoute(builder: (_) => ItemDetailScreen(post: post)));
          }),
          const SizedBox(width: 8),
          if (approvalStatus == 'pending') ...[
            _buildActionBtn(Icons.check_rounded, 'Approve Listing', Colors.green, () => _approvePost(postId)),
            const SizedBox(width: 8),
            _buildActionBtn(Icons.close_rounded, 'Reject Listing', Colors.redAccent, () => _showRejectDialog(post)),
          ] else ...[
            _buildActionBtn(Icons.delete_rounded, 'Remove', Colors.redAccent, () => _showDeleteDialog(post)),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusTag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(6), border: Border.all(color: color.withOpacity(0.2))),
      child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  // ─────────────────────── SECTION: ID VERIFICATIONS ───────────────────────

  Widget _buildVerificationReview({Key? key}) {
    return Column(
      key: key,
      children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              Text('ID Verification Queue',
                  style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _pendingVerifications > 0
                      ? Colors.amber.withOpacity(0.15)
                      : Colors.green.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$_pendingVerifications pending',
                  style: GoogleFonts.outfit(
                    color: _pendingVerifications > 0 ? Colors.amber : Colors.greenAccent,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _verificationRequests.isEmpty
              ? _verificationsError != null
                  ? Center(child: _buildLoadError('Verifications could not be loaded: $_verificationsError', _loadVerifications))
                  : _isLoadingVerifications
                      ? const Center(child: CircularProgressIndicator())
                  : const Center(
                  child: Text(
                    'No ID verification requests yet.',
                    style: TextStyle(color: Colors.white38),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  itemCount: _verificationRequests.length,
                  itemBuilder: (context, index) =>
                      _buildVerificationCard(_verificationRequests[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildVerificationCard(Map<String, dynamic> request) {
    final status = request['status'] ?? 'pending';
    final isPending = status == 'pending';
    final statusColor = status == 'approved'
        ? Colors.greenAccent
        : (status == 'rejected' ? Colors.redAccent : Colors.amber);
    final createdAt = request['created_at'] != null
        ? DateFormat('MMM d, yyyy • hh:mm a').format(DateTime.parse(request['created_at']).toLocal())
        : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E263D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: AppTheme.primary.withOpacity(0.1),
                backgroundImage: request['user_avatar'] != null
                    ? NetworkImage(request['user_avatar'])
                    : null,
                child: request['user_avatar'] == null
                    ? const Icon(Icons.person, color: Colors.white, size: 20)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request['user_name'] ?? 'Unknown user',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      createdAt,
                      style: const TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _verificationDetail('ID Type', request['id_type'] ?? '—'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _verificationDetail('Name on ID', request['full_name_on_id'] ?? '—'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _verificationDetail('ID Number', request['id_number'] ?? '—'),
          if (status == 'rejected' && request['rejection_reason'] != null) ...[
            const SizedBox(height: 8),
            Text(
              'Reason: ${request['rejection_reason']}',
              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => _showIdImage(request),
                icon: const Icon(Icons.image_rounded, size: 16),
                label: const Text('View ID'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white24),
                ),
              ),
              const Spacer(),
              if (isPending) ...[
                TextButton.icon(
                  onPressed: () => _reviewVerification(request, false),
                  icon: const Icon(Icons.close_rounded, size: 16, color: Colors.redAccent),
                  label: const Text('Reject', style: TextStyle(color: Colors.redAccent)),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () => _reviewVerification(request, true),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Approve'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _verificationDetail(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white38, fontSize: 10)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 13)),
      ],
    );
  }

  void _showIdImage(Map<String, dynamic> request) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF1E263D),
        insetPadding: const EdgeInsets.all(24),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ID Document — ${request['id_type'] ?? 'Unknown'}',
                style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 12),
              if (request['id_front_url'] != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    request['id_front_url'],
                    errorBuilder: (_, __, ___) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Could not load image', style: TextStyle(color: Colors.white38)),
                    ),
                  ),
                ),
              if (request['selfie_url'] != null) ...[
                const SizedBox(height: 16),
                Text('Selfie', style: GoogleFonts.outfit(color: Colors.white70, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    request['selfie_url'],
                    errorBuilder: (_, __, ___) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Could not load image', style: TextStyle(color: Colors.white38)),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close', style: TextStyle(color: Colors.white70)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────── SECTION: SECURITY LOGS ───────────────────────────

  Widget _buildSecurityLogs({Key? key}) {
    return Column(
      key: key,
      children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              Text('Security Event Stream', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
              const Spacer(),
              _buildSecuritySummary(),
            ],
          ),
        ),
        Expanded(
          child: _securityError != null
              ? Center(child: _buildLoadError('Security logs could not be loaded: $_securityError', _loadSecurityData))
              : _isLoadingSecurity
                  ? const Center(child: CircularProgressIndicator())
              : _securityLogs.isEmpty
                  ? const Center(
                      child: Text('No security events have been recorded.', style: TextStyle(color: Colors.white38)),
                    )
                  : ResponsiveLayout(
            mobile: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _securityLogs.length,
              itemBuilder: (context, index) => _buildSecurityLogRow(_securityLogs[index]),
            ),
            desktop: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E263D),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SingleChildScrollView(
                  child: DataTable(
                    headingRowColor: MaterialStateProperty.all(Colors.white.withOpacity(0.05)),
                    columns: const [
                      DataColumn(label: Text('EVENT TYPE', style: TextStyle(color: Colors.white70, fontSize: 12))),
                      DataColumn(label: Text('USER', style: TextStyle(color: Colors.white70, fontSize: 12))),
                      DataColumn(label: Text('IP ADDRESS', style: TextStyle(color: Colors.white70, fontSize: 12))),
                      DataColumn(label: Text('TIMESTAMP', style: TextStyle(color: Colors.white70, fontSize: 12))),
                    ],
                    rows: _securityLogs.map((log) {
                      final type = log['event_type'] ?? 'unknown';
                      final isCritical = type.contains('failed') || type.contains('unauthorized');
                      final color = isCritical ? Colors.redAccent : Colors.greenAccent;
                      return DataRow(cells: [
                        DataCell(Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(6)),
                          child: Text(type.toUpperCase().replaceAll('_', ' '), style: TextStyle(color: color, fontSize: 10)),
                        )),
                        DataCell(Text(log['user_email'] ?? 'Anonymous', style: const TextStyle(color: Colors.white, fontSize: 13))),
                        DataCell(Text(log['ip_address'] ?? 'Unknown', style: const TextStyle(color: Colors.white38, fontSize: 13))),
                        DataCell(Text(DateFormat('HH:mm:ss').format(DateTime.parse(log['created_at']).toLocal()), style: const TextStyle(color: Colors.white24, fontSize: 13))),
                      ]);
                    }).toList(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSecurityLogRow(Map<String, dynamic> log) {
    final type = log['event_type'] ?? 'unknown';
    final isCritical = type.contains('failed') || type.contains('unauthorized');
    final color = isCritical ? Colors.redAccent : Colors.greenAccent;
    final time = DateTime.parse(log['created_at']).toLocal();
    final timeStr = DateFormat('HH:mm:ss').format(time);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.02),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: color.withOpacity(0.2)),
            ),
            child: Text(
              type.toUpperCase().replaceAll('_', ' '),
              style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 0.5),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(log['user_email'] ?? 'Anonymous', 
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                Text('IP: ${log['ip_address'] ?? 'Unknown'} • ${log['user_agent']?.split(' ').first ?? 'System'}', 
                  style: const TextStyle(color: Colors.white38, fontSize: 11)),
              ],
            ),
          ),
          Text(timeStr, style: GoogleFonts.outfit(color: Colors.white24, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildSecuritySummary() {
    final apiStr = _apiCalls >= 1000 ? '${(_apiCalls / 1000).toStringAsFixed(1)}k' : '$_apiCalls';
    return Row(
      children: [
        _buildSmallStat('Logins (24h)', '$_logins24h', Icons.login),
        const SizedBox(width: 16),
        _buildSmallStat('Failed Attempts', '$_failedAttempts', Icons.lock_open, color: Colors.red),
        const SizedBox(width: 16),
        _buildSmallStat('API Calls', apiStr, Icons.api),
      ],
    );
  }

  Widget _buildSmallStat(String label, String val, IconData icon, {Color color = Colors.cyan}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(color: const Color(0xFF1E263D), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(val, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          Text(label, style: const TextStyle(color: Colors.white38, fontSize: 10)),
        ]),
      ]),
    );
  }

  // Geofence settings removed.

  // ─────────────────────────── MODERATION LOGIC ───────────────────────────

  Future<void> _toggleShadowBan(String userId, bool currentStatus) async {
    try {
      await supabase.from('users').update({'is_shadow_banned': !currentStatus}).eq('id', userId);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(!currentStatus ? 'User Shadow Banned' : 'Shadow Ban Lifted')));
      _loadUsers();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _updateUserRole(String userId, String newRole) async {
    try {
      await supabase.from('users').update({'role': newRole}).eq('id', userId);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('User role updated to $newRole')));
      _loadUsers();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _showDeleteDialog(Map<String, dynamic> post) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E263D),
        title: const Text('Remove Post', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Enter reason for removal:', style: TextStyle(color: Colors.white70)),
            TextField(controller: reasonController, style: const TextStyle(color: Colors.white)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await supabase.from('posts').update({
                  'status': 'deleted',
                  'deletion_reason': reasonController.text
                }).eq('id', post['id']);
                Navigator.pop(ctx);
                _refreshAll();
              } catch (_) {}
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  Widget _buildLockedScreen(bool isDark) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E21),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_rounded, size: 80, color: Colors.redAccent),
            const SizedBox(height: 24),
            const Text('ACCESS DENIED', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Text(
              _roleError == null
                  ? 'Sign in with an administrator account to access the dashboard.'
                  : 'Could not verify administrator access: $_roleError',
              style: const TextStyle(color: Colors.white54),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pushReplacementNamed(
                supabase.auth.currentUser == null ? '/login' : '/main',
              ),
              child: const Text('Back to Home'),
            ),
          ],
        ),
      ),
    );
  }
}
