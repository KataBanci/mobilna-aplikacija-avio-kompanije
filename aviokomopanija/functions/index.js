const {
  onCall,
  onRequest,
  HttpsError,
} = require('firebase-functions/v2/https');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const Stripe = require('stripe');
const { createHash } = require('node:crypto');
const { check, quote, available, matches } = require('./booking');

initializeApp();
const db = getFirestore();
const payments = db.collection('stripePayments');
const options = { secrets: ['STRIPE_SECRET_KEY'] };
const valid = (id) => typeof id === 'string' && /^[a-zA-Z0-9]{20}$/.test(id);
function stripe() {
  const key = process.env.STRIPE_SECRET_KEY;
  check(
    process.env.FUNCTIONS_EMULATOR === 'true' &&
      key?.startsWith('sk_test_') &&
      process.env.STRIPE_PUBLISHABLE_KEY?.startsWith('pk_test_'),
    'Proverite Stripe Sandbox podešavanja.',
  );
  return new Stripe(key);
}
async function identity(req) {
  // Explicitly verify the online token even in the local Functions emulator.
  const token = req.rawRequest
    .get('authorization')
    ?.match(/^Bearer (.+)$/i)?.[1];
  const user =
    token &&
    (await getAuth()
      .verifyIdToken(token)
      .catch(() => null));
  if (!user || req.auth?.uid !== user.uid)
    throw new HttpsError('unauthenticated', 'Prijavite se ponovo.');
  check(
    (await db.collection('users').doc(user.uid).get()).data()?.status ===
      'Aktivan',
    'Nalog nije aktivan.',
  );
  check(valid(req.data?.reference));
  return user.uid;
}
function legs(b) {
  return [
    [b.outboundInstance, b.flight, b.date, b.outboundSeats],
    [b.returnInstance, b.returnFlight, b.returnDate, b.inboundSeats],
  ].filter(([key]) => key);
}
async function locks(tx, b) {
  return Promise.all(
    legs(b).map(async ([key, flight, date, seats]) => {
      const [instance, hold] = await tx.getAll(
        db.collection('flightInstances').doc(key),
        db.collection('stripeHolds').doc(key),
      );
      return {
        flight,
        date,
        seats,
        instance,
        hold,
        occupied: instance.data()?.seats ?? [],
        held: hold.data() ?? {},
      };
    }),
  );
}
// Firestore serializes ownership. Stripe's stable key covers crashes after create.
async function resolvePayment(ref, api, requestCancel = false) {
  const claim = await db.runTransaction(async (tx) => {
    const p = (await tx.get(ref)).data();
    if (p.status !== 'pending') return { p };
    const cancelling =
      requestCancel || p.cancelRequested || p.expires <= Date.now();
    if (cancelling && !p.cancelRequested) {
      tx.update(ref, { cancelRequested: true });
      p.cancelRequested = true;
    }
    if (p.intent) return { p };
    if (p.creatingUntil > Date.now()) return { p, busy: true };
    const creatingUntil = Date.now() + 60000;
    tx.update(ref, { creatingUntil });
    return { p, creatingUntil };
  });
  let { p } = claim;
  if (p.status !== 'pending') return { status: p.status };
  if (claim.busy) return { status: 'processing' };
  if (!p.intent) {
    const started = p.started ?? p.expires - 15 * 60 * 1000;
    let created;
    if (Date.now() - started < 23 * 3600000) {
      created = await api.paymentIntents.create(
        {
          amount: p.amount,
          currency: 'eur',
          payment_method_types: ['card'],
          metadata: { uid: p.uid, reference: ref.id },
        },
        { idempotencyKey: 'airvista-' + ref.id },
      );
    } else {
      // An old key may be pruned. Never replay create outside the safe window.
      for await (const pi of api.paymentIntents.list({
        created: {
          gte: Math.floor(started / 1000) - 300,
          lte: Math.floor(started / 1000) + 24 * 3600,
        },
        limit: 100,
      })) {
        if (pi.metadata.reference === ref.id && pi.metadata.uid === p.uid) {
          created = pi;
          break;
        }
      }
      if (!created) {
        // No secret could have been returned before the intent was persisted.
        return release(ref, null, claim.creatingUntil);
      }
    }
    check(
      !created.livemode &&
        created.amount === p.amount &&
        created.currency === 'eur' &&
        created.metadata.uid === p.uid &&
        created.metadata.reference === ref.id,
    );
    p = await db.runTransaction(async (tx) => {
      const latest = (await tx.get(ref)).data();
      if (
        latest.status !== 'pending' ||
        latest.creatingUntil !== claim.creatingUntil
      )
        return latest;
      tx.update(ref, {
        intent: created.id,
        creatingUntil: FieldValue.delete(),
      });
      return { ...latest, intent: created.id };
    });
    if (p.status !== 'pending') return { status: p.status };
    if (p.intent !== created.id) return { status: 'processing' };
  }
  // A replayed create response represents the original status, not today's.
  let pi = await api.paymentIntents.retrieve(p.intent);
  check(!pi.livemode && pi.amount === p.amount && pi.currency === 'eur');
  if (
    (p.cancelRequested || p.expires <= Date.now()) &&
    !['succeeded', 'processing', 'canceled'].includes(pi.status)
  ) {
    try {
      pi = await api.paymentIntents.cancel(p.intent);
    } catch (error) {
      pi = await api.paymentIntents.retrieve(p.intent);
      if (!['succeeded', 'processing', 'canceled'].includes(pi.status))
        throw error;
    }
  }
  if (pi.status === 'canceled') return release(ref, p.intent);
  const latest = (await ref.get()).data();
  if (latest.status !== 'pending') return { status: latest.status };
  if (latest.cancelRequested || latest.expires <= Date.now())
    return { status: 'processing' };
  return { status: state(pi), clientSecret: pi.client_secret };
}
async function release(ref, intent, creatingUntil) {
  return db.runTransaction(async (tx) => {
    const current = (await tx.get(ref)).data();
    if (current.status !== 'pending') return { status: current.status };
    if (
      current.intent !== intent ||
      (!intent && current.creatingUntil !== creatingUntil)
    )
      return { status: 'processing' };
    for (const { hold, held, seats } of await locks(tx, current.booking)) {
      for (const s of seats) if (held[s] === ref.id) delete held[s];
      tx.set(hold.ref, held);
    }
    tx.update(ref, {
      status: 'cancelled',
      booking: FieldValue.delete(),
      expires: FieldValue.delete(),
      creatingUntil: FieldValue.delete(),
    });
    return { status: 'cancelled' };
  });
}
async function cleanup(api, skip) {
  const expired = await payments
    .where('expires', '<=', Date.now())
    .limit(10)
    .get();
  await Promise.allSettled(
    expired.docs
      .filter((doc) => doc.id !== skip)
      .map((doc) => resolvePayment(doc.ref, api, true)),
  );
}
function state(pi) {
  if (pi.status === 'canceled') return 'cancelled';
  if (pi.status === 'requires_payment_method')
    return pi.last_payment_error ? 'failed' : 'pending';
  return pi.status === 'requires_action' ? 'pending' : 'processing';
}
exports.createStripePayment = onCall(options, async (req) => {
  const uid = await identity(req);
  const api = stripe();
  const d = req.data;
  const ref = payments.doc(d.reference);
  const canonical = (_, v) =>
    v && typeof v === 'object' && !Array.isArray(v)
      ? Object.fromEntries(
          Object.keys(v)
            .sort()
            .map((k) => [k, v[k]]),
        )
      : v;
  const hash = createHash('sha256')
    .update(JSON.stringify(d, canonical))
    .digest('hex');
  await cleanup(api, ref.id);
  const p = await db.runTransaction(async (tx) => {
    const old = (await tx.get(ref)).data();
    if (old) {
      check(old.uid === uid);
      if (old.hash !== hash)
        throw new HttpsError('already-exists', 'Podaci su promenjeni.');
      return old;
    }
    async function flight(id) {
      check(
        typeof id === 'string' &&
          id.length > 0 &&
          id.length < 500 &&
          !id.includes('/'),
      );
      const data = (await tx.get(db.collection('flights').doc(id))).data();
      check(data && data.id === id, 'Let nije dostupan.');
      return data;
    }
    const b = quote(
      d,
      await flight(d.flight?.id),
      d.roundTrip ? await flight(d.returnFlight?.id) : null,
    );
    check(!(await tx.get(db.collection('reservations').doc(ref.id))).exists);
    for (const { seats, occupied, hold, held } of await locks(tx, b)) {
      available(seats, occupied, held);
      for (const seat of seats) held[seat] = ref.id;
      tx.set(hold.ref, held);
    }
    const payment = {
      uid,
      hash,
      booking: b,
      amount: b.total * 100,
      status: 'pending',
      intent: null,
      started: Date.now(),
      expires: Date.now() + 15 * 60 * 1000,
    };
    tx.create(ref, payment);
    return payment;
  });
  if (p.status !== 'pending') return { status: p.status, reference: ref.id };
  const result = await resolvePayment(ref, api);
  return {
    reference: ref.id,
    ...result,
    publishableKey: process.env.STRIPE_PUBLISHABLE_KEY,
  };
});

