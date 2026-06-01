import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';

class MeetupRadarWidget extends StatefulWidget {
  final String chatId; // post_id used as chat session key
  final String partnerId;
  final String partnerName;
  final VoidCallback onCancel;

  const MeetupRadarWidget({
    super.key,
    required this.chatId,
    required this.partnerId,
    required this.partnerName,
    required this.onCancel,
  });

  @override
  State<MeetupRadarWidget> createState() => _MeetupRadarWidgetState();
}

class _MeetupRadarWidgetState extends State<MeetupRadarWidget>
    with TickerProviderStateMixin {
  final supabase = Supabase.instance.client;
  final mapController = MapController();

  LatLng? _myLocation;
  LatLng? _partnerLocation;
  double? _distanceMeters;
  Timer? _locationTimer;
  Timer? _expiryTimer;
  StreamSubscription? _partnerSub;
  late AnimationController _pulseController;

  static const double _autoCloseMeterThreshold = 5.0;
  static const Duration _sessionExpiry = Duration(hours: 1);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _startLocationStreaming();
    _subscribeToPartnerLocation();
    _startExpiryTimer();
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    _expiryTimer?.cancel();
    _partnerSub?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _startLocationStreaming() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    _pushMyLocation(); // immediate first push
    _locationTimer = Timer.periodic(const Duration(seconds: 5), (_) => _pushMyLocation());
  }

  Future<void> _pushMyLocation() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      final myId = supabase.auth.currentUser?.id;
      if (myId == null) return;

      // Upsert my location into meetup_sessions table
      await supabase.from('meetup_sessions').upsert({
        'chat_id': widget.chatId,
        'user_id': myId,
        'lat': pos.latitude,
        'lng': pos.longitude,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'chat_id,user_id');

      if (mounted) {
        final myLatLng = LatLng(pos.latitude, pos.longitude);
        setState(() => _myLocation = myLatLng);
        _recalcDistance();
      }
    } catch (e) {
      debugPrint('Location push error: $e');
    }
  }

  void _subscribeToPartnerLocation() {
    _partnerSub = supabase
        .from('meetup_sessions')
        .stream(primaryKey: ['chat_id', 'user_id'])
        .listen((rows) {
          final partnerRow = rows.firstWhere(
            (r) => r['user_id'] == widget.partnerId && r['chat_id'] == widget.chatId,
            orElse: () => {},
          );
          if (partnerRow.isNotEmpty && mounted) {
            final lat = (partnerRow['lat'] as num).toDouble();
            final lng = (partnerRow['lng'] as num).toDouble();
            setState(() => _partnerLocation = LatLng(lat, lng));
            _recalcDistance();
            _checkProximity();
          }
        });
  }

  void _recalcDistance() {
    if (_myLocation == null || _partnerLocation == null) return;
    final dist = const Distance().as(
      LengthUnit.Meter,
      _myLocation!,
      _partnerLocation!,
    );
    setState(() => _distanceMeters = dist);
  }

  void _checkProximity() {
    if (_distanceMeters != null && _distanceMeters! <= _autoCloseMeterThreshold) {
      _cancelMeetup(reason: 'arrived');
    }
  }

  void _startExpiryTimer() {
    _expiryTimer = Timer(_sessionExpiry, () => _cancelMeetup(reason: 'expired'));
  }

  Future<void> _cancelMeetup({String reason = 'manual'}) async {
    final myId = supabase.auth.currentUser?.id;
    try {
      // Set meeting_active = false on the chat session record
      await supabase.from('chat_sessions').update({
        'meeting_active': false,
        'meetup_cancelled_at': DateTime.now().toIso8601String(),
        'meetup_cancel_reason': reason,
      }).eq('chat_id', widget.chatId);

      // Remove location rows for privacy
      if (myId != null) {
        await supabase
            .from('meetup_sessions')
            .delete()
            .eq('chat_id', widget.chatId);
      }
    } catch (e) {
      debugPrint('Cancel meetup error: $e');
    }
    if (mounted) widget.onCancel();
  }

  String _formatDistance(double meters) {
    if (meters >= 1000) return '${(meters / 1000).toStringAsFixed(1)} km';
    return '${meters.toStringAsFixed(0)} m';
  }

  LatLng _midpoint() {
    if (_myLocation == null && _partnerLocation == null) return const LatLng(14.5995, 120.9842);
    if (_myLocation == null) return _partnerLocation!;
    if (_partnerLocation == null) return _myLocation!;
    return LatLng(
      (_myLocation!.latitude + _partnerLocation!.latitude) / 2,
      (_myLocation!.longitude + _partnerLocation!.longitude) / 2,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D1117) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.primary.withOpacity(0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withOpacity(0.15),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppTheme.primary.withOpacity(0.2),
                  AppTheme.primary.withOpacity(0.05),
                ],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, child) => Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: Colors.greenAccent,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.greenAccent.withOpacity(_pulseController.value * 0.8),
                          blurRadius: 8,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'LIVE MEETUP RADAR',
                  style: GoogleFonts.outfit(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    letterSpacing: 1.5,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => _showCancelConfirm(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.red.withOpacity(0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cancel_outlined, color: Colors.red, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          'Cancel Meetup',
                          style: GoogleFonts.outfit(
                            color: Colors.red,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Map
          SizedBox(
            height: 220,
            child: ClipRRect(
              borderRadius: BorderRadius.zero,
              child: _myLocation == null
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CircularProgressIndicator(color: AppTheme.primary),
                          const SizedBox(height: 12),
                          Text(
                            'Acquiring GPS signal...',
                            style: GoogleFonts.outfit(color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  : FlutterMap(
                      mapController: mapController,
                      options: MapOptions(
                        initialCenter: _midpoint(),
                        initialZoom: 15.0,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.geotransact.app',
                        ),
                        MarkerLayer(
                          markers: [
                            if (_myLocation != null)
                              Marker(
                                point: _myLocation!,
                                width: 50,
                                height: 50,
                                child: _buildMarker(
                                  color: const Color(0xFF2979FF),
                                  icon: Icons.person_pin_circle_rounded,
                                  label: 'You',
                                ),
                              ),
                            if (_partnerLocation != null)
                              Marker(
                                point: _partnerLocation!,
                                width: 50,
                                height: 50,
                                child: _buildMarker(
                                  color: Colors.red,
                                  icon: Icons.person_pin_circle_rounded,
                                  label: widget.partnerName.split(' ').first,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),

          // Distance & stats row
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    _buildStatChip(
                      icon: Icons.near_me_rounded,
                      label: _distanceMeters != null
                          ? _formatDistance(_distanceMeters!)
                          : '---',
                      sublabel: 'Distance',
                      color: AppTheme.primary,
                    ),
                    const SizedBox(width: 12),
                    _buildStatChip(
                      icon: Icons.person_rounded,
                      label: 'You',
                      sublabel: 'Blue marker',
                      color: const Color(0xFF2979FF),
                    ),
                    const SizedBox(width: 12),
                    _buildStatChip(
                      icon: Icons.person_rounded,
                      label: widget.partnerName.split(' ').first,
                      sublabel: 'Red marker',
                      color: Colors.red,
                    ),
                  ],
                ),
                if (_distanceMeters != null && _distanceMeters! <= 50) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.green.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.green.withOpacity(0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, color: Colors.green, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'You\'re very close! Look around for ${widget.partnerName.split(' ').first}.',
                            style: GoogleFonts.outfit(
                              color: Colors.green,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  '🔒 Location is only shared for this chat session. Auto-expires in 1 hour.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 10,
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMarker({required Color color, required IconData icon, required String label}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 36),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: GoogleFonts.outfit(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  Widget _buildStatChip({
    required IconData icon,
    required String label,
    required String sublabel,
    required Color color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 4),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isDark ? Colors.white : Colors.black87,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              sublabel,
              style: GoogleFonts.outfit(fontSize: 9, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  void _showCancelConfirm() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E263D),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Cancel Meetup?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        content: Text(
          'This will immediately stop GPS sharing for both you and ${widget.partnerName}. The radar will close.',
          style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Keep Active'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _cancelMeetup(reason: 'manual');
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Cancel Meetup'),
          ),
        ],
      ),
    );
  }
}
