import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  final supabase = SupabaseClient(
    'https://sacszfthnvhzueflvtsz.supabase.co',
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNhY3N6ZnRobnZoenVlZmx2dHN6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI0NjQ3NTYsImV4cCI6MjA4ODA0MDc1Nn0.4HrmdPKBCu1OJXMA0wQ2DQZfVjq1awEIsHmPKk40sSM',
  );

  try {
    print('Checking messages table...');
    final response = await supabase.from('messages').select().limit(5);
    print('Sample messages: $response');

    // Get a sample user to see the ID format
    final users = await supabase.from('users').select('id, name').limit(5);
    print('Sample users: $users');
    
  } catch (e) {
    print('Error: $e');
  }
}
