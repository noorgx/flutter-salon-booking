import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../data/models.dart';
import '../state/providers.dart';

String money(int cents, String currency) => NumberFormat.simpleCurrency(name: currency.toUpperCase()).format(cents / 100);

class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(onlineProvider).value ?? true;
    if (online) return const SizedBox.shrink();
    return MaterialBanner(
      key: const Key('offline-banner'),
      content: const Text('Offline: showing saved data. Bookings are queued and sent when you are back online.'),
      actions: const [SizedBox.shrink()],
    );
  }
}

class SalonsScreen extends ConsumerWidget {
  const SalonsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final salons = ref.watch(salonsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Book a salon'), actions: [
        IconButton(icon: const Icon(Icons.event_note), tooltip: 'My appointments', onPressed: () => context.go('/appointments')),
      ]),
      body: Column(children: [
        const OfflineBanner(),
        Expanded(
          child: salons.when(
            data: (list) => ListView(children: [
              for (final s in list)
                ListTile(title: Text(s.name), subtitle: Text(s.city), trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/salons/${s.id}')),
            ]),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Could not load salons. Check your connection.\n$e')),
          ),
        ),
      ]),
    );
  }
}

class BookScreen extends ConsumerStatefulWidget {
  const BookScreen({super.key, required this.salonId});
  final String salonId;
  @override
  ConsumerState<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends ConsumerState<BookScreen> {
  Service? service;
  Stylist? stylist;
  DateTime day = _nextOpenDay();
  List<DateTime>? slots;
  String? message;

  static DateTime _nextOpenDay() {
    var d = DateTime.now().add(const Duration(days: 1));
    while (d.weekday == DateTime.sunday) {
      d = d.add(const Duration(days: 1));
    }
    return DateTime(d.year, d.month, d.day);
  }

  Future<void> _loadSlots() async {
    if (service == null || stylist == null) return;
    setState(() => slots = null);
    try {
      final s = await ref.read(apiProvider).openSlots(service!.id, stylist!.id, day);
      setState(() => slots = s);
    } catch (_) {
      setState(() { slots = const []; message = 'Times need a connection. You can still queue a request.'; });
    }
  }

  Future<void> _book(DateTime start) async {
    final request = BookingRequest(clientRef: const Uuid().v4(), salonId: widget.salonId, serviceId: service!.id, stylistId: stylist!.id, startsAt: start);
    await ref.read(localDbProvider).enqueue(request);           // saved first: survives app kills and lost connections
    final result = await ref.read(outboxProcessorProvider).flush();
    setState(() => message = result.sent > 0
        ? (service!.dueNowCents > 0 ? 'Held for 10 minutes. Pay to confirm.' : 'Booked. See you then.')
        : result.failed > 0 ? 'That time was just taken. Pick another.' : 'Saved. It will be sent when you are back online.');
    if (result.sent > 0) ref.invalidate(myAppointmentsProvider);
    await _loadSlots();
  }

  @override
  Widget build(BuildContext context) {
    final services = ref.watch(servicesProvider(widget.salonId)).value ?? const <Service>[];
    final stylists = ref.watch(stylistsProvider(widget.salonId)).value ?? const <Stylist>[];
    final offering = stylists.where((s) => service?.stylistIds.contains(s.id) ?? false).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Choose a time')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const OfflineBanner(),
        DropdownButtonFormField<Service>(
          key: const Key('service'), decoration: const InputDecoration(labelText: 'Service'), initialValue: service,
          items: [for (final s in services) DropdownMenuItem(value: s, child: Text('${s.name} · ${s.minutes} min · ${s.priceCents == 0 ? 'free' : money(s.priceCents, s.currency)}'))],
          onChanged: (s) { setState(() { service = s; stylist = null; slots = null; }); },
        ),
        DropdownButtonFormField<Stylist>(
          key: const Key('stylist'), decoration: const InputDecoration(labelText: 'With'), initialValue: stylist,
          items: [for (final s in offering) DropdownMenuItem(value: s, child: Text(s.name))],
          onChanged: (s) { setState(() => stylist = s); _loadSlots(); },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero, title: Text(DateFormat.yMMMEd().format(day)), trailing: const Icon(Icons.calendar_month),
          onTap: () async {
            final picked = await showDatePicker(context: context, initialDate: day, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)));
            if (picked != null) { setState(() => day = picked); _loadSlots(); }
          },
        ),
        if (service != null && service!.depositOnly) Text('Deposit now: ${money(service!.dueNowCents, service!.currency)}, rest at the salon.'),
        if (message != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(message!, key: const Key('message'))),
        if (slots == null && stylist != null) const Center(child: CircularProgressIndicator()),
        if (slots != null)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in slots!) OutlinedButton(onPressed: () => _book(s), child: Text(DateFormat.Hm().format(s.toLocal()))),
          ]),
      ]),
    );
  }
}

class AppointmentsScreen extends ConsumerWidget {
  const AppointmentsScreen({super.key, this.onPay});
  final Future<bool> Function(Appointment)? onPay;

  /// "Colour with Jo · Booked", from the cached catalogue; just the status while the catalogue is not loaded.
  static String _describe(WidgetRef ref, Appointment a) {
    final service = ref.watch(servicesProvider(a.salonId)).value?.where((s) => s.id == a.serviceId).firstOrNull;
    final stylist = ref.watch(stylistsProvider(a.salonId)).value?.where((s) => s.id == a.stylistId).firstOrNull;
    if (service == null) return a.status.label;
    return '${service.name}${stylist == null ? '' : ' with ${stylist.name}'} · ${a.status.label}';
  }
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appointments = ref.watch(myAppointmentsProvider).value ?? const <Appointment>[];
    final queued = ref.watch(outboxProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('My appointments')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(myAppointmentsProvider),
        child: ListView(children: [
          const OfflineBanner(),
          for (final q in queued)
            ListTile(
              key: Key('queued-${q.clientRef}'),
              leading: Icon(q.state == 'failed' ? Icons.error_outline : Icons.schedule_send),
              title: Text(q.state == 'failed' ? 'Not booked' : 'Waiting to send'),
              subtitle: Text(q.lastError ?? DateFormat.MMMEd().add_Hm().format(q.startsAt.toLocal())),
              trailing: q.state == 'failed' ? IconButton(icon: const Icon(Icons.close), onPressed: () => ref.read(localDbProvider).dismiss(q.clientRef)) : null,
            ),
          for (final a in appointments)
            ListTile(
              title: Text(DateFormat.MMMEd().add_Hm().format(a.startsAt.toLocal())),
              subtitle: Text(_describe(ref, a)),
              trailing: a.status == AppointmentStatus.awaitingPayment && onPay != null
                  ? FilledButton(onPressed: () => onPay!(a), child: Text('Pay ${money(a.amountDueCents, a.currency)}'))
                  : null,
            ),
        ]),
      ),
    );
  }
}
