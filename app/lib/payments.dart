import 'package:flutter/foundation.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import 'data/api.dart';

/// Stripe PaymentSheet: cards, Apple Pay and Google Pay in one sheet. The server creates the PaymentIntent;
/// the appointment is booked by the webhook, never by the app, so a closed app cannot lose a payment.
class Payments {
  Payments(this.api);
  final SalonApi api;

  Future<bool> pay(String appointmentId, {required String merchantCountry, required String currency}) async {
    final s = await api.paymentSheet(appointmentId);
    await Stripe.instance.initPaymentSheet(
      paymentSheetParameters: SetupPaymentSheetParameters(
        merchantDisplayName: 'Salon booking',
        paymentIntentClientSecret: s['paymentIntent'] as String,
        customerId: s['customer'] as String,
        customerEphemeralKeySecret: s['ephemeralKey'] as String?,
        applePay: PaymentSheetApplePay(merchantCountryCode: merchantCountry),
        googlePay: PaymentSheetGooglePay(merchantCountryCode: merchantCountry, currencyCode: currency.toUpperCase(), testEnv: kDebugMode),
      ),
    );
    try {
      await Stripe.instance.presentPaymentSheet();
      return true;
    } on StripeException catch (e) {
      if (e.error.code == FailureCode.Canceled) return false; // hold stays until it expires
      rethrow;
    }
  }
}
