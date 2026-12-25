// "Sổ Võ Đường": a try-out of the member, attendance and tuition pages rented by the month to clubs
// outside the federation. Made-up data in memory only: no Supabase, nothing is saved or sent.
//   cd presentation && flutter run -d chrome -t test/club_rental_demo.dart
import 'package:flutter/material.dart';

import 'club_rental/pages.dart';
import 'club_rental/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = RentalStore();
  final state = RentalState(demoRepository(), store);
  runApp(RentalApp(state: state, store: store));
  await state.init();
  await state.signIn(kOwnerLogin, 'secret123');
}
