import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LienDoanRepository repo = UnconfiguredRepository();
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(url: SupabaseConfig.url, publishableKey: SupabaseConfig.publishableKey);
    repo = SupabaseLienDoanRepository(Supabase.instance.client);
  }
  // Notifications and live statistics refresh every minute.
  final state = AppState(repo, pollInterval: const Duration(seconds: 60));
  runApp(LienDoanApp(state: state, location: Uri.base));
  await state.init();
}
