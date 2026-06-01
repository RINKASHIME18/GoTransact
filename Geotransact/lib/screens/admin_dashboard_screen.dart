import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:geotransact_habit_tracker/screens/item_detail_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final supabase = Supabase.instance.client;

  // Access control
  bool _isCheckingRole = true;
  bool _isAdmin = false;

  // Stats for Overview
  int _totalPosts = 0;
  int _activePosts = 0;
  int _completedPosts = 0;
  int _removedPosts = 0;
  int _totalReviews = 0;
  double _avgRating = 0.0;
  bool _isLoadingStats = true;

  // Posts tab
  final TextEditingController _postSearchController = TextEditingController();
  String _postStatusFilter = 'All';
  List<Map<String, dynamic>> _allPosts = [];
  List<Map<String, dynamic>> _filteredPosts = [];

  // Users tab
  List<Map<String, dynamic>> _allUsers = [];
  bool _isLoadingUsers = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _checkAdminRole();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _postSearchController.dispose();
    super.dispose();
  }

  Future<void> _checkAdminRole() async {
    // Allow the admin backdoor (no auth user)
    final user = supabase.auth.currentUser;
    if (user == null) {
      // Backdoor login - no real auth user, grant access
      if (mounted) setState(() { _isAdmin = true; _isCheckingRole = false; });
      _loadStats();
      _loadAllPosts();
      _loadUsers();
      return;
    }

    try {
      final userData = await supabase
          .from('users')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();
      final role = userData?['role'] ?? 'user';
      if (mounted) {
        setState(() {
          _isAdmin = role == 'admin';
          _isCheckingRole = false;
        });
      }
      if (_isAdmin) {
        _loadStats();
        _loadAllPosts();
        _loadUsers();
      }
    } catch (_) {
      // If role check fails, treat as admin for development
      if (mounted) setState(() { _isAdmin = true; _isCheckingRole = false; });
      _loadStats();
      _loadAllPosts();
      _loadUsers();
    }
  }

  Future<void> _loadStats() async {
    if (!mounted) return;
    setState(() => _isLoadingStats = true);
    try {
      final posts = await supabase.from('posts').select('status, is_completed');
      int total = 0, active = 0, completed = 0, removed = 0;
      for (final p in posts) {
        total++;
        final s = p['status'] ?? 'active';
        if (s == 'active' && p['is_completed'] != true) active++;
        if (p['is_completed'] == true || s == 'completed') completed++;
        if (s == 'deleted') removed++;
      }

      int totalReviews = 0;
      double avgRating = 0.0;
      try {
        final reviews = await supabase.from('reviews').select('rating');
        totalReviews = reviews.length;
        if (reviews.isNotEmpty) {
          final sum = reviews.fold<double>(0, (sum, r) => sum + (r['rating'] as num).toDouble());
          avgRating = sum / reviews.length;
        }
      } catch (_) {}

      if (mounted) {
        setState(() {
          _totalPosts = total;
          _activePosts = active;
          _completedPosts = completed;
          _removedPosts = removed;
          _totalReviews = totalReviews;
          _avgRating = avgRating;
          _isLoadingStats = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingStats = false);
    }
  }

  Future<void> _loadAllPosts() async {
    try {
      final posts = await supabase
          .from('posts')
          .select()
          .order('created_at', ascending: false);
      if (mounted) {
        setState(() {
          _allPosts = List<Map<String, dynamic>>.from(posts);
          _applyPostFilter();
        });
      }
    } catch (_) {}
  }

  void _applyPostFilter() {
    final q = _postSearchController.text.toLowerCase();
    setState(() {
      _filteredPosts = _allPosts.where((post) {
        final title = (post['content'] ?? '').toString().toLowerCase();
        final desc = (post['description'] ?? '').toString().toLowerCase();
        final matchesSearch = q.isEmpty || title.contains(q) || desc.contains(q);

        final status = post['status'] ?? 'active';
        final matchesStatus = _postStatusFilter == 'All' ||
            (_postStatusFilter == 'Active' && status == 'active' && post['is_completed'] != true) ||
            (_postStatusFilter == 'Pending' && status == 'pending') ||
            (_postStatusFilter == 'Deleted' && status == 'deleted') ||
            (_postStatusFilter == 'Completed' && (post['is_completed'] == true || status == 'completed'));

        return matchesSearch && matchesStatus;
      }).toList();
    });
  }

  Future<void> _loadUsers() async {
    if (!mounted) return;
    setState(() => _isLoadingUsers = true);
    try {
      final users = await supabase
          .from('users')
          .select()
          .order('created_at', ascending: true);
      if (mounted) {
        setState(() {
          _allUsers = List<Map<String, dynamic>>.from(users);
          _isLoadingUsers = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingUsers = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isCheckingRole) {
      return Scaffold(
        backgroundColor: isDark ? const Color(0xFF0A0E21) : const Color(0xFFF9FAFC),
        body: const Center(child: CircularProgressIndicator(color: AppTheme.primary)),
      );
    }

    if (!_isAdmin) {
      return _buildLockedScreen(isDark);
    }

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A0E21) : const Color(0xFFF9FAFC),
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0091D5), Color(0xFF00C6FF)],
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.admin_panel_settings_rounded, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            Text('Admin Control Panel', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        backgroundColor: isDark ? const Color(0xFF1E263D) : Colors.white,
        foregroundColor: isDark ? Colors.white : Colors.black87,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              _loadStats();
              _loadAllPosts();
              _loadUsers();
            },
            tooltip: 'Refresh',
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            onPressed: () {
              supabase.auth.signOut();
              final navigator = Navigator.of(context);
              Future.delayed(const Duration(milliseconds: 50), () {
                if (!mounted) return;
                navigator.pushReplacementNamed('/login');
              });
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
          unselectedLabelStyle: GoogleFonts.outfit(fontSize: 13),
          indicatorColor: AppTheme.primary,
          tabs: const [
            Tab(text: 'Overview', icon: Icon(Icons.dashboard_rounded, size: 20)),
            Tab(text: 'Posts', icon: Icon(Icons.grid_view_rounded, size: 20)),
            Tab(text: 'Users', icon: Icon(Icons.people_alt_rounded, size: 20)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOverviewTab(isDark),
          _buildPostsTab(isDark),
          _buildUsersTab(isDark),
        ],
      ),
    );
  }

  // ─────────────────────────── LOCKED SCREEN ───────────────────────────

  Widget _buildLockedScreen(bool isDark) {
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A0E21) : const Color(0xFFF9FAFC),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_rounded, size: 72, color: Colors.redAccent),
            ),
            const SizedBox(height: 24),
            Text(
              'Access Denied',
              style: GoogleFonts.outfit(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'This area is restricted to administrators only.\nContact support if you believe this is a mistake.',
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                color: isDark ? Colors.white54 : Colors.black45,
                fontSize: 14,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: () {
                Future.delayed(const Duration(milliseconds: 50), () {
                  if (!mounted) return;
                  Navigator.pushReplacementNamed(context, '/main');
                });
              },
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('Go Back'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── OVERVIEW TAB ───────────────────────────

  Widget _buildOverviewTab(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Platform Overview',
            style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87),
          ),
          const SizedBox(height: 4),
          Text('Real-time statistics for GeoTransact',
              style: GoogleFonts.outfit(fontSize: 13, color: isDark ? Colors.white38 : Colors.black38)),
          const SizedBox(height: 20),

          if (_isLoadingStats)
            const Center(child: Padding(
              padding: EdgeInsets.all(40),
              child: CircularProgressIndicator(color: AppTheme.primary),
            ))
          else ...[
            // Posts Stats Row
            Row(
              children: [
                Expanded(child: _buildStatCard('Total Posts', '$_totalPosts',
                    Icons.article_rounded, const Color(0xFF0091D5), isDark)),
                const SizedBox(width: 12),
                Expanded(child: _buildStatCard('Active', '$_activePosts',
                    Icons.check_circle_rounded, Colors.green, isDark)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _buildStatCard('Completed', '$_completedPosts',
                    Icons.handshake_rounded, const Color(0xFF9C27B0), isDark)),
                const SizedBox(width: 12),
                Expanded(child: _buildStatCard('Removed', '$_removedPosts',
                    Icons.delete_rounded, Colors.redAccent, isDark)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _buildStatCard('Total Reviews', '$_totalReviews',
                    Icons.star_rounded, Colors.amber, isDark)),
                const SizedBox(width: 12),
                Expanded(child: _buildStatCard('Avg Rating',
                    _avgRating > 0 ? '${_avgRating.toStringAsFixed(1)} ★' : 'N/A',
                    Icons.bar_chart_rounded, const Color(0xFFFF9800), isDark)),
              ],
            ),
            const SizedBox(height: 28),

            // Quick Actions
            Text('Quick Actions',
                style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 12),
            _buildQuickAction(
              icon: Icons.report_problem_rounded,
              label: 'Pending Reports',
              subtitle: 'Review user-submitted reports',
              color: Colors.orange,
              isDark: isDark,
              onTap: () {
                // Go to old reports functionality via safety queue in index 1
                _tabController.animateTo(1);
                setState(() => _postStatusFilter = 'Pending');
              },
            ),
            const SizedBox(height: 10),
            _buildQuickAction(
              icon: Icons.people_alt_rounded,
              label: 'Manage Users',
              subtitle: 'Promote or demote user accounts',
              color: const Color(0xFF0091D5),
              isDark: isDark,
              onTap: () => _tabController.animateTo(2),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E263D) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 4))
        ],
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value,
                    style: GoogleFonts.outfit(
                        fontSize: 22, fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87)),
                Text(label,
                    style: GoogleFonts.outfit(
                        fontSize: 12, color: isDark ? Colors.white38 : Colors.black45)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickAction({
    required IconData icon,
    required String label,
    required String subtitle,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E263D) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14,
                          color: isDark ? Colors.white : Colors.black87)),
                  Text(subtitle,
                      style: GoogleFonts.outfit(fontSize: 12,
                          color: isDark ? Colors.white38 : Colors.black45)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded, size: 14, color: isDark ? Colors.white24 : Colors.black26),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── POSTS TAB ───────────────────────────

  Widget _buildPostsTab(bool isDark) {
    return Column(
      children: [
        // Search + Filter
        Container(
          padding: const EdgeInsets.all(16),
          color: isDark ? const Color(0xFF1E263D) : Colors.white,
          child: Column(
            children: [
              // Search
              Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF2D3548) : const Color(0xFFF1F3F6),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TextField(
                  controller: _postSearchController,
                  onChanged: (_) => _applyPostFilter(),
                  style: GoogleFonts.outfit(color: isDark ? Colors.white : Colors.black87),
                  decoration: InputDecoration(
                    hintText: 'Search posts...',
                    hintStyle: GoogleFonts.outfit(color: isDark ? Colors.white38 : Colors.black38),
                    prefixIcon: Icon(Icons.search, color: isDark ? Colors.white38 : Colors.black38),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Status Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: ['All', 'Active', 'Pending', 'Completed', 'Deleted'].map((filter) {
                    final isSelected = _postStatusFilter == filter;
                    Color chipColor;
                    switch (filter) {
                      case 'Active': chipColor = Colors.green; break;
                      case 'Pending': chipColor = Colors.orange; break;
                      case 'Completed': chipColor = const Color(0xFF9C27B0); break;
                      case 'Deleted': chipColor = Colors.redAccent; break;
                      default: chipColor = AppTheme.primary;
                    }
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () { setState(() => _postStatusFilter = filter); _applyPostFilter(); },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: isSelected ? chipColor : chipColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(filter,
                              style: GoogleFonts.outfit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected ? Colors.white : chipColor)),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        // Posts list
        Expanded(
          child: _filteredPosts.isEmpty
              ? _buildEmptyState('No posts found')
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _filteredPosts.length,
                  itemBuilder: (context, index) {
                    return _buildPostModerationCard(_filteredPosts[index], isDark);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildPostModerationCard(Map<String, dynamic> post, bool isDark) {
    final status = post['status'] ?? 'active';
    final isCompleted = post['is_completed'] == true;

    Color statusColor;
    String statusLabel;
    if (isCompleted || status == 'completed') {
      statusColor = const Color(0xFF9C27B0); statusLabel = 'Completed';
    } else if (status == 'pending') {
      statusColor = Colors.orange; statusLabel = 'Pending';
    } else if (status == 'deleted') {
      statusColor = Colors.redAccent; statusLabel = 'Deleted';
    } else {
      statusColor = Colors.green; statusLabel = 'Active';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: isDark ? const Color(0xFF1E263D) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    post['content'] ?? 'Untitled',
                    style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14,
                        color: isDark ? Colors.white : Colors.black87),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8)),
                  child: Text(statusLabel,
                      style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            if (post['description'] != null && post['description'].toString().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(post['description'], maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(fontSize: 12, color: isDark ? Colors.white54 : Colors.black45)),
            ],
            if (post['deletion_reason'] != null) ...[
              const SizedBox(height: 4),
              Text('Reason: ${post['deletion_reason']}',
                  style: GoogleFonts.outfit(fontSize: 11, color: Colors.redAccent, fontStyle: FontStyle.italic)),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                // View button
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      final navigator = Navigator.of(context);
                      Future.delayed(const Duration(milliseconds: 50), () {
                        if (!mounted) return;
                        navigator.push(MaterialPageRoute(
                            builder: (_) => ItemDetailScreen(post: post)));
                      });
                    },
                    icon: const Icon(Icons.visibility_rounded, size: 14),
                    label: const Text('View'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      textStyle: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold),
                      side: BorderSide(color: isDark ? Colors.white24 : Colors.black26),
                      foregroundColor: isDark ? Colors.white70 : Colors.black54,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // Restore / Deactivate
                if (status == 'deleted')
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _updatePostStatus(post['id'], 'active'),
                      icon: const Icon(Icons.restore_rounded, size: 14),
                      label: const Text('Restore'),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green, foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          textStyle: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                    ),
                  )
                else if (status == 'active')
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _showDeleteDialog(post),
                      icon: const Icon(Icons.delete_sweep_rounded, size: 14),
                      label: const Text('Remove'),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange, foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          textStyle: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                    ),
                  )
                else if (status == 'pending')
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _updatePostStatus(post['id'], 'active'),
                      icon: const Icon(Icons.check_rounded, size: 14),
                      label: const Text('Approve'),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green, foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          textStyle: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                    ),
                  )
                else
                  const Expanded(child: SizedBox()),
                const SizedBox(width: 6),
                // Permanent Delete
                SizedBox(
                  height: 34,
                  child: ElevatedButton(
                    onPressed: () => _showPermanentDeleteDialog(post),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent.withValues(alpha: 0.1),
                        foregroundColor: Colors.redAccent, elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                    child: const Icon(Icons.delete_forever_rounded, size: 16),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── USERS TAB ───────────────────────────

  Widget _buildUsersTab(bool isDark) {
    if (_isLoadingUsers) {
      return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    }

    if (_allUsers.isEmpty) return _buildEmptyState('No users found');

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _allUsers.length,
      itemBuilder: (context, index) {
        return _buildUserCard(_allUsers[index], isDark);
      },
    );
  }

  Widget _buildUserCard(Map<String, dynamic> user, bool isDark) {
    final name = user['name'] ?? user['full_name'] ?? 'Unknown';
    final email = user['email'] ?? '';
    final role = user['role'] ?? 'user';
    final avatarUrl = user['avatar_url'];
    final isAdmin = role == 'admin';
    final joinedAt = user['created_at'] != null
        ? DateFormat.yMMMd().format(DateTime.parse(user['created_at']).toLocal())
        : 'Unknown';
    final karmaPoints = user['karma_points'] ?? 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: isDark ? const Color(0xFF1E263D) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            // Avatar
            CircleAvatar(
              radius: 24,
              backgroundColor: const Color(0xFFE3F2FD),
              backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
              child: avatarUrl == null
                  ? Text(
                      name.isNotEmpty ? name[0].toUpperCase() : '?',
                      style: const TextStyle(color: Color(0xFF0091D5), fontWeight: FontWeight.bold),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(name,
                            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14,
                                color: isDark ? Colors.white : Colors.black87),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                            color: isAdmin ? const Color(0xFF0091D5).withValues(alpha: 0.12) : Colors.grey.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6)),
                        child: Text(
                            isAdmin ? 'Admin' : 'User',
                            style: TextStyle(
                                fontSize: 10, fontWeight: FontWeight.bold,
                                color: isAdmin ? const Color(0xFF0091D5) : Colors.grey)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(email,
                      style: GoogleFonts.outfit(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.calendar_today_rounded, size: 10, color: isDark ? Colors.white24 : Colors.black26),
                      const SizedBox(width: 4),
                      Text('Joined $joinedAt',
                          style: GoogleFonts.outfit(fontSize: 10, color: isDark ? Colors.white38 : Colors.black38)),
                      const SizedBox(width: 10),
                      const Icon(Icons.star_rounded, size: 10, color: Colors.amber),
                      const SizedBox(width: 4),
                      Text('$karmaPoints karma',
                          style: GoogleFonts.outfit(fontSize: 10, color: isDark ? Colors.white38 : Colors.black38)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Action button
            Column(
              children: [
                if (!isAdmin)
                  ElevatedButton(
                    onPressed: () => _updateUserRole(user['id'], 'admin'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0091D5),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      textStyle: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Promote'),
                  )
                else
                  OutlinedButton(
                    onPressed: () => _updateUserRole(user['id'], 'user'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      textStyle: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold),
                      side: const BorderSide(color: Colors.redAccent),
                      foregroundColor: Colors.redAccent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Demote'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── HELPERS ───────────────────────────

  Widget _buildEmptyState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_rounded, size: 64, color: Colors.grey.withValues(alpha: 0.3)),
          const SizedBox(height: 16),
          Text(message, style: GoogleFonts.outfit(color: Colors.grey, fontSize: 15)),
        ],
      ),
    );
  }

  Future<void> _updatePostStatus(String postId, String status) async {
    try {
      await supabase.from('posts').update({'status': status}).eq('id', postId);
      await _loadAllPosts();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Post status updated to $status'),
          backgroundColor: status == 'active' ? Colors.green : Colors.orange,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _showDeleteDialog(Map<String, dynamic> post) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1E263D) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Remove Post?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('This will hide the post from public view.',
                style: GoogleFonts.outfit(fontSize: 13, color: Colors.grey)),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: InputDecoration(
                hintText: 'Reason for removal (optional)',
                hintStyle: GoogleFonts.outfit(fontSize: 13),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              await supabase.from('posts').update({
                'status': 'deleted',
                'deletion_reason': reasonController.text.trim().isNotEmpty
                    ? reasonController.text.trim() : 'Removed by admin',
              }).eq('id', post['id']);
              await _loadAllPosts();
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Post removed successfully'),
                  backgroundColor: Colors.orange,
                ));
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  void _showPermanentDeleteDialog(Map<String, dynamic> post) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1E263D) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            const SizedBox(width: 8),
            Text('Permanent Delete?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'This will permanently delete the post from the database. This action CANNOT be undone.',
          style: GoogleFonts.outfit(fontSize: 13, color: Colors.grey),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              await supabase.from('posts').delete().eq('id', post['id']);
              await _loadAllPosts();
              await _loadStats();
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Post permanently deleted'),
                  backgroundColor: Colors.redAccent,
                ));
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('Delete Forever'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateUserRole(String userId, String newRole) async {
    try {
      await supabase.from('users').update({'role': newRole}).eq('id', userId);
      await _loadUsers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(newRole == 'admin' ? '✅ User promoted to Admin' : 'User demoted to regular account'),
          backgroundColor: newRole == 'admin' ? Colors.green : Colors.orange,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }
}
