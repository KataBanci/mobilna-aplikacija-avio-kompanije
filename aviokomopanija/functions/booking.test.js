const { test } = require('node:test');
const assert = require('node:assert/strict');
const { available, quote, matches } = require('./booking');
const f = {
  id: 'a',
  origin: 'BEG',
  destination: 'FCO',
  price: 89,
  departure: '08:00',
  arrival: '10:00',
  capacity: 8,
};
const d = {
  flight: f,
  origin: 'BEG',
  destination: 'FCO',
  date: '2099-01-02',
  roundTrip: false,
  adults: 1,
  children: 0,
  infants: 0,
  fare: 1,
  extras: [0],
  cabin: 'Ekonomska',
  seats: { 0: '1A' },
  total: 163,
  passengers: [
    {
      first: 'Ana',
      last: 'Test',
      birth: '1.1.1995.',
      birthIso: '1995-01-01',
      passport: 'AA123456',
      nationality: 'Srbija',
      email: 'ana@example.test',
      phone: '123',
    },
  ],
};
test('Katalog, tarifa, prtljag i prvi red', () => {
  assert.equal(quote(d, f, null).total, 163);
  assert.throws(() =>
    quote({ ...d, total: 1, flight: { ...f, price: 1 } }, f, null),
  );
  assert.throws(() => quote({ ...d, seats: { 0: '2C' } }, f, null));
  const back = { ...f, id: 'b', origin: 'FCO', destination: 'BEG', price: 105 };
  assert.equal(
    quote(
      {
        ...d,
        roundTrip: true,
        returnFlight: back,
        returnDate: '2099-01-03',
        returnSeats: { 0: '1B' },
        total: 313,
      },
      f,
      back,
    ).total,
    313,
  );
});
test('Zauzeto ili zadržano sedište', () => {
  assert.throws(() => available(['1A'], ['1A'], {}));
  assert.throws(() => available(['1A'], [], { '1A': 'other' }));
  available(['1A'], ['1B'], {});
});
test('Provera iznosa, režima, vlasnika i valute', () => {
  const p = { intent: 'pi_unit', amount: 16300, uid: 'u' };
  const pi = {
    id: p.intent,
    metadata: { reference: 'r', uid: 'u' },
    amount: p.amount,
    amount_received: p.amount,
    currency: 'eur',
    livemode: false,
    status: 'succeeded',
  };
  assert.ok(matches(pi, p, 'r'));
  for (const bad of [
    { amount_received: 1 },
    { livemode: true },
    { status: 'canceled' },
    { status: 'requires_payment_method' },
    { currency: 'usd' },
    { metadata: { reference: 'r', uid: 'v' } },
  ])
    assert.ok(!matches({ ...pi, ...bad }, p, 'r'));
});

test('Biznis doplata samo u jednom smeru, sve usluge i tarifa 2', () => {
  const b = {
    ...d,
    cabin: 'Biznis',
    extras: [0, 1, 2, 3],
    fare: 2,
    total: 325,
  };
  assert.equal(quote(b, f, null).total, 325);
  const back = { ...f, id: 'b', origin: 'FCO', destination: 'BEG', price: 105 };
  const round = {
    ...b,
    roundTrip: true,
    returnFlight: back,
    returnDate: '2099-01-03',
    returnSeats: { 0: '2A' },
    total: 390,
  };
  assert.equal(quote(round, f, back).total, 390);
  assert.throws(() => quote({ ...round, total: 490 }, f, back));
});
test('Kalendarski datum i prelazak u drugu kategoriju na povratku', (t) => {
  t.mock.method(Date, 'now', () => Date.parse('2026-01-01'));
  const back = { ...f, id: 'b', origin: 'FCO', destination: 'BEG', price: 105 };
  const adult = d.passengers[0];
  for (const birthIso of [
    '1995-02-30',
    '1995-01-01T12:00:00',
    '1995-01-02',
    '2100-01-01',
  ]) {
    assert.throws(() =>
      quote({ ...d, passengers: [{ ...adult, birthIso }] }, f, null),
    );
  }
  for (const year of [2014, 2024]) {
    const child = year === 2014;
    const passenger = {
      ...adult,
      birthIso: year + '-05-03T00:00:00.000',
      birth: '3.5.' + year + '.',
    };
    const b = {
      ...d,
      date: '2026-05-01',
      returnDate: '2026-05-02',
      roundTrip: true,
      returnFlight: back,
      children: child ? 1 : 0,
      infants: child ? 0 : 1,
      passengers: [adult, passenger],
      seats: child ? { 0: '1A', 1: '2A' } : d.seats,
      returnSeats: child ? { 0: '1B', 1: '2B' } : { 0: '1B' },
      total: 596,
    };
    assert.equal(quote(b, f, back).total, 596);
    assert.throws(
      () => quote({ ...b, returnDate: '2026-05-03' }, f, back),
      /uzrast/,
    );
    assert.throws(
      () =>
        quote({ ...b, date: '2026-05-03', returnDate: '2026-05-04' }, f, back),
      /uzrast/,
    );
  }
});
