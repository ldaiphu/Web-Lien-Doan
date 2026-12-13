import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:presentation/app.dart';
import 'package:presentation/state/app_state.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  // pages have real addresses ('/giai-dau'), like the stand-alone '/xac-nhan/<code>'
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  LienDoanRepository repo = UnconfiguredRepository();
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(url: SupabaseConfig.url, publishableKey: SupabaseConfig.publishableKey);
    repo = SupabaseLienDoanRepository(Supabase.instance.client);
  }
  // Notifications and live statistics refresh every minute; an unused account signs out after
  // 30 minutes (brief "điều chỉnh lần 5").
  final state = AppState(repo, pollInterval: const Duration(seconds: 60), idleLimit: const Duration(minutes: 30));
  runApp(LienDoanApp(state: state, location: Uri.base));
  await state.init();
}
