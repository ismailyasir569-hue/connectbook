import 'package:supabase_flutter/supabase_flutter.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
);
const _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

String get supabasePublishableKey => _supabasePublishableKey.isNotEmpty
    ? _supabasePublishableKey
    : _supabaseAnonKey;

bool get isSupabaseConfigured =>
    _supabaseUrl.isNotEmpty &&
    supabasePublishableKey.isNotEmpty &&
    _supabaseUrl.startsWith('https://');

Future<void> initializeSupabase() async {
  if (!isSupabaseConfigured) return;
  await Supabase.initialize(
    url: _supabaseUrl,
    publishableKey: supabasePublishableKey,
  );
}

SupabaseClient? get supabaseClient {
  if (!isSupabaseConfigured) return null;
  return Supabase.instance.client;
}
