import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import '../models/booking.dart';
import 'firebase_connection.dart';
import 'firebase_reservations.dart';
import 'data_codec.dart';

class PaymentService {
  static Future<String?> pay(Booking b) async {
    if (!kDebugMode ||
        !const bool.fromEnvironment('USE_LOCAL_STRIPE_FUNCTIONS') ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return 'Za probno plaćanje pokrenite Android emulator sa lokalnim funkcijama.';
    }
    final id = b.reservationAttemptId ??= FirebaseConnection.firestore
        .collection('reservations')
        .doc()
        .id;
    Future<Map> call(String name, Map<String, dynamic> data) async =>
        (await FirebaseFunctions.instance.httpsCallable(name).call<Map>({
          ...data,
          'reference': id,
        })).data;
    Future<String> status({bool cancel = false}) async =>
        (await call('stripePaymentStatus', {'cancel': cancel}))['status']
            as String;
    try {
      final payment = await call('createStripePayment', {
        ...bookingData(b),
        'date': FirebaseReservations.dayKey(b.date),
        'returnDate': b.roundTrip
            ? FirebaseReservations.dayKey(b.returnDate!)
            : null,
      });
      var result = payment['status'] as String;
      if (result == 'pending' || result == 'failed') {
        final key = payment['publishableKey'] as String;
        if (!key.startsWith('pk_test_')) {
          return 'Proverite Stripe Sandbox ključ.';
        }
        try {
          Stripe.publishableKey = key;
          await Stripe.instance.applySettings();
          await Stripe.instance.initPaymentSheet(
            paymentSheetParameters: SetupPaymentSheetParameters(
              merchantDisplayName: 'AirVista',
              paymentIntentClientSecret: payment['clientSecret'] as String,
            ),
          );
          await Stripe.instance.presentPaymentSheet();
          result = await status();
        } on StripeException catch (e) {
          final cancelled = e.error.code == FailureCode.Canceled;
          result = await status(cancel: true);
          if (result == 'cancelled' && !cancelled) result = 'failed';
        }
      }
      for (var i = 0; i < 10 && result == 'processing'; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        result = await status();
      }
      if (result == 'paid') {
        b.reference = id;
        b.paymentStatus = 'paid';
        b.paymentMethod = 'Platna kartica';
        return null;
      }
      if (result == 'cancelled' || result == 'failed') {
        b.reservationAttemptId = null;
        return result == 'cancelled'
            ? 'Plaćanje je otkazano.'
            : 'Plaćanje nije uspelo. Pokušajte ponovo.';
      }
      return 'Čekamo potvrdu plaćanja. Proverite status ponovnim pritiskom na dugme.';
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'already-exists') {
        try {
          final previous = await status(cancel: true);
          if (previous == 'cancelled') {
            b.reservationAttemptId = null;
            return 'Prethodni pokušaj je otkazan. Ponovite plaćanje.';
          }
        } catch (_) {}
        return 'Proverite prethodno plaćanje u odeljku Moja putovanja.';
      }
      if (e.code == 'failed-precondition') {
        return e.message ?? 'Proverite rezervaciju.';
      }
      if (e.code == 'unauthenticated') return 'Prijavite se ponovo.';
    } catch (_) {
      // An interrupted connection does not prove that the payment failed.
    }
    return 'Proverite vezu i lokalne funkcije. Ponovite zahtev za proveru plaćanja.';
  }
}