exports.stripePaymentStatus = onCall(options, async (req) => {
  const uid = await identity(req);
  const ref = payments.doc(req.data.reference);
  const p = (await ref.get()).data();
  if (p?.uid !== uid)
    throw new HttpsError('permission-denied', 'Plaćanje nije dostupno.');
  if (p.status !== 'pending') return { status: p.status };
  const { status } = await resolvePayment(
    ref,
    stripe(),
    req.data.cancel === true,
  );
  return { status };
});

exports.stripeWebhook = onRequest(
  { secrets: ['STRIPE_SECRET_KEY', 'STRIPE_WEBHOOK_SECRET'] },
  async (req, res) => {
    let event;
    try {
      event = stripe().webhooks.constructEvent(
        req.rawBody,
        req.get('stripe-signature'),
        process.env.STRIPE_WEBHOOK_SECRET,
      );
    } catch {
      return res.sendStatus(400);
    }
    if (event.livemode || event.type !== 'payment_intent.succeeded')
      return res.sendStatus(204);
    const pi = event.data.object;
    const id = pi.metadata?.reference;
    if (!valid(id)) return res.sendStatus(204);
    const ref = payments.doc(id);
    const ok = await db.runTransaction(async (tx) => {
      const p = (await tx.get(ref)).data();
      if (!p || !matches(pi, p, id)) return false;
      if (p.status === 'paid') return true;
      if (p.status !== 'pending') return false;
      const b = p.booking;
      for (const {
        flight,
        date,
        seats,
        instance,
        occupied,
        hold,
        held,
      } of await locks(tx, b)) {
        check(seats.every((s) => held[s] === id && !occupied.includes(s)));
        for (const s of seats) delete held[s];
        tx.set(hold.ref, held);
        tx.set(instance.ref, {
          flightId: flight.id,
          date,
          day: date.toDate().toISOString().slice(0, 10),
          seats: [...occupied, ...seats],
          lastReservation: id,
        });
      }
      const createdAt = FieldValue.serverTimestamp();
      tx.create(db.collection('reservations').doc(id), {
        ...b,
        userId: p.uid,
        reference: id,
        status: 'Potvrđena',
        flightStatus: null,
        paymentMethod: 'Platna kartica',
        paymentStatus: 'paid',
        paymentIntentId: pi.id,
        paymentAmount: p.amount,
        paymentCurrency: 'eur',
        paidAt: createdAt,
        createdAt,
        history: ['Rezervacija potvrđena. Stripe testno plaćanje.'],
      });
      tx.set(db.collection('notifications').doc('confirmation-' + id), {
        userId: p.uid,
        title: 'Rezervacija potvrđena',
        body: id + ' · ' + b.origin + ' – ' + b.destination,
        type: 'confirmation',
        reference: id,
        flightId: null,
        createdAt,
        isRead: false,
      });
      tx.update(ref, {
        status: 'paid',
        event: event.id,
        booking: FieldValue.delete(),
        expires: FieldValue.delete(),
      });
      return true;
    });
    res.sendStatus(ok ? 200 : 400);
  },
);
