import 'package:flutter/material.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Column(
        children: [
          const SizedBox(height: 10),
          Center(
            child: Text(
              'HISTORY',
              style: GoogleFonts.outfit(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _buildHistoryCard(
                  type: 'SWAPS',
                  typeColor: const Color(0xFFC5CE3D),
                  itemLeft: 'STAPLER',
                  itemRight: 'BALLPEN',
                  userLeft: 'Mark',
                  userRight: 'Stephen',
                  location: 'San Nicholas III Molino, Bacoor Cavite',
                  time: 'February 28 at 2:34 PM',
                  isSwap: true,
                ),
                _buildHistoryCard(
                  type: 'SALE',
                  typeColor: const Color(0xFF42A5F5),
                  itemLeft: 'BUYER',
                  itemRight: 'PENCIL',
                  userLeft: 'Mark',
                  userRight: 'Lolotang',
                  location: 'Kabog Mo To St, Isuna Carlos',
                  time: 'February 27 at 3:30 PM',
                  isSwap: false,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard({
    required String type,
    required Color typeColor,
    required String itemLeft,
    required String itemRight,
    required String userLeft,
    required String userRight,
    required String location,
    required String time,
    required bool isSwap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2108),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Text(type, style: GoogleFonts.outfit(color: typeColor, fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Column(children: [
                const CircleAvatar(radius: 25, backgroundImage: NetworkImage('https://i.pravatar.cc/150?u=1')),
                const SizedBox(height: 4),
                Text(userLeft, style: const TextStyle(color: Colors.white, fontSize: 12)),
              ]),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(itemLeft, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    const SizedBox(width: 10),
                    Icon(isSwap ? Icons.swap_horiz : Icons.currency_ruble, color: Colors.white70, size: 24),
                    const SizedBox(width: 10),
                    Text(itemRight, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                  ],
                ),
              ),
              Column(children: [
                const CircleAvatar(radius: 25, backgroundImage: NetworkImage('https://i.pravatar.cc/150?u=2')),
                const SizedBox(height: 4),
                Text(userRight, style: const TextStyle(color: Colors.white, fontSize: 12)),
              ]),
            ],
          ),
          const SizedBox(height: 12),
          Text('$location  $time', style: const TextStyle(color: Colors.white70, fontSize: 8)),
        ],
      ),
    );
  }
}
