@Tags(['screenshots'])
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salon_booking/data/api.dart';
import 'package:salon_booking/data/local_db.dart';
import 'package:salon_booking/data/models.dart';
import 'package:salon_booking/state/providers.dart';
import 'package:salon_booking/ui/screens.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// README screenshots: real screens, real fonts, sample data. Run: flutter test --tags screenshots --update-goldens
const salons = [
  Salon(id: 's1', name: 'Glow Skin Clinic', city: 'Madrid', timezone: 'Europe/Madrid'),
  Salon(id: 's2', name: 'Northside Hair', city: 'Leeds', timezone: 'Europe/London'),
];
const services = [
  Service(id: 'v1', salonId: 's2', name: 'Colour', minutes: 120, priceCents: 12000, currency: 'gbp', depositOnly: true, stylistIds: ['jo']),
  Service(id: 'v2', salonId: 's2', name: 'Cut and blow-dry', minutes: 45, priceCents: 4500, currency: 'gbp', depositOnly: false, stylistIds: ['jo']),
  Service(id: 'v3', salonId: 's2', name: 'Fringe trim', minutes: 15, priceCents: 0, currency: 'gbp', depositOnly: false, stylistIds: ['jo']),
];
const stylists = [Stylist(id: 'jo', salonId: 's2', name: 'Jo')];

class FakeApi extends SalonApi {
  FakeApi() : super(SupabaseClient('http://localhost', 'k', authOptions: const AuthClientOptions(autoRefreshToken: false)));
  @override
  Future<List<DateTime>> openSlots(String serviceId, String stylistId, DateTime day) async => [
        for (final m in [540, 555, 570, 585, 600, 615, 690, 705, 720, 840, 855, 870, 885, 900, 915, 930])
          if (m != 600 && m != 615) DateTime(day.year, day.month, day.day, m ~/ 60, m % 60)
      ];
}

Future<void> loadFonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) async {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(Future.value(ByteData.sublistView(File('$dir/$f').readAsBytesSync())));
    }
    await l.load();
  }
  await load('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']);
  await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

class OfflineApi extends FakeApi {
  @override
  Future<List<DateTime>> openSlots(String serviceId, String stylistId, DateTime day) async => throw Exception('no connection');
}

Widget shell(Widget home, {bool online = true, List<OutboxData> outbox = const [], List<Appointment> appts = const [], SalonApi? api}) => ProviderScope(
      overrides: [
        onlineProvider.overrideWith((ref) => Stream.value(online)),
        salonsProvider.overrideWith((ref) => Stream.value(salons)),
        servicesProvider('s2').overrideWith((ref) => Stream.value(services)),
        stylistsProvider('s2').overrideWith((ref) => Stream.value(stylists)),
        apiProvider.overrideWithValue(api ?? FakeApi()),
        outboxProvider.overrideWith((ref) => Stream.value(outbox)),
        myAppointmentsProvider.overrideWith((ref) => Stream.value(appts)),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: const Color(0xFF1F6F5C), useMaterial3: true, fontFamily: 'Roboto'),
        home: home,
      ),
    );

void main() {
  setUpAll(loadFonts);

  Future<void> phone(WidgetTester t) async {
    t.view.physicalSize = const Size(1170, 2532); // 390 x 844 at 3x
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  testWidgets('book screen', (t) async {
    await phone(t);
    await t.pumpWidget(shell(const BookScreen(salonId: 's2')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('service')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Colour').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('stylist')));
    await t.pumpAndSettle();
    await t.tap(find.text('Jo').last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/book.png'));
  });

  testWidgets('appointments offline with a queued and a rejected request', (t) async {
    await phone(t);
    final day = DateTime.now().add(const Duration(days: 2));
    OutboxData q(String ref, String state, int h, {String? err}) => OutboxData(clientRef: ref, salonId: 's2', serviceId: 'v2', stylistId: 'jo',
        startsAt: DateTime(day.year, day.month, day.day, h), state: state, attempts: 0, lastError: err, appointmentId: null, createdAt: DateTime.now());
    Appointment a(String id, int h, AppointmentStatus s, int cents) => Appointment(id: id, clientRef: id, salonId: 's2', serviceId: 'v2', stylistId: 'jo',
        startsAt: DateTime(day.year, day.month, day.day + 5, h), status: s, amountDueCents: cents, currency: 'gbp', updatedAt: DateTime.now());
    await t.pumpWidget(shell(AppointmentsScreen(onPay: (_) async => true), online: false, outbox: [
      q('r1', 'pending', 11),
      q('r2', 'failed', 15, err: 'That time was taken while you were offline.'),
    ], appts: [
      a('a1', 10, AppointmentStatus.awaitingPayment, 2400),
      a('a2', 14, AppointmentStatus.booked, 4500),
    ]));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/appointments-offline.png'));
  });

  testWidgets('salons', (t) async {
    await phone(t);
    await t.pumpWidget(shell(const SalonsScreen()));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/salons.png'));
  });

  testWidgets('book screen offline: no times, request can still be queued', (t) async {
    await phone(t);
    await t.pumpWidget(shell(const BookScreen(salonId: 's2'), online: false, api: OfflineApi()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('service')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Cut and blow-dry').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('stylist')));
    await t.pumpAndSettle();
    await t.tap(find.text('Jo').last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/book-offline.png'));
  });

  testWidgets('appointments online after the outbox synced', (t) async {
    await phone(t);
    final day = DateTime.now().add(const Duration(days: 3));
    Appointment a(String id, String svc, int h, AppointmentStatus s, int cents) => Appointment(id: id, clientRef: id, salonId: 's2', serviceId: svc,
        stylistId: 'jo', startsAt: DateTime(day.year, day.month, day.day, h), status: s, amountDueCents: cents, currency: 'gbp', updatedAt: DateTime.now());
    await t.pumpWidget(shell(AppointmentsScreen(onPay: (_) async => true), appts: [
      a('a1', 'v1', 10, AppointmentStatus.booked, 2400),
      a('a2', 'v2', 14, AppointmentStatus.booked, 4500),
      a('a3', 'v3', 16, AppointmentStatus.cancelled, 0),
    ]));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/appointments-online.png'));
  });
}
