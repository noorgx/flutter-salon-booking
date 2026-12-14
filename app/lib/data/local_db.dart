import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../sync/outbox.dart';
import 'models.dart';

part 'local_db.g.dart';

/// Offline copy of the catalogue and the user's appointments, plus the outbox of unsent booking requests.
class CachedSalons extends Table {
  TextColumn get id => text()();
  TextColumn get json => text()();
  @override
  Set<Column> get primaryKey => {id};
}

class CachedRows extends Table {
  TextColumn get kind => text()(); // services:<salon> | stylists:<salon>
  TextColumn get json => text()(); // JSON array, as the API returned it
  DateTimeColumn get fetchedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {kind};
}

class MyAppointments extends Table {
  TextColumn get id => text()();
  TextColumn get json => text()();
  DateTimeColumn get updatedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class Outbox extends Table {
  TextColumn get clientRef => text()();
  TextColumn get salonId => text()();
  TextColumn get serviceId => text()();
  TextColumn get stylistId => text()();
  DateTimeColumn get startsAt => dateTime()();
  TextColumn get state => text().withDefault(const Constant('pending'))(); // pending | sent | failed
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  TextColumn get appointmentId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  @override
  Set<Column> get primaryKey => {clientRef};
}

@DriftDatabase(tables: [CachedSalons, CachedRows, MyAppointments, Outbox])
class LocalDb extends _$LocalDb implements OutboxStore {
  LocalDb([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'salon_booking'));

  @override
  int get schemaVersion => 1;

  Future<void> enqueue(BookingRequest r) => into(outbox).insert(OutboxCompanion.insert(
      clientRef: r.clientRef, salonId: r.salonId, serviceId: r.serviceId, stylistId: r.stylistId, startsAt: r.startsAt));

  Stream<List<OutboxData>> watchOutbox() =>
      (select(outbox)..where((o) => o.state.isNotValue('sent'))..orderBy([(o) => OrderingTerm.asc(o.createdAt)])).watch();

  @override
  Future<List<OutboxItem>> pending() async {
    final rows = await (select(outbox)..where((o) => o.state.equals('pending'))..orderBy([(o) => OrderingTerm.asc(o.createdAt)])).get();
    return [
      for (final r in rows)
        OutboxItem(
            attempts: r.attempts,
            request: BookingRequest(clientRef: r.clientRef, salonId: r.salonId, serviceId: r.serviceId, stylistId: r.stylistId, startsAt: r.startsAt))
    ];
  }

  @override
  Future<void> markSent(String clientRef, Appointment a) => transaction(() async {
        await (update(outbox)..where((o) => o.clientRef.equals(clientRef)))
            .write(OutboxCompanion(state: const Value('sent'), appointmentId: Value(a.id), lastError: const Value(null)));
      });

  @override
  Future<void> markFailed(String clientRef, String reason) =>
      (update(outbox)..where((o) => o.clientRef.equals(clientRef))).write(OutboxCompanion(state: const Value('failed'), lastError: Value(reason)));

  @override
  Future<void> recordAttempt(String clientRef, String error) => customUpdate(
      'UPDATE outbox SET attempts = attempts + 1, last_error = ? WHERE client_ref = ?',
      variables: [Variable.withString(error), Variable.withString(clientRef)], updates: {outbox});

  Future<void> dismiss(String clientRef) => (delete(outbox)..where((o) => o.clientRef.equals(clientRef))).go();
}
