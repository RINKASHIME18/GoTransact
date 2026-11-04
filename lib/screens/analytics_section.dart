import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

// ─────────────────────────── DATA MODELS ───────────────────────────

class _MonthlyStat {
  final String month;
  final int swaps;
  final int sales;
  _MonthlyStat(this.month, this.swaps, this.sales);
}

class _TopUser {
  final String name;
  final int swaps;
  final int sales;
  final int trust;
  _TopUser(this.name, this.swaps, this.sales, this.trust);
  int get total => swaps + sales;
}

// ─────────────────────────── WIDGET ───────────────────────────

class AnalyticsSection extends StatefulWidget {
  const AnalyticsSection({super.key});
  @override
  State<AnalyticsSection> createState() => _AnalyticsSectionState();
}

class _AnalyticsSectionState extends State<AnalyticsSection> {
  final supabase = Supabase.instance.client;

  // Month picker
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  // Summary cards
  int _swaps = 0, _sales = 0, _failed = 0;
  double _swapsPct = 0, _salesPct = 0, _failedPct = 0;

  // Chart toggle: 0=Both 1=Swaps 2=Sales
  int _chartMode = 0;
  List<_MonthlyStat> _monthlyStats = [];

  // Donut data
  int _completed = 0, _pending = 0, _cancelled = 0, _flagged = 0;

