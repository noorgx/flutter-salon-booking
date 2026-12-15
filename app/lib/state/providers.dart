import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart';
import '../data/local_db.dart';
import '../data/models.dart';
import '../sync/outbox.dart';

final localDbProvider = Provider<LocalDb>((ref) => throw UnimplementedError('overridden in main()'));
final apiProvider = Provider<SalonApi>((ref) => SalonApi(Supabase.instance.client));

/// true when any network is up. The outbox flushes on every offline -> online change.
final onlineProvider = StreamProvider<bool>((ref) async* {
  final c = Connectivity();
  yield !(await c.checkConnectivity()).contains(ConnectivityResult.none);
  yield* c.onConnectivityChanged.map((r) => !r.contains(ConnectivityResult.none));
});

final outboxProcessorProvider = Provider<OutboxProcessor>((ref) => OutboxProcessor(ref.watch(localDbProvider), ref.watch(apiProvider)));

/// Keeps the outbox draining: on reconnect, and on a timer with backoff while items remain.
final outboxSyncProvider = Provider<void>((ref) {
  Timer? timer;
  var attempt = 0;
  Future<void> run() async {
    final r = await ref.read(outboxProcessorProvider).flush();
    if (r.deferred > 0) {
      timer?.cancel();
      timer = Timer(OutboxProcessor.backoff(attempt++), run);
    } else {
      attempt = 0;
      if (r.sent > 0) ref.invalidate(myAppointmentsProvider);
    }
  }
  ref.listen<AsyncValue<bool>>(onlineProvider, (prev, next) {
    if (next.value == true && prev?.value != true) run();
  }, fireImmediately: true);
  ref.onDispose(() => timer?.cancel());
});

/// Cache-then-network: show the stored copy at once, refresh it when the network answers.
Stream<List<T>> _cached<T>(LocalDb db, String kind, Future<List<Map<String, dynamic>>> Function() fetch, T Function(Map<String, dynamic>) parse) async* {
  final cached = await (db.select(db.cachedRows)..where((r) => r.kind.equals(kind))).getSingleOrNull();
  if (cached != null) yield [for (final j in jsonDecode(cached.json) as List) parse(Map<String, dynamic>.from(j as Map))];
  try {
    final fresh = await fetch();
    await db.into(db.cachedRows).insertOnConflictUpdate(CachedRowsCompanion.insert(kind: kind, json: jsonEncode(fresh), fetchedAt: DateTime.now()));
    yield [for (final j in fresh) parse(j)];
  } catch (_) {
    if (cached == null) rethrow; // nothing to show offline
  }
}

final salonsProvider = StreamProvider<List<Salon>>((ref) =>
    _cached(ref.watch(localDbProvider), 'salons', () => ref.read(apiProvider).salons(), Salon.fromJson));
final servicesProvider = StreamProvider.family<List<Service>, String>((ref, salonId) =>
    _cached(ref.watch(localDbProvider), 'services:$salonId', () => ref.read(apiProvider).services(salonId), Service.fromJson));
final stylistsProvider = StreamProvider.family<List<Stylist>, String>((ref, salonId) =>
    _cached(ref.watch(localDbProvider), 'stylists:$salonId', () => ref.read(apiProvider).stylists(salonId), Stylist.fromJson));

/// Incremental sync of the user's appointments: only rows changed since the newest one stored.
final myAppointmentsProvider = StreamProvider<List<Appointment>>((ref) async* {
  final db = ref.watch(localDbProvider);
  Future<List<Appointment>> local() async => [
        for (final r in await (db.select(db.myAppointments)).get()) Appointment.fromJson(Map<String, dynamic>.from(jsonDecode(r.json) as Map))
      ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  yield await local();
  try {
    final newest = await db.customSelect('SELECT max(updated_at) AS m FROM my_appointments').getSingle();
    final since = newest.data['m'] == null ? DateTime.fromMillisecondsSinceEpoch(0) : DateTime.fromMillisecondsSinceEpoch((newest.data['m'] as int) * 1000);
    for (final j in await ref.read(apiProvider).myAppointmentsSince(since)) {
      await db.into(db.myAppointments).insertOnConflictUpdate(MyAppointmentsCompanion(
          id: Value(j['id'] as String), json: Value(jsonEncode(j)), updatedAt: Value(DateTime.parse(j['updated_at'] as String))));
    }
    yield await local();
  } catch (_) {/* offline: the stored copy stands */}
});

final outboxProvider = StreamProvider<List<OutboxData>>((ref) => ref.watch(localDbProvider).watchOutbox());
