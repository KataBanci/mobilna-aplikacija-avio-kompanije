const { HttpsError } = require('firebase-functions/v2/https');
const { Timestamp } = require('firebase-admin/firestore');

function check(ok, message = 'Proverite podatke o rezervaciji.') {
  if (!ok) throw new HttpsError('failed-precondition', message);
}
function day(value) {
  check(typeof value === 'string' && /^\d{4}-\d\d-\d\d$/.test(value));
  const date = new Date(value);
  check(
    Number.isFinite(+date) &&
      date.toISOString().startsWith(value) &&
      value >= new Date(Date.now()).toISOString().slice(0, 10),
  );
  return Timestamp.fromDate(date);
}
function quote(d, flight, back) {
  const {
    adults,
    children,
    infants,
    fare,
    cabin,
    extras,
    roundTrip,
    passengers,
  } = d;
  const count = adults + children + infants;
  check(
    [adults, children, infants, fare].every(
      (n) => Number.isInteger(n) && n >= 0,
    ) &&
      adults > 0 &&
      infants <= adults &&
      count <= 9 &&
      fare <= 2 &&
      ['Ekonomska', 'Biznis'].includes(cabin) &&
      roundTrip === Boolean(back),
  );
  check(
    Array.isArray(extras) &&
      extras.every((i) => [0, 1, 2, 3].includes(i)) &&
      new Set(extras).size === extras.length,
  );
  check(Array.isArray(passengers) && passengers.length === count);
  const date = day(d.date);
  const returnDate = back ? day(d.returnDate) : null;
  const people = passengers.map((p, i) => {
    const keys = [
      'first',
      'last',
      'birth',
      'birthIso',
      'nationality',
      'passport',
    ];
    if (!i) keys.push('email', 'phone');
    check(
      keys.every(
        (k) => typeof p?.[k] === 'string' && p[k].trim() && p[k].length <= 320,
      ) &&
        /^[a-zA-Z0-9]{6,12}$/.test(p.passport) &&
        /^\d{4}-\d{2}-\d{2}(?:T00:00:00(?:\.0{1,6})?Z?)?$/.test(p.birthIso) &&
        (i || /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(p.email)),
      'Proverite podatke o putnicima.',
    );
    const birthday = p.birthIso.slice(0, 10);
    const birth = new Date(birthday);
    check(
      Number.isFinite(+birth) &&
        birth.toISOString().startsWith(birthday) &&
        birthday >= '1920-01-01' &&
        birthday <= new Date(Date.now()).toISOString().slice(0, 10) &&
        p.birth ===
          [
            birth.getUTCDate(),
            birth.getUTCMonth() + 1,
            birth.getUTCFullYear(),
            '',
          ].join('.'),
      'Proverite datum rođenja.',
    );
    for (const travel of back ? [d.date, d.returnDate] : [d.date]) {
      const age =
        Number(travel.slice(0, 4)) -
        birth.getUTCFullYear() -
        (travel.slice(5) < birthday.slice(5) ? 1 : 0);
      check(
        i < adults
          ? age >= 12
          : i < adults + children
            ? age >= 2 && age < 12
            : age >= 0 && age < 2,
        'Proverite uzrast putnika za svaki smer.',
      );
    }
    return Object.fromEntries(keys.map((k) => [k, p[k]]));
  });
  check(
    flight &&
      flight.origin === d.origin &&
      flight.destination === d.destination,
  );
  const { origin, destination } = flight;
  if (back) {
    check(
      back.origin === destination &&
        back.destination === origin &&
        d.returnDate >= d.date,
    );
    const arrival =
      flight.arrivalDate?.toDate().toISOString().slice(0, 10) ??
      new Date(
        date.toMillis() + (flight.arrival < flight.departure ? 86400000 : 0),
      )
        .toISOString()
        .slice(0, 10);
    check(
      d.returnDate > arrival ||
        (d.returnDate === arrival && back.departure > flight.arrival),
    );
  }
  let total =
    count *
    (extras.reduce((sum, i) => sum + [29, 12, 9, 11][i], 0) +
      (!back && cabin === 'Biznis' ? 100 : 0));
  function segment(f, when, selected, shown) {
    check(
      f.id === shown.id &&
        !['Otkazan', 'Završen'].includes(f.status) &&
        (!f.date || f.date.isEqual(when)) &&
        f.departure === shown.departure &&
        f.arrival === shown.arrival &&
        Number.isInteger(f.price) &&
        f.price >= 0,
      'Let je promenjen. Ponovite pretragu.',
    );
    const seats = Array.from(
      { length: adults + children },
      (_, i) => selected?.[i],
    );
    check(
      new Set(seats).size === seats.length &&
        seats.every(
          (s) =>
            typeof s === 'string' &&
            /^[1-9]\d{0,2}[A-F]$/.test(s) &&
            (parseInt(s) - 1) * 6 + s.charCodeAt(s.length - 1) - 64 <=
              f.capacity,
        ),
    );
    total +=
      (f.price + fare * 30) * count +
      seats.filter((s) => /^1[A-F]$/.test(s)).length * 15;
    return seats;
  }
  const outboundSeats = segment(flight, date, d.seats, d.flight);
  const inboundSeats = back
    ? segment(back, returnDate, d.returnSeats, d.returnFlight)
    : [];
  check(
    total === d.total && total > 0 && total < 1000000,
    'Cena se promenila. Ponovite pretragu.',
  );
  return {
    origin,
    destination,
    date,
    returnDate,
    roundTrip,
    adults,
    children,
    infants,
    cabin,
    flight,
    returnFlight: back,
    fare,
    extras,
    total,
    passengers: people,
    outboundSeats,
    inboundSeats,
    seats: { ...outboundSeats },
    returnSeats: { ...inboundSeats },
    outboundInstance: flight.id + '~' + d.date,
    returnInstance: back ? back.id + '~' + d.returnDate : null,
  };
}
function available(seats, occupied, holds) {
  check(
    seats.every((s) => !occupied.includes(s) && !holds[s]),
    'Sedište je zauzeto ili privremeno zadržano. Izaberite drugo sedište.',
  );
}
function matches(pi, p, id) {
  return (
    pi.livemode === false &&
    pi.status === 'succeeded' &&
    pi.id === p.intent &&
    pi.metadata?.reference === id &&
    pi.metadata.uid === p.uid &&
    pi.amount === p.amount &&
    pi.amount_received === p.amount &&
    pi.currency === 'eur'
  );
}
module.exports = { check, quote, available, matches };
