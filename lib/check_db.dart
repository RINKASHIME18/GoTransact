import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  print('--- STARTING DB CHECK ---');
  final supabase = SupabaseClient(
    'https://sacszfthnvhzueflvtsz.supabase.co',
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNhY3N6ZnRobnZoenVlZmx2dHN6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI0NjQ3NTYsImV4cCI6MjA4ODA0MDc1Nn0.4HrmdPKBCu1OJXMA0wQ2DQZfVjq1awEIsHmPKk40sSM',
  );

  try {
    print('Testing posts table...');
    final response = await supabase.from('posts').select().limit(1);
    if (response.isNotEmpty) {
      print('Columns in posts: ${response.first.keys.toList()}');
    } else {
      print('Posts table is empty.');
    }
    
    print('Testing users table...');
    final responseUsers = await supabase.from('users').select().limit(1);
    if (responseUsers.isNotEmpty) {
      print('Columns in users: ${responseUsers.first.keys.toList()}');
    } else {
      print('Users table is empty.');
    }
  } catch (e) {
    print('DATABASE ERROR: $e');
  }
  print('--- END DB CHECK ---');
}
