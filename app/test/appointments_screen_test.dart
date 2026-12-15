import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salon_booking/data/local_db.dart';
import 'package:salon_booking/data/models.dart';
import 'package:salon_booking/state/providers.dart';
import 'package:salon_booking/ui/screens.dart';

OutboxData queued(String ref, String state, {String? error}) => OutboxData(
    clientRef: ref, salonId: 's', serviceId: 'svc', stylistId: 'st', startsAt: DateTime.utc(2027, 1, 5, 10),
    state: state, attempts: 0, lastError: error, appointmentId: null, createdAt: DateTime.utc(2027));

Widget app({required bool online, required List<OutboxData> outbox, List<Appointment> appointments = const []}) => ProviderScope(
      overrides: [
        onlineProvider.overrideWith((ref) => Stream.value(online)),
        outboxProvider.overrideWith((ref) => Stream.value(outbox)),
        myAppointmentsProvider.overrideWith((ref) => Stream.value(appointments)),
      ],
      child: const MaterialApp(home: AppointmentsScreen()),
    );

void main() {
  testWidgets('offline: banner shown, queued request listed as waiting', (tester) async {
    await tester.pumpWidget(app(online: false, outbox: [queued('r1', 'pending')]));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('offline-banner')), findsOneWidget);
    expect(find.text('Waiting to send'), findsOneWidget);
  });

  testWidgets('a request rejected after reconnecting explains why and can be dismissed', (tester) async {
    await tester.pumpWidget(app(online: true, outbox: [queued('r2', 'failed', error: 'That time was taken while you were offline.')]));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('offline-banner')), findsNothing);
    expect(find.text('Not booked'), findsOneWidget);
    expect(find.text('That time was taken while you were offline.'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  testWidgets('an unpaid hold shows the amount due', (tester) async {
    final hold = Appointment(id: 'a1', clientRef: 'c1', salonId: 's', serviceId: 'svc', stylistId: 'st', startsAt: DateTime.utc(2027, 1, 5, 10),
        status: AppointmentStatus.awaitingPayment, amountDueCents: 2400, currency: 'usd', updatedAt: DateTime.utc(2027));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        onlineProvider.overrideWith((ref) => Stream.value(true)),
        outboxProvider.overrideWith((ref) => Stream.value(const [])),
        myAppointmentsProvider.overrideWith((ref) => Stream.value([hold])),
        servicesProvider('s').overrideWith((ref) => Stream.value(const <Service>[])),
        stylistsProvider('s').overrideWith((ref) => Stream.value(const <Stylist>[])),
      ],
      child: MaterialApp(home: AppointmentsScreen(onPay: (_) async => true)),
    ));
    await tester.pumpAndSettle();
    expect(find.text(r'Pay $24.00'), findsOneWidget);
    expect(find.text('Held: pay to confirm'), findsOneWidget);
  });

  testWidgets('a booked appointment names the service and the stylist', (tester) async {
    final booked = Appointment(id: 'a2', clientRef: 'c2', salonId: 's', serviceId: 'svc', stylistId: 'st', startsAt: DateTime.utc(2027, 1, 5, 14),
        status: AppointmentStatus.booked, amountDueCents: 0, currency: 'gbp', updatedAt: DateTime.utc(2027));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        onlineProvider.overrideWith((ref) => Stream.value(true)),
        outboxProvider.overrideWith((ref) => Stream.value(const [])),
        myAppointmentsProvider.overrideWith((ref) => Stream.value([booked])),
        servicesProvider('s').overrideWith((ref) => Stream.value(const [
              Service(id: 'svc', salonId: 's', name: 'Colour', minutes: 120, priceCents: 12000, currency: 'gbp', depositOnly: true, stylistIds: ['st']),
            ])),
        stylistsProvider('s').overrideWith((ref) => Stream.value(const [Stylist(id: 'st', salonId: 's', name: 'Jo')])),
      ],
      child: const MaterialApp(home: AppointmentsScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Colour with Jo · Booked'), findsOneWidget);
  });
}
