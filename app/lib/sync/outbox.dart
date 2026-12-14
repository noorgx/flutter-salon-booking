import 'dart:async';
import 'dart:math';

import '../data/models.dart';

/// Where queued booking requests live (drift in the app, memory in tests).
abstract class OutboxStore {
  Future<List<OutboxItem>> pending();
  Future<void> markSent(String clientRef, Appointment appointment);
  Future<void> markFailed(String clientRef, String reason);
  Future<void> recordAttempt(String clientRef, String error);
}

/// The part of the API the outbox needs.
abstract class BookingApi {
  /// Idempotent on clientRef: sending the same request twice returns the same appointment.
  Future<Appointment> book(BookingRequest request);
}

class OutboxItem {
  const OutboxItem({required this.request, this.attempts = 0});
  final BookingRequest request;
  final int attempts;
}

class OutboxResult {
  int sent = 0, failed = 0, deferred = 0;
  @override
  String toString() => 'sent $sent, failed $failed, deferred $deferred';
}

/// Sends queued bookings oldest first. A rejection (slot taken, outside hours) fails that item for good and tells the
/// user; a network error stops the run and leaves the rest queued for the next connection. Because the server
/// deduplicates on client_ref, a request that reached the server before the connection dropped is safe to resend.
class OutboxProcessor {
  OutboxProcessor(this.store, this.api, {this.maxAttempts = 8});
  final OutboxStore store;
  final BookingApi api;
  final int maxAttempts;
  bool _running = false;

  /// Delay before the next try after [attempts] failures: 2 s, 4 s, 8 s ... capped at 5 minutes.
  static Duration backoff(int attempts) => Duration(seconds: min(300, pow(2, attempts + 1).toInt()));

  Future<OutboxResult> flush() async {
    final result = OutboxResult();
    if (_running) return result; // one run at a time (connectivity events can arrive in bursts)
    _running = true;
    try {
      for (final item in await store.pending()) {
        try {
          final appointment = await api.book(item.request);
          await store.markSent(item.request.clientRef, appointment);
          result.sent++;
        } on BookingRejected catch (e) {
          await store.markFailed(item.request.clientRef, e.slotTaken ? 'That time was taken while you were offline.' : e.message);
          result.failed++;
        } catch (e) {
          await store.recordAttempt(item.request.clientRef, e.toString());
          if (item.attempts + 1 >= maxAttempts) {
            await store.markFailed(item.request.clientRef, 'Could not reach the salon after $maxAttempts tries.');
            result.failed++;
          } else {
            result.deferred++;
          }
          break; // offline again: keep order, stop here
        }
      }
    } finally {
      _running = false;
    }
    return result;
  }
}
