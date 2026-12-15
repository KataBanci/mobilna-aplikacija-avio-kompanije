part of '../booking_screens.dart';

class PaymentScreen extends StatefulWidget {
  final Booking b;
  const PaymentScreen({super.key, required this.b});
  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  bool paying = false;

  Future<void> pay() async {
    if (paying) return;
    final b = widget.b;
    final service = NotificationService.instance;
    setState(() => paying = true);
    final error =
        (b.reservationAttemptId == null ? service.validateBooking(b) : null) ??
        await PaymentService.pay(b);
    if (!mounted) return;
    setState(() => paying = false);
    if (error != null) {
      final outbound = service.unavailableSelectedSeats(b);
      final returning = b.selectedReturnFlight == null || b.returnDate == null
          ? <int>{}
          : service.unavailableSelectedSeats(b, returning: true);
      final outboundNeedsSeats =
          b.seats.length != b.seatCount || outbound.isNotEmpty;
      final returnNeedsSeats =
          b.selectedReturnFlight != null &&
          b.returnDate != null &&
          (b.returnSeats.length != b.seatCount || returning.isNotEmpty);
      if (!outboundNeedsSeats && !returnNeedsSeats) {
        message(context, error);
        return;
      }
      final retry = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Proverite izabrana sedišta'),
          content: Text(error),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Ponovo izaberi sedišta'),
            ),
          ],
        ),
      );
      if (!mounted || retry != true) return;
      setState(() {
        outbound.forEach(b.seats.remove);
        returning.forEach(b.returnSeats.remove);
      });
      b.update();
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => SeatsScreen(
            b: b,
            returning: !outboundNeedsSeats,
            repairing: true,
          ),
        ),
      );
      if (mounted) setState(() {});
      return;
    }
    b.update();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => ConfirmationScreen(b: b)),
      (route) => route.isFirst || route.settings.name == '/booking',
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.b;
    return PopScope(
      canPop: !paying,
      child: BookingPage(
        b: b,
        title: 'Plaćanje',
        step: 6,
        bottom: paying
            ? const LinearProgressIndicator()
            : action('Plati rezervaciju', pay),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    b.route,
                    style: const TextStyle(fontSize: 18, color: green),
                  ),
                  Text(b.dateLabel),
                  for (final segment in b.segments)
                    Text(
                      '${segment.flight.number} · ${segment.flight.departure} · Sedišta: ${segment.seats.values.join(", ")}',
                    ),
                  for (final person in b.passengers)
                    Text("${person['first']} ${person['last']}"),
                ],
              ),
            ),
            priceSummary(b),
            panel(
              const Row(
                children: [
                  Icon(Icons.lock_outline, color: green),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Stripe probno plaćanje. Koristite samo testnu karticu. Nema stvarne naplate.',
                      style: TextStyle(color: green, height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
            if (paying) const Text('Proveravamo plaćanje…'),
          ],
        ),
      ),
    );
  }
}
