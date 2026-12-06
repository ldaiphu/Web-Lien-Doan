/// Supabase connection, injected at build time:
///   flutter run -d chrome --dart-define-from-file=env.json
/// with env.json = {"SUPABASE_URL": "...", "SUPABASE_PUBLISHABLE_KEY": "..."} (git-ignored).
/// The publishable (or legacy anon) key is public by design; data is protected by RLS.
class SupabaseConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get isConfigured => url.isNotEmpty && publishableKey.isNotEmpty;
}
