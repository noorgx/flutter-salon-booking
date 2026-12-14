import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:salon_booking/data/models.dart';
import 'package:salon_booking/sync/outbox.dart';

BookingRequest req(String ref, {int hour = 10}) => BookingRequest(
    clientRef: ref, salonId: 's', serviceId: 'svc', stylistId: 'st', startsAt: DateTime.utc(2027, 1, 5, hour));

Appointment appt(String ref) => Appointment(id: 'a-$ref', clientRef: ref, salonId: 's', serviceId: 'svc', stylistId: 'st',
    startsAt: DateTime.utc(2027, 1, 5, 10), status: AppointmentStatus.booked, amountDueCents: 0, currency: 'usd', updatedAt: DateTime.utc(2027));

class MemoryStore implements OutboxStore {
  MemoryStore(List<BookingRequest> requests) {
    for (final r in requests) {
      items[r.clientRef] = {'request': r, 'state': 'pending', 'attempts': 0, 'error': null};
    }
  }
  final items = <String, Map<String, Object?>>{};
  @override
  Future<List<OutboxItem>> pending() async => [
        for (final e in items.values.where((e) => e['state'] == 'pending'))
          OutboxItem(request: e['request']! as BookingRequest, attempts: e['attempts']! as int)
      ];
  @override
  Future<void> markSent(String ref, Appointment a) async => items[ref]!['state'] = 'sent';
  @override
  Future<void> markFailed(String ref, String reason) async => items[ref]!..['state'] = 'failed'..['error'] = reason;
  @override
  Future<void> recordAttempt(String ref, String error) async => items[ref]!['attempts'] = (items[ref]!['attempts']! as int) + 1;
  String state(String ref) => items[ref]!['state']! as String;
}

class ScriptedApi implements BookingApi {
  ScriptedApi(this.script);
  final Map<String, Object> script; // clientRef -> Appointment | Exception
  final calls = <String>[];
  Completer<void>? gate;
  @override
  Future<Appointment> book(BookingRequest r) async {
    calls.add(r.clientRef);
    if (gate != null) await gate!.future;
    final out = script[r.clientRef];
    if (out is Exception) throw out;
    return out as Appointment? ?? appt(r.clientRef);
  }
}

void main() {
  test('sends queued requests in order and marks them sent', () async {
    final store = MemoryStore([req('a'), req('b', hour: 11)]);
    final api = ScriptedApi({});
    final r = await OutboxProcessor(store, api).flush();
    expect(api.calls, ['a', 'b']);
    expect((r.sent, r.failed, r.deferred), (2, 0, 0));
    expect([store.state('a'), store.state('b')], ['sent', 'sent']);
  });

  test('slot taken while offline: that item fails with a clear reason, the rest still go', () async {
    final store = MemoryStore([req('taken'), req('ok', hour: 11)]);
    final api = ScriptedApi({'taken': BookingRejected('23P01', 'conflicting key value violates exclusion constraint')});
    final r = await OutboxProcessor(store, api).flush();
    expect((r.sent, r.failed), (1, 1));
    expect(store.state('taken'), 'failed');
    expect(store.items['taken']!['error'], 'That time was taken while you were offline.');
    expect(store.state('ok'), 'sent');
  });

  test('network error: stop, keep order, keep the rest queued for the next connection', () async {
    final store = MemoryStore([req('first'), req('second', hour: 11)]);
    final api = ScriptedApi({'first': Exception('SocketException: connection refused')});
    final r = await OutboxProcessor(store, api).flush();
    expect(api.calls, ['first'], reason: 'second must not jump ahead of first');
    expect((r.sent, r.deferred), (0, 1));
    expect([store.state('first'), store.state('second')], ['pending', 'pending']);
    expect(store.items['first']!['attempts'], 1);
  });

  test('gives up after the maximum number of attempts', () async {
    final store = MemoryStore([req('flaky')])..items['flaky']!['attempts'] = 7;
    final r = await OutboxProcessor(store, ScriptedApi({'flaky': Exception('timeout')}), maxAttempts: 8).flush();
    expect(r.failed, 1);
    expect(store.state('flaky'), 'failed');
  });

  test('two flushes at once never send twice', () async {
    final store = MemoryStore([req('once')]);
    final api = ScriptedApi({})..gate = Completer<void>();
    final processor = OutboxProcessor(store, api);
    final first = processor.flush();
    final second = await processor.flush(); // arrives while the first is in flight
    api.gate!.complete();
    await first;
    expect(api.calls, ['once']);
    expect(second.sent, 0);
  });

  test('backoff doubles and caps at five minutes', () {
    expect(OutboxProcessor.backoff(0), const Duration(seconds: 2));
    expect(OutboxProcessor.backoff(3), const Duration(seconds: 16));
    expect(OutboxProcessor.backoff(20), const Duration(minutes: 5));
  });

  test('deposit services charge 20 percent now, rounded up', () {
    const colour = Service(id: 'x', salonId: 's', name: 'Colour', minutes: 120, priceCents: 12005, currency: 'usd', depositOnly: true);
    expect(colour.dueNowCents, 2401);
  });
}
