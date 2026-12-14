@Tags(['backend'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salon_booking/data/api.dart';
import 'package:salon_booking/data/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

// The app's real API layer against the local Supabase (supabase start). Run with: flutter test --tags backend
final url = Platform.environment['API_URL'] ?? 'http://127.0.0.1:54321';
final key = Platform.environment['ANON_KEY'] ?? '';
const salon = '5a000000-0000-0000-0000-000000000001', cut = '5e000000-0000-0000-0000-000000000001', jo = '57000000-0000-0000-0000-000000000001';

void main() {
  late SupabaseClient client;
  late SalonApi api;
  late DateTime day;

  setUpAll(() async {
    client = SupabaseClient(url, key, authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));
    await client.auth.signInWithPassword(email: 'mia@example.test', password: 'Test-local-only1');
    api = SalonApi(client);
    // A Wednesday about three weeks out (Jo works Monday to Saturday 09:00-18:00 UTC); a random week avoids reruns colliding.
    final base = DateTime.now().toUtc().add(Duration(days: 21 + 7 * (DateTime.now().millisecond % 8)));
    day = DateTime.utc(base.year, base.month, base.day).add(Duration(days: (DateTime.wednesday - base.weekday) % 7));
  });

  test('catalogue loads through RLS as a signed-in customer', () async {
    expect((await api.salons()).map((s) => s['name']), contains('Northside Hair'));
    final services = (await api.services(salon)).map(Service.fromJson).toList();
    expect(services.firstWhere((s) => s.name == 'Colour').dueNowCents, 2400);
  });

  test('book, resend the same request offline-style: one appointment, and the time leaves the slot list', () async {
    final slots = await api.openSlots(cut, jo, day);
    expect(slots, isNotEmpty);
    final start = slots[2];
    final request = BookingRequest(clientRef: const Uuid().v4(), salonId: salon, serviceId: cut, stylistId: jo, startsAt: start);
    final first = await api.book(request);
    expect(first.status, AppointmentStatus.awaitingPayment);
    expect(first.amountDueCents, 4500);
    final again = await api.book(request);                       // offline resend of the same request
    expect(again.id, first.id);
    expect(await api.openSlots(cut, jo, day), isNot(contains(start)));
  });

  test('a different request for an overlapping time is rejected as taken', () async {
    final start = (await api.openSlots(cut, jo, day)).first;
    await api.book(BookingRequest(clientRef: const Uuid().v4(), salonId: salon, serviceId: cut, stylistId: jo, startsAt: start));
    await expectLater(
      api.book(BookingRequest(clientRef: const Uuid().v4(), salonId: salon, serviceId: cut, stylistId: jo, startsAt: start.add(const Duration(minutes: 15)))),
      throwsA(isA<BookingRejected>().having((e) => e.slotTaken, 'slotTaken', true)),
    );
  });

  test('outside working hours is a rejection, not a retry', () async {
    final late = DateTime.utc(day.year, day.month, day.day, 17, 45);
    await expectLater(api.book(BookingRequest(clientRef: const Uuid().v4(), salonId: salon, serviceId: cut, stylistId: jo, startsAt: late)),
        throwsA(isA<BookingRejected>().having((e) => e.code, 'code', '23514')));
  });
}
