import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:geotransact_habit_tracker/utils/responsive.dart';
import 'package:geotransact_habit_tracker/providers/language_provider.dart';

class ReportCard extends StatelessWidget {
  final Map<String, dynamic> report;
  final VoidCallback onResolve;
  final VoidCallback? onBan;

  const ReportCard({
    super.key,
    required this.report,
    required this.onResolve,
    this.onBan,
  });

  @override
  Widget build(BuildContext context) {
    final bool isMobile = Responsive.isMobile(context);
    final severity = report['severity_score'] ?? 1;
    
    Color severityColor = Colors.green;
    String severityLabel = 'Low';
    if (severity >= 4) {
      severityColor = Colors.red;
      severityLabel = 'Critical';
    } else if (severity >= 3) {
      severityColor = Colors.orange;
      severityLabel = 'High';
    } else if (severity >= 2) {
      severityColor = Colors.amber;
      severityLabel = 'Medium';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E263D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: severityColor.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: severityColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  severityLabel.toUpperCase(),
                  style: GoogleFonts.outfit(
                    color: severityColor,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                report['created_at'] != null 
                  ? report['created_at'].toString().split('T')[0] 
                  : 'Recent',
                style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            report['reason'] ?? 'Flagged Content',
            style: GoogleFonts.outfit(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Reporter: ${report['reporter']?['name'] ?? 'System'}',
            style: GoogleFonts.outfit(color: Colors.white54, fontSize: 13),
          ),
          
          if (!isMobile) ...[
            const SizedBox(height: 8),
            Text(
              'Detailed Description: ${report['description'] ?? 'No additional details provided.'}',
              style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12),
            ),
          ],
          
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44, // Touch optimization
                  child: ElevatedButton(
                    onPressed: onResolve,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.withOpacity(0.1),
                      foregroundColor: Colors.green,
                      elevation: 0,
                      shape: RoundedRectangle_circular(12),
                    ),
                    child: Text(L10n.translate(context, en: 'Resolve', tl: 'I-resolve')),
                  ),
                ),
              ),
              if (onBan != null) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 44, // Touch optimization
                    child: ElevatedButton(
                      onPressed: onBan,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.withOpacity(0.1),
                        foregroundColor: Colors.red,
                        elevation: 0,
                        shape: RoundedRectangle_circular(12),
                      ),
                      child: Text(L10n.translate(context, en: 'Ban User', tl: 'Ban ang User')),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // Helper for circular border radius since I might not have access to some utils
  RoundedRectangleBorder RoundedRectangle_circular(double radius) {
    return RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
  }
}
