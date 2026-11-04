import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  final supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _reports = [];
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _fetchReports();
  }

  Future<void> _fetchReports() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      // Fetch reports without joins to avoid missing foreign key errors
      final reportsData = await supabase
          .from('user_reports')
          .select()
          .order('created_at', ascending: false);

      final List<Map<String, dynamic>> fullReports = [];
      
      for (var report in reportsData) {
        final reporterId = report['reporter_id'];
        final reportedId = report['reported_user_id'];
        
        Map<String, dynamic>? reporterData;
        Map<String, dynamic>? reportedData;

        if (reporterId != null) {
          reporterData = await supabase.from('users').select('name, avatar_url').eq('id', reporterId).maybeSingle();
        }
        
        if (reportedId != null) {
          reportedData = await supabase.from('users').select('name, avatar_url').eq('id', reportedId).maybeSingle();
        }

        fullReports.add({
          ...report,
          'reporter': reporterData,
          'reported': reportedData,
          'report_id': report['report_id'] ?? report['id'], // Handle varying PK names
        });
      }

      if (!mounted) return;
      setState(() {
        _reports = fullReports;
        _isLoading = false;
        _loadError = null;
      });
    } catch (e) {
      debugPrint('Error fetching reports: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = e.toString();
        });
      }
    }
  }

  Future<void> _updateStatus(String reportId, String newStatus) async {
    try {
      await supabase
          .from('user_reports')
          .update({'status': newStatus})
          .eq('report_id', reportId);
      _fetchReports();
    } catch (e) {
      debugPrint('Error updating report: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    }

    return Column(
      children: [
        if (_loadError != null)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, color: Colors.redAccent, size: 40),
                    const SizedBox(height: 12),
                    Text(
                      'Could not load reports: $_loadError',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(color: Colors.redAccent),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _fetchReports, child: const Text('Retry')),
                  ],
                ),
              ),
            ),
          )
        else if (_reports.isEmpty)
          Expanded(child: _buildEmptyState(isDark))
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(24),
              itemCount: _reports.length,
              itemBuilder: (context, index) => _buildReportCard(_reports[index], isDark),
            ),
          ),
      ],
    );
  }

  Widget _buildReportCard(Map<String, dynamic> report, bool isDark) {
    final reporter = report['reporter'] as Map<String, dynamic>?;
    final reported = report['reported'] as Map<String, dynamic>?;
    final createdAt = DateTime.parse(report['created_at']).toLocal();
    final status = report['status'] ?? 'Pending';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E263D) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildStatusBadge(status),
              Text(
                '${createdAt.month}/${createdAt.day} ${createdAt.hour}:${createdAt.minute}',
                style: GoogleFonts.outfit(fontSize: 12, color: isDark ? Colors.white38 : Colors.black38),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          // Reporter and Reported User Info
          Row(
            children: [
              _buildUserMini(reporter?['name'] ?? 'Unknown', reporter?['avatar_url'], 'Reporter', isDark),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Icon(Icons.arrow_forward_rounded, size: 16, color: Colors.redAccent),
              ),
              _buildUserMini(reported?['name'] ?? 'Unknown', reported?['avatar_url'], 'Reported', isDark),
            ],
          ),
          
          const Divider(height: 32),
          
          Text(
            'REASON',
            style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.redAccent, letterSpacing: 1.1),
          ),
          const SizedBox(height: 4),
          Text(
            report['reason_category'] ?? 'No category',
            style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
          ),
          const SizedBox(height: 12),
          
          Text(
            'DESCRIPTION',
            style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.bold, color: isDark ? Colors.white38 : Colors.black38, letterSpacing: 1.1),
          ),
          const SizedBox(height: 4),
          Text(
            report['description']?.isEmpty == true ? 'No details provided' : report['description'],
            style: GoogleFonts.outfit(fontSize: 14, color: isDark ? Colors.white70 : Colors.black54),
          ),
          
          const SizedBox(height: 20),
          
          Row(
            children: [
              if (status == 'Pending')
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _updateStatus(report['report_id'], 'Reviewed'),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                    child: const Text('Mark Reviewed'),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _updateStatus(report['report_id'], 'Resolved'),
                  child: const Text('Resolve'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUserMini(String name, String? avatarUrl, String label, bool isDark) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                child: avatarUrl == null ? const Icon(Icons.person, size: 12) : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          Text(label, style: GoogleFonts.outfit(fontSize: 10, color: isDark ? Colors.white38 : Colors.black38)),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color = Colors.orange;
    if (status == 'Reviewed') color = Colors.blue;
    if (status == 'Resolved') color = Colors.green;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        status.toUpperCase(),
        style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle_outline_rounded, size: 64, color: isDark ? Colors.white12 : Colors.black12),
          const SizedBox(height: 16),
          Text('All clear! No pending reports.', style: GoogleFonts.outfit(color: isDark ? Colors.white38 : Colors.black38)),
        ],
      ),
    );
  }
}