  // Top performers
  List<_TopUser> _topUsers = [];

  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    await Future.wait([_loadSummary(), _loadMonthlyChart(), _loadDonut(), _loadTopUsers()]);
    if (mounted) setState(() => _isLoading = false);
  }

  String _monthKey(DateTime d) => DateFormat('yyyy-MM').format(d);

  Future<void> _loadSummary() async {
    try {
      final cur = _selectedMonth;
      final prev = DateTime(cur.year, cur.month - 1);

      Future<int> fetch(DateTime m, String type) async {
        final res = await supabase
            .from('transactions')
            .select('id, posts!inner(is_swap, is_sale)')
            .eq(type == 'swap' ? 'posts.is_swap' : 'posts.is_sale', true)
            .gte('completed_at', _monthKey(m) + '-01')
            .lt('completed_at', _monthKey(DateTime(m.year, m.month + 1)) + '-01')
            .count(CountOption.exact);
        return res.count;
      }

      Future<int> fetchFailed(DateTime m) async {
        final res = await supabase
            .from('posts')
            .select('id')
            .eq('status', 'cancelled')
            .gte('created_at', _monthKey(m) + '-01')
            .lt('created_at', _monthKey(DateTime(m.year, m.month + 1)) + '-01')
            .count(CountOption.exact);
        return res.count;
      }

      final results = await Future.wait([
        fetch(cur, 'swap'), fetch(prev, 'swap'),
        fetch(cur, 'sale'), fetch(prev, 'sale'),
        fetchFailed(cur), fetchFailed(prev),
      ]);

      double pct(int c, int p) => p == 0 ? 0 : ((c - p) / p * 100);

      if (mounted) {
        setState(() {
          _swaps = results[0];
          _sales = results[2];
          _failed = results[4];
          _swapsPct = pct(results[0], results[1]);
          _salesPct = pct(results[2], results[3]);
          _failedPct = pct(results[4], results[5]);
        });
      }
    } catch (e) {
      debugPrint('Analytics summary error: $e');
      if (mounted) setState(() => _loadError ??= 'Summary metrics: $e');
    }
  }

  Future<void> _loadMonthlyChart() async {
    try {
      final months = List.generate(6, (i) {
        final now = DateTime.now();
        return DateTime(now.year, now.month - (5 - i));
      });

      final stats = <_MonthlyStat>[];
      for (final m in months) {
        final key = _monthKey(m);
        final next = _monthKey(DateTime(m.year, m.month + 1));
        
        final swapData = await supabase
            .from('transactions')
            .select('id, posts!inner(is_swap)')
            .eq('posts.is_swap', true)
            .gte('completed_at', '$key-01')
            .lt('completed_at', '$next-01')
            .count(CountOption.exact);
            
        final saleData = await supabase
            .from('transactions')
            .select('id, posts!inner(is_sale)')
            .eq('posts.is_sale', true)
            .gte('completed_at', '$key-01')
            .lt('completed_at', '$next-01')
            .count(CountOption.exact);

        stats.add(_MonthlyStat(DateFormat('MMM').format(m), swapData.count, saleData.count));
      }
      if (mounted) {
        setState(() => _monthlyStats = stats);
      }
    } catch (e) {
      debugPrint('Monthly chart error: $e');
      if (mounted) setState(() => _monthlyStats = []);
      if (mounted) setState(() => _loadError ??= 'Monthly chart: $e');
    }
  }

  Future<void> _loadDonut() async {
    try {
      final m = _selectedMonth;
      final key = _monthKey(m);
      final next = _monthKey(DateTime(m.year, m.month + 1));

      Future<int> count(String status) async {
        final r = await supabase.from('posts').select('id').eq('status', status)
            .gte('created_at', '$key-01').lt('created_at', '$next-01')
            .count(CountOption.exact);
        return r.count;
      }

      final results = await Future.wait([count('completed'), count('pending'), count('cancelled'), count('deleted')]);
      if (mounted) {
        setState(() {
          _completed = results[0];
          _pending = results[1];
          _cancelled = results[2];
          _flagged = results[3];
        });
      }
    } catch (e) {
      debugPrint('Donut error: $e');
      if (mounted) setState(() => _loadError ??= 'Status breakdown: $e');
    }
  }

  Future<void> _loadTopUsers() async {
    try {
      final m = _selectedMonth;
      final key = _monthKey(m);
      final next = _monthKey(DateTime(m.year, m.month + 1));

      // Query actual completed transactions
      final txData = await supabase
          .from('transactions')
          .select('seller_id, post_id')
          .gte('completed_at', '$key-01')
          .lt('completed_at', '$next-01');

      final txs = List<Map<String, dynamic>>.from(txData);
      final sellerIds = txs.map((tx) => tx['seller_id'] as String?).whereType<String>().toSet();
      final postIds = txs.map((tx) => tx['post_id'] as String?).whereType<String>().toSet();
      final userRows = sellerIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await supabase.from('users').select('id, name, trust_score').inFilter('id', sellerIds.toList()),
            );
      final postRows = postIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await supabase.from('posts').select('id, is_swap, is_sale').inFilter('id', postIds.toList()),
            );
      final usersById = {for (final row in userRows) row['id'] as String: row};
      final postsById = {for (final row in postRows) row['id'] as String: row};
      final map = <String, Map<String, dynamic>>{};

      for (final tx in txs) {
        final sellerId = tx['seller_id'] as String? ?? '';
        if (sellerId.isEmpty) continue;

        final seller = usersById[sellerId] ?? {};
        final post = postsById[tx['post_id']] ?? {};
        
        final name = seller['name']?.toString() ?? 'User';
        final trust = (seller['trust_score'] as num?)?.toInt() ?? 100;
        final isSwap = post['is_swap'] == true;
        final isSale = post['is_sale'] == true;

        map.putIfAbsent(sellerId, () => {
          'name': name,
          'trust': trust,
          'swaps': 0,
          'sales': 0,
        });

        if (isSwap) map[sellerId]!['swaps'] = (map[sellerId]!['swaps'] as int) + 1;
        if (isSale) map[sellerId]!['sales'] = (map[sellerId]!['sales'] as int) + 1;
      }

      final sorted = map.values.toList()
        ..sort((a, b) => ((b['swaps'] as int) + (b['sales'] as int))
            .compareTo((a['swaps'] as int) + (a['sales'] as int)));

      if (mounted) {
        setState(() {
          _topUsers = sorted.take(5).map((u) => _TopUser(
            u['name'],
            u['swaps'],
            u['sales'],
            u['trust'],
          )).toList();
        });
      }
    } catch (e) {
      debugPrint('Top users error: $e');
      if (mounted) setState(() => _topUsers = []);
      if (mounted) setState(() => _loadError ??= 'Top performers: $e');
    }
  }

  Future<void> _exportCSV() async {
    final header = 'Month,Swaps,Sales\n';
    final rows = _monthlyStats.map((s) => '${s.month},${s.swaps},${s.sales}').join('\n');
    final csv = header + rows;
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/geotransact_analytics_${_monthKey(_selectedMonth)}.csv');
      await file.writeAsString(csv);
      await Share.shareXFiles([XFile(file.path)], text: 'GeoTransact Monthly Analytics');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  // ─────────────────────────── BUILD ───────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTopBar(),
          if (_loadError != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.redAccent.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.redAccent.withOpacity(0.25)),
              ),
              child: Text(
                'Some analytics data could not be loaded: $_loadError',
                style: const TextStyle(color: Colors.redAccent),
              ),
            ),
          ],
          const SizedBox(height: 24),
          _buildSummaryCards(),
          const SizedBox(height: 28),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: _buildBarChart()),
              const SizedBox(width: 24),
              Expanded(flex: 2, child: _buildDonutChart()),
            ],
          ),
          const SizedBox(height: 28),
          _buildTopPerformers(),
        ],
      ),
    );
  }

  // ─── Top Bar ───

  Widget _buildTopBar() {
    return Row(
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Monthly Analytics', style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
          Text('Swap & sale performance overview', style: GoogleFonts.outfit(fontSize: 13, color: Colors.white38)),
        ]),
        const Spacer(),
        _buildMonthPicker(),
        const SizedBox(width: 16),
        _buildExportButton(),
      ],
    );
  }

  Widget _buildMonthPicker() {
    return InkWell(
      onTap: _pickMonth,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF1E263D),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(children: [
          const Icon(Icons.calendar_month_rounded, color: AppTheme.primary, size: 16),
          const SizedBox(width: 8),
          Text(DateFormat('MMMM yyyy').format(_selectedMonth),
              style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(width: 8),
          const Icon(Icons.expand_more_rounded, color: Colors.white38, size: 16),
        ]),
      ),
    );
  }

  Future<void> _pickMonth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      builder: (ctx, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(primary: AppTheme.primary, onPrimary: Colors.black, surface: Color(0xFF1E263D)),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _selectedMonth = DateTime(picked.year, picked.month));
      _loadAll();
    }
  }

  Widget _buildExportButton() {
    return ElevatedButton.icon(
      onPressed: _exportCSV,
      icon: const Icon(Icons.download_rounded, size: 16),
      label: Text('Export CSV', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13)),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppTheme.primary.withOpacity(0.15),
        foregroundColor: AppTheme.primary,
        side: BorderSide(color: AppTheme.primary.withOpacity(0.3)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 0,
      ),
    );
  }

  // ─── Summary Cards ───

  Widget _buildSummaryCards() {
    return Row(children: [
      _buildSummaryCard('Successful Swaps', _swaps, _swapsPct, Icons.swap_horiz_rounded, Colors.cyan),
      const SizedBox(width: 16),
      _buildSummaryCard('Successful Sales', _sales, _salesPct, Icons.storefront_rounded, Colors.green),
      const SizedBox(width: 16),
      _buildSummaryCard('Cancelled Listings', _failed, _failedPct, Icons.cancel_outlined, Colors.redAccent),
      const SizedBox(width: 16),
      _buildSummaryCard('Total Volume', _swaps + _sales, _swapsPct + _salesPct, Icons.bar_chart_rounded, Colors.purple),
    ]);
  }

  Widget _buildSummaryCard(String label, int value, double pct, IconData icon, Color color) {
    final isPos = pct >= 0;
    final pctStr = '${isPos ? '▲' : '▼'} ${pct.abs().toStringAsFixed(1)}% from last month';
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF1E263D),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.05)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 16),
          Text('$value', style: GoogleFonts.outfit(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
          Text(label, style: GoogleFonts.outfit(fontSize: 12, color: Colors.white38)),
          const SizedBox(height: 8),
          Text(pctStr, style: GoogleFonts.outfit(fontSize: 11, color: pct >= 0 ? Colors.greenAccent : Colors.redAccent, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }

  // ─── Bar Chart ───

  Widget _buildBarChart() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: const Color(0xFF1E263D), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('6-Month Trend', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
          const Spacer(),
          _chartToggle(0, 'Both'),
          const SizedBox(width: 8),
          _chartToggle(1, 'Swaps'),
          const SizedBox(width: 8),
          _chartToggle(2, 'Sales'),
        ]),
        const SizedBox(height: 24),
        SizedBox(
          height: 220,
          child: _monthlyStats.isEmpty
              ? Center(
                  child: Text(
                    _loadError == null ? 'No data' : 'Chart data unavailable',
                    style: const TextStyle(color: Colors.white38),
                  ),
                )
              : BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    maxY: _monthlyStats.map((s) => (s.swaps + s.sales).toDouble()).reduce((a, b) => a > b ? a : b) + 10,
                    barTouchData: BarTouchData(enabled: true),
                    titlesData: FlTitlesData(
                      leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28, getTitlesWidget: (v, _) => Text('${v.toInt()}', style: const TextStyle(color: Colors.white38, fontSize: 10)))),
                      bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i < 0 || i >= _monthlyStats.length) return const SizedBox();
                        return Padding(padding: const EdgeInsets.only(top: 6), child: Text(_monthlyStats[i].month, style: const TextStyle(color: Colors.white54, fontSize: 11)));
                      })),
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    ),
                    gridData: FlGridData(show: true, drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: Colors.white.withOpacity(0.05), strokeWidth: 1)),
                    borderData: FlBorderData(show: false),
                    barGroups: List.generate(_monthlyStats.length, (i) {
                      final s = _monthlyStats[i];
                      return BarChartGroupData(x: i, barRods: [
                        if (_chartMode == 0 || _chartMode == 1)
                          BarChartRodData(toY: s.swaps.toDouble(), color: AppTheme.primary, width: _chartMode == 0 ? 10 : 18, borderRadius: const BorderRadius.vertical(top: Radius.circular(6))),
                        if (_chartMode == 0 || _chartMode == 2)
                          BarChartRodData(toY: s.sales.toDouble(), color: Colors.green, width: _chartMode == 0 ? 10 : 18, borderRadius: const BorderRadius.vertical(top: Radius.circular(6))),
                      ], barsSpace: 4);
                    }),
                  ),
                ),
        ),
        const SizedBox(height: 16),
        Row(children: [
          _legend(AppTheme.primary, 'Swaps'),
          const SizedBox(width: 16),
          _legend(Colors.green, 'Sales'),
        ]),
      ]),
    );
  }

  Widget _chartToggle(int mode, String label) {
    final active = _chartMode == mode;
    return InkWell(
      onTap: () => setState(() => _chartMode = mode),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? AppTheme.primary.withOpacity(0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? AppTheme.primary.withOpacity(0.4) : Colors.white12),
        ),
        child: Text(label, style: GoogleFonts.outfit(fontSize: 11, color: active ? AppTheme.primary : Colors.white38, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _legend(Color color, String label) {
    return Row(children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
    ]);
  }

  // ─── Donut Chart ───

  Widget _buildDonutChart() {
    final total = _completed + _pending + _cancelled + _flagged;
    final sections = [
      PieChartSectionData(value: _completed.toDouble(), color: Colors.green, title: '', radius: 50),
      PieChartSectionData(value: _pending.toDouble(),   color: Colors.amber,  title: '', radius: 50),
      PieChartSectionData(value: _cancelled.toDouble(), color: Colors.orange, title: '', radius: 50),
      PieChartSectionData(value: _flagged.toDouble(),   color: Colors.red,    title: '', radius: 50),
    ];

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: const Color(0xFF1E263D), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Status Breakdown', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
        Text(DateFormat('MMMM yyyy').format(_selectedMonth), style: GoogleFonts.outfit(fontSize: 11, color: Colors.white38)),
        const SizedBox(height: 20),
        SizedBox(
          height: 180,
          child: total == 0
              ? Center(
                  child: Text(
                    _loadError == null ? 'No data' : 'Status data unavailable',
                    style: const TextStyle(color: Colors.white38),
                  ),
                )
              : Stack(alignment: Alignment.center, children: [
                  PieChart(PieChartData(sections: sections, centerSpaceRadius: 50, sectionsSpace: 3, startDegreeOffset: -90)),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$total', style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                    Text('Total', style: GoogleFonts.outfit(fontSize: 11, color: Colors.white38)),
                  ]),
                ]),
        ),
        const SizedBox(height: 20),
        _donutLegend(Colors.green, 'Completed', _completed, total),
        const SizedBox(height: 8),
        _donutLegend(Colors.amber, 'Pending', _pending, total),
        const SizedBox(height: 8),
        _donutLegend(Colors.orange, 'Cancelled', _cancelled, total),
        const SizedBox(height: 8),
        _donutLegend(Colors.red, 'Flagged', _flagged, total),
      ]),
    );
  }

  Widget _donutLegend(Color color, String label, int value, int total) {
    final pct = total == 0 ? 0 : (value / total * 100).toStringAsFixed(0);
    return Row(children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 8),
      Expanded(child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12))),
      Text('$value', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
      const SizedBox(width: 6),
      Text('($pct%)', style: const TextStyle(color: Colors.white38, fontSize: 11)),
    ]);
  }

  // ─── Top Performers ───

  Widget _buildTopPerformers() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: const Color(0xFF1E263D), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Top Performers', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(width: 8),
          Text(DateFormat('MMMM yyyy').format(_selectedMonth), style: GoogleFonts.outfit(fontSize: 11, color: Colors.white38)),
        ]),
        const SizedBox(height: 16),
        // Header row
        Row(children: [
          const SizedBox(width: 32),
          _th('Username', flex: 3),
          _th('Swaps'),
          _th('Sales'),
          _th('Trust'),
          _th('Total'),
        ]),
        const SizedBox(height: 8),
        const Divider(color: Colors.white10),
        const SizedBox(height: 4),
        if (_topUsers.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                _loadError == null ? 'No activity this month' : 'Top performers unavailable',
                style: const TextStyle(color: Colors.white38),
              ),
            ),
          )
        else
          ..._topUsers.asMap().entries.map((e) => _buildPerformerRow(e.key, e.value)),
      ]),
    );
  }

  Widget _th(String label, {int flex = 1}) {
    return Expanded(flex: flex, child: Text(label, style: GoogleFonts.outfit(fontSize: 11, color: Colors.white38, fontWeight: FontWeight.w600)));
  }

  Widget _buildPerformerRow(int rank, _TopUser user) {
    final rankColors = [Colors.amber, Colors.white54, Colors.orange, Colors.white24, Colors.white24];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        SizedBox(width: 32, child: Text('${rank + 1}', style: TextStyle(color: rankColors[rank], fontWeight: FontWeight.bold, fontSize: 13))),
        Expanded(flex: 3, child: Row(children: [
          CircleAvatar(radius: 14, backgroundColor: AppTheme.primary.withOpacity(0.1), child: Text(user.name[0], style: const TextStyle(color: AppTheme.primary, fontSize: 12, fontWeight: FontWeight.bold))),
          const SizedBox(width: 10),
          Text(user.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
        ])),
        _td('${user.swaps}', AppTheme.primary),
        _td('${user.sales}', Colors.green),
        _td('${user.trust}%', user.trust > 70 ? Colors.greenAccent : Colors.orange),
        _td('${user.total}', Colors.white),
      ]),
    );
  }

  Widget _td(String val, Color color) {
    return Expanded(child: Text(val, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13)));
  }
}
