/// Plain models shared by the API, the local cache and the UI.
class Salon {
  const Salon({required this.id, required this.name, required this.city, required this.timezone});
  final String id, name, city, timezone;
  factory Salon.fromJson(Map<String, dynamic> j) =>
      Salon(id: j['id'] as String, name: j['name'] as String, city: j['city'] as String, timezone: j['timezone'] as String);
}

class Service {
  const Service({required this.id, required this.salonId, required this.name, required this.minutes,
      required this.priceCents, required this.currency, required this.depositOnly, this.stylistIds = const []});
  final String id, salonId, name, currency;
  final int minutes, priceCents;
  final bool depositOnly;
  final List<String> stylistIds;
  int get dueNowCents => depositOnly ? (priceCents * 0.2).ceil() : priceCents;
  factory Service.fromJson(Map<String, dynamic> j) => Service(
        id: j['id'] as String, salonId: j['salon_id'] as String, name: j['name'] as String, minutes: j['minutes'] as int,
        priceCents: j['price_cents'] as int, currency: j['currency'] as String, depositOnly: j['deposit_only'] as bool,
        stylistIds: [for (final s in (j['stylist_services'] as List? ?? const [])) (s as Map)['stylist_id'] as String]);
}

class Stylist {
  const Stylist({required this.id, required this.salonId, required this.name});
  final String id, salonId, name;
  factory Stylist.fromJson(Map<String, dynamic> j) =>
      Stylist(id: j['id'] as String, salonId: j['salon_id'] as String, name: j['name'] as String);
}

enum AppointmentStatus {
  awaitingPayment('Held: pay to confirm'),
  booked('Booked'),
  cancelled('Cancelled'),
  done('Done'),
  noShow('No-show');

  const AppointmentStatus(this.label);
  final String label;
}

AppointmentStatus statusFrom(String s) => switch (s) {
      'awaiting_payment' => AppointmentStatus.awaitingPayment,
      'booked' => AppointmentStatus.booked,
      'cancelled' => AppointmentStatus.cancelled,
      'done' => AppointmentStatus.done,
      _ => AppointmentStatus.noShow,
    };

class Appointment {
  const Appointment({required this.id, required this.clientRef, required this.salonId, required this.serviceId,
      required this.stylistId, required this.startsAt, required this.status, required this.amountDueCents,
      required this.currency, required this.updatedAt});
  final String id, clientRef, salonId, serviceId, stylistId, currency;
  final DateTime startsAt, updatedAt;
  final AppointmentStatus status;
  final int amountDueCents;
  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
        id: j['id'] as String, clientRef: j['client_ref'] as String, salonId: j['salon_id'] as String,
        serviceId: j['service_id'] as String, stylistId: j['stylist_id'] as String,
        startsAt: DateTime.parse(j['starts_at'] as String), status: statusFrom(j['status'] as String),
        amountDueCents: j['amount_due_cents'] as int, currency: j['currency'] as String,
        updatedAt: DateTime.parse(j['updated_at'] as String));
}

/// A booking request made by the user, kept locally until the server has answered it.
class BookingRequest {
  const BookingRequest({required this.clientRef, required this.salonId, required this.serviceId,
      required this.stylistId, required this.startsAt});
  final String clientRef, salonId, serviceId, stylistId;
  final DateTime startsAt;
}

/// Server said no for a reason that will not change on retry (slot taken, outside hours).
class BookingRejected implements Exception {
  BookingRejected(this.code, this.message);
  final String code, message;
  bool get slotTaken => code == '23P01';
  @override
  String toString() => 'BookingRejected($code: $message)';
}
