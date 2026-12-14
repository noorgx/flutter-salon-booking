import 'package:supabase_flutter/supabase_flutter.dart';

import '../sync/outbox.dart';
import 'models.dart';

/// Thin wrapper over Supabase: tables through PostgREST (RLS applies), RPCs, Edge Functions.
class SalonApi implements BookingApi {
  SalonApi(this.client);
  final SupabaseClient client;

  Future<List<Map<String, dynamic>>> salons() async =>
      List<Map<String, dynamic>>.from(await client.from('salons').select('id,name,city,timezone').order('name'));

  Future<List<Map<String, dynamic>>> services(String salonId) async => List<Map<String, dynamic>>.from(await client
      .from('services').select('id,salon_id,name,minutes,price_cents,currency,deposit_only,stylist_services(stylist_id)')
      .eq('salon_id', salonId).order('name'));

  Future<List<Map<String, dynamic>>> stylists(String salonId) async =>
      List<Map<String, dynamic>>.from(await client.from('stylists').select('id,salon_id,name').eq('salon_id', salonId).eq('active', true));

  Future<List<DateTime>> openSlots(String serviceId, String stylistId, DateTime day) async {
    final rows = await client.rpc('open_slots', params: {
      'p_service': serviceId, 'p_stylist': stylistId, 'p_day': '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}'
    }) as List;
    return [for (final r in rows) DateTime.parse((r as Map)['starts_at'] as String)];
  }

  @override
  Future<Appointment> book(BookingRequest r) async {
    try {
      final row = await client.rpc('book_appointment', params: {
        'p_client_ref': r.clientRef, 'p_salon': r.salonId, 'p_service': r.serviceId, 'p_stylist': r.stylistId,
        'p_starts_at': r.startsAt.toUtc().toIso8601String(),
      });
      return Appointment.fromJson(Map<String, dynamic>.from(row as Map));
    } on PostgrestException catch (e) {
      // 23P01: exclusion constraint (taken); 23514: business rule (hours, past). Retrying will not help.
      if (e.code == '23P01' || e.code == '23514') throw BookingRejected(e.code!, e.message);
      rethrow;
    }
  }

  /// Appointments changed since [since] (incremental sync).
  Future<List<Map<String, dynamic>>> myAppointmentsSince(DateTime since) async => List<Map<String, dynamic>>.from(await client
      .from('appointments').select().eq('customer_id', client.auth.currentUser!.id)
      .gt('updated_at', since.toUtc().toIso8601String()).order('updated_at'));

  Future<void> cancel(String appointmentId) => client.rpc('cancel_appointment', params: {'p_id': appointmentId});

  Future<Map<String, dynamic>> paymentSheet(String appointmentId) async {
    final res = await client.functions.invoke('payment-sheet', body: {'appointment_id': appointmentId});
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> registerDevice(String token, String platform) => client.from('device_tokens').upsert(
      {'token': token, 'user_id': client.auth.currentUser!.id, 'platform': platform, 'updated_at': DateTime.now().toUtc().toIso8601String()});
}
