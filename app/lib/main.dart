import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/local_db.dart';
import 'payments.dart';
import 'push.dart';
import 'state/providers.dart';
import 'ui/screens.dart';

// Configured at build time: flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...
const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'http://10.0.2.2:54321');
const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const stripeKey = String.fromEnvironment('STRIPE_PUBLISHABLE_KEY', defaultValue: 'pk_test_local');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  Stripe.publishableKey = stripeKey;
  Stripe.merchantIdentifier = 'merchant.example.salonbooking';   // Apple Pay merchant id (user's Apple account)
  final db = LocalDb();
  runApp(ProviderScope(overrides: [localDbProvider.overrideWithValue(db)], child: const SalonApp()));
}

class SalonApp extends ConsumerStatefulWidget {
  const SalonApp({super.key});
  @override
  ConsumerState<SalonApp> createState() => _SalonAppState();
}

class _SalonAppState extends ConsumerState<SalonApp> {
  late final GoRouter router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, _) => const SalonsScreen()),
    GoRoute(path: '/salons/:id', builder: (_, s) => BookScreen(salonId: s.pathParameters['id']!)),
    GoRoute(path: '/appointments', builder: (_, _) => AppointmentsScreen(
        onPay: (a) => Payments(ref.read(apiProvider)).pay(a.id, merchantCountry: 'GB', currency: a.currency))),
    GoRoute(path: '/appointments/:id', builder: (_, _) => const AppointmentsScreen()),
  ]);

  @override
  void initState() {
    super.initState();
    Push(ref.read(apiProvider), router).start();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(outboxSyncProvider); // drain queued bookings whenever the app is online
    return MaterialApp.router(
      title: 'Salon booking',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1F6F5C), useMaterial3: true),
      routerConfig: router,
    );
  }
}
