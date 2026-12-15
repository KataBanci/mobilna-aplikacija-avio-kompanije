// Run only inside firebase emulators:exec with demo-airvista.
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { test } = require('node:test');
const { getFirestore, Timestamp } = require('firebase-admin/firestore');
const Stripe = require('stripe');
test('Potpis, pogrešan iznos i ponovljena dostava', async (t) => {
  assert.match(
    process.env.FIRESTORE_EMULATOR_HOST || '',
    /^(localhost|127\.0\.0\.1):\d+$/,
  );
  assert.equal(process.env.GCLOUD_PROJECT, 'demo-airvista');
  const secret = 'whsec_' + randomUUID();
  Object.assign(process.env, {
    FUNCTIONS_EMULATOR: 'true',
    STRIPE_SECRET_KEY: 'sk_test_' + randomUUID(),
    STRIPE_PUBLISHABLE_KEY: 'pk_test_' + randomUUID(),
    STRIPE_WEBHOOK_SECRET: secret,
  });
  const { stripeWebhook } = require('./index');
  const db = getFirestore();
  const ref = db.collection('stripePayments').doc();
  const id = ref.id,
    key = 'fixture~2099-01-01';
  const booking = {
    flight: { id: 'fixture' },
    date: Timestamp.fromDate(new Date('2099-01-01')),
    outboundSeats: ['2A'],
    outboundInstance: key,
    origin: 'BEG',
    destination: 'FCO',
    total: 89,
  };
  await ref.set({
    booking,
    uid: 'fixture',
    intent: 'pi_fixture',
    amount: 8900,
    status: 'pending',
  });
  await db.collection('stripeHolds').doc(key).set({ '2A': id });
  const stripe = new Stripe(process.env.STRIPE_SECRET_KEY);
  async function send(amount, signingKey = secret) {
    const payload = JSON.stringify({
      type: 'payment_intent.succeeded',
      id: 'evt_fixture',
      livemode: false,
      data: {
        object: {
          id: 'pi_fixture',
          amount,
          amount_received: amount,
          currency: 'eur',
          livemode: false,
          status: 'succeeded',
          metadata: { uid: 'fixture', reference: id },
        },
      },
    });
    const signature = stripe.webhooks.generateTestHeaderString({
      payload,
      secret: signingKey,
    });
    let code;
    await stripeWebhook(
      { rawBody: Buffer.from(payload), get: () => signature },
      {
        sendStatus: (c) => {
          code = c;
        },
      },
    );
    return code;
  }
  assert.equal(await send(8900, 'wrong'), 400);
  assert.equal(await send(1), 400);
  assert.equal((await ref.get()).data().status, 'pending');
  assert.equal(await send(8900), 200);
  assert.equal(await send(8900), 200);
  assert.deepEqual(
    (await db.collection('flightInstances').doc(key).get()).data().seats,
    ['2A'],
  );
  assert.equal(
    (await db.collection('reservations').doc(id).get()).data().paymentStatus,
    'paid',
  );
  await t.test(
    'Konkurentno kreiranje, otkazivanje i oporavak posle prekida',
    async (t) => {
      const { createStripePayment, stripePaymentStatus } = require('./index');
      const { getAuth } = require('firebase-admin/auth');
      const uid = 'fixture';
      t.mock.method(getAuth(), 'verifyIdToken', async () => ({ uid }));
      await db.doc('users/fixture').set({ status: 'Aktivan' });
      const flight = {
        id: 'concurrent',
        origin: 'BEG',
        destination: 'FCO',
        departure: '08:00',
        arrival: '09:00',
        price: 89,
        capacity: 12,
        status: 'Zakazan',
      };
      await db.doc('flights/concurrent').set(flight);
      const hold = db.doc('stripeHolds/concurrent~2099-01-02');
      const draft = {
        flight,
        origin: 'BEG',
        destination: 'FCO',
        date: '2099-01-02',
        roundTrip: false,
        adults: 1,
        children: 0,
        infants: 0,
        fare: 0,
        cabin: 'Biznis',
        extras: [],
        seats: { 0: '2A' },
        total: 189,
        passengers: [
          {
            first: 'Ana',
            last: 'Test',
            birth: '1.1.1995.',
            birthIso: '1995-01-01',
            nationality: 'Srbija',
            passport: 'XX123456',
            email: 'x@y.test',
            phone: '123',
          },
        ],
      };
      const request = (data) => ({
        data,
        auth: { uid },
        rawRequest: { get: () => 'Bearer fixture' },
      });
      const create = (reference) =>
        createStripePayment.run(request({ ...draft, reference }));
      const status = (reference, cancel = false) =>
        stripePaymentStatus.run(request({ reference, cancel }));
      const proto = Stripe.resources.PaymentIntents.prototype;
      const intents = new Map();
      const entered = Promise.withResolvers(),
        resume = Promise.withResolvers();
      let calls = 0;
      t.mock.method(proto, 'create', async (params, options) => {
        calls++;
        const key = options.idempotencyKey;
        if (!intents.has(key))
          intents.set(key, {
            ...params,
            id: key,
            livemode: false,
            status: 'requires_payment_method',
            client_secret: 'fixture',
          });
        if (calls === 1) {
          entered.resolve();
          await resume.promise;
        }
        if (calls === 2) throw Error('Prekinuta veza');
        return intents.get(key);
      });
      t.mock.method(proto, 'retrieve', async (id) => intents.get(id));
      t.mock.method(proto, 'cancel', async (id) => {
        const pi = { ...intents.get(id), status: 'canceled' };
        intents.set(id, pi);
        return pi;
      });
      const first = db.collection('stripePayments').doc();
      const running = create(first.id);
      await Promise.race([entered.promise, running]);
      assert.equal((await create(first.id)).status, 'processing');
      assert.equal(calls, 1);
      assert.equal((await status(first.id, true)).status, 'processing');
      assert.equal((await hold.get()).data()['2A'], first.id);
      const second = db.collection('stripePayments').doc();
      await assert.rejects(create(second.id), /zauzeto/);
      resume.resolve();
      assert.equal((await running).status, 'cancelled');
      assert.equal((await status(first.id)).status, 'cancelled');
      assert.deepEqual((await hold.get()).data(), {});
      await assert.rejects(create(second.id), /Prekinuta veza/);
      assert.equal((await second.get()).data().intent, null);
      assert.equal((await hold.get()).data()['2A'], second.id);
      await second.update({ creatingUntil: 0 });
      assert.equal((await create(second.id)).status, 'pending');
      assert.equal(intents.size, 2);
      assert.equal((await second.get()).data().intent, 'airvista-' + second.id);
      assert.equal((await status(second.id, true)).status, 'cancelled');
      const old = db.collection('stripePayments').doc();
      assert.equal((await create(old.id)).status, 'pending');
      const before = calls;
      await old.update({
        started: Date.now() - 25 * 3600000,
        expires: Date.now() - 1,
        intent: null,
      });
      t.mock.method(proto, 'list', async function* () {
        yield* intents.values();
      });
      assert.equal((await status(old.id)).status, 'cancelled');
      assert.equal(calls, before);
      assert.equal(intents.get('airvista-' + old.id).status, 'canceled');
      assert.deepEqual((await hold.get()).data(), {});
    },
  );
  await db.terminate();
});
