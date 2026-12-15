const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { assertFails, initializeTestEnvironment } = require('@firebase/rules-unit-testing');
const { initializeApp, deleteApp } = require('firebase/app');
const {
  getAuth, initializeAuth, inMemoryPersistence, connectAuthEmulator,
  createUserWithEmailAndPassword, signInWithEmailAndPassword, signOut,
} = require('firebase/auth');
const {
  doc, deleteDoc, getDocFromServer, getDocFromCache, setDoc, updateDoc, connectFirestoreEmulator,
  getFirestore, runTransaction, serverTimestamp, Timestamp, disableNetwork, enableNetwork,
} = require('firebase/firestore');

const projectId = 'demo-airvista';
const bookingStatus = 'Potvrđena';
const future = (days) => {
  const now = new Date();
  return Timestamp.fromDate(new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + days)));
};
const day = (timestamp) => timestamp.toDate().toISOString().slice(0, 10);
const makeFlight = (id, origin, destination, price) => ({
  id, number: id, airline: 'AirVista', origin, destination, departure: '08:20',
  arrival: '10:15', duration: '1 č 55 min', price, direct: true, aircraft: 'Airbus A320',
  status: 'Zakazan', date: null, arrivalDate: null, capacity: 180,
});
const outbound = makeFlight('JU530', 'Beograd (BEG)', 'Rim (FCO)', 89);
const inbound = makeFlight('JU531', outbound.destination, outbound.origin, 105);
const profile = (uid, email) => ({
  uid, email, name: 'Probni putnik', phone: '', status: 'Aktivan', role: 'user',
  registeredAt: serverTimestamp(), preferredPaymentMethod: 'Platna kartica', loyaltyMember: false,
});
const notice = (userId, title, type, reference = null) => ({
  userId, title, type, reference, body: 'Poruka za proveru', flightId: null,
  createdAt: serverTimestamp(), isRead: false,
});
const traveler = {
  first: 'Ana', last: 'Petrović', birth: '1.1.1995.', birthIso: '1995-01-01T00:00:00',
  nationality: 'Srbija', passport: 'XX123456', email: 'putnik@example.test', phone: '0641234567',
};

const lockKey = (flight, date) => [flight.id, day(date)].join('~');

async function book(db, uid, reference, seat, returnSeat, departure = future(14), totalOverride) {
  const returnDate = returnSeat == null ? null : future(18);
  const seatList = [seat].flat();
  const returnSeats = returnSeat == null ? [] : [returnSeat].flat();
  const legs = [{ flight: outbound, date: departure, seats: seatList }];
  if (returnSeat != null) legs.push({ flight: inbound, date: returnDate, seats: returnSeats });
  const ref = doc(db, 'reservations', reference);
  await getDocFromServer(doc(db, 'flights', outbound.id));
  return runTransaction(db, async (tx) => {
    if ((await tx.get(ref)).exists()) return;
    const locks = [];
    for (const leg of legs) {
      const key = lockKey(leg.flight, leg.date);
      const lock = doc(db, 'flightInstances', key);
      const old = (await tx.get(lock)).data()?.seats ?? [];
      if (leg.seats.some((seat) => old.includes(seat))) throw Error('Sedište je zauzeto');
      locks.push({ lock, old, ...leg });
    }
    for (const leg of locks) {
      tx.set(leg.lock, {
        flightId: leg.flight.id, date: leg.date, day: day(leg.date),
        seats: [...leg.old, ...leg.seats], lastReservation: reference,
      });
    }
    const total = (outbound.price + 30 + 29 + (returnSeat == null ? 0 : inbound.price + 30)) * seatList.length
      + legs.flatMap((leg) => leg.seats).filter((seat) => /^1[A-F]$/.test(seat)).length * 15;
    tx.set(ref, {
      userId: uid, origin: outbound.origin, destination: outbound.destination,
      date: departure, returnDate, roundTrip: returnSeat != null, adults: seatList.length, children: 0,
      infants: 0, cabin: 'Ekonomska', flight: outbound, returnFlight: returnSeat == null ? null : inbound,
      fare: 1, reference, flightStatus: null, status: bookingStatus, paymentMethod: 'Platna kartica',
      paymentStatus: 'Demonstraciono plaćanje potvrđeno', total: totalOverride ?? total, extras: [0],
      seats: { ...seatList }, returnSeats: { ...returnSeats }, passengers: seatList.map(() => traveler),
      history: ['Rezervacija potvrđena. Demonstraciono plaćanje.'],
      outboundInstance: locks[0].lock.id, returnInstance: locks[1]?.lock.id ?? null,
      outboundSeats: seatList, inboundSeats: returnSeats,
      createdAt: serverTimestamp(),
    });
    tx.set(doc(db, 'notifications', 'confirmation-' + reference),
      notice(uid, 'Rezervacija potvrđena', 'confirmation', reference));
  });
}

test('AirVista na izolovanim Firebase emulatorima', async (t) => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST && process.env.FIREBASE_AUTH_EMULATOR_HOST,
    'Pokrenite suite komandom firebase emulators:exec.');
  const env = await initializeTestEnvironment({
    projectId,
    firestore: { rules: readFileSync(join(__dirname, '../firestore.rules'), 'utf8') },
  });
  t.after(() => env.cleanup());
  const createClient = (name) => {
    const app = initializeApp({ projectId, apiKey: 'demo-airvista' }, name);
    t.after(() => deleteApp(app));
    const auth = initializeAuth(app, { persistence: inMemoryPersistence });
    connectAuthEmulator(auth, 'http://' + process.env.FIREBASE_AUTH_EMULATOR_HOST, { disableWarnings: true });
    const db = getFirestore(app);
    const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(':');
    connectFirestoreEmulator(db, host, Number(port));
    return { app, auth, db };
  };

  const seed = (...args) => env.withSecurityRulesDisabled(ctx => book(ctx.firestore(), ...args));
  const first = createClient('putnik1');
  const second = createClient('putnik2');
  const salt = Date.now();
  const email = 'putnik-' + salt + '@example.test';
  const password = 'Probna-lozinka-123!';
  let uid;
  let uid2;
  let staff;
  const guest = env.unauthenticatedContext().firestore();
  await t.test('registracija, postojeći imejl, pogrešna lozinka, prijava i odjava', async () => {
    uid = (await createUserWithEmailAndPassword(first.auth, email, password)).user.uid;
    uid2 = (await createUserWithEmailAndPassword(second.auth, 'drugi-' + email, password)).user.uid;
    await setDoc(doc(first.db, 'users', uid), profile(uid, email));
    await setDoc(doc(second.db, 'users', uid2), profile(uid2, 'drugi-' + email));
    await assert.rejects(createUserWithEmailAndPassword(first.auth, email, password),
      { code: 'auth/email-already-in-use' });
    await signOut(first.auth);
    assert.equal(first.auth.currentUser, null);
    await assert.rejects(signInWithEmailAndPassword(first.auth, email, 'pogrešna'));
    await signInWithEmailAndPassword(first.auth, email, password);
    assert.equal(getAuth(first.app).currentUser.uid, uid);
  });

  await t.test('profil, privatni podaci i zabrana samostalnog dodeljivanja uloge', async () => {
    await updateDoc(doc(first.db, 'users', uid), { phone: '064 123 4567' });
    const profileRef = doc(first.db, 'users', uid);
    await assertFails(updateDoc(profileRef, { preferredPaymentMethod: 'drugo' }));
    await env.withSecurityRulesDisabled(ctx =>
      updateDoc(doc(ctx.firestore(), 'users', uid), { preferredPaymentMethod: 'staro' }));
    await updateDoc(profileRef, { phone: '064123456' });
    await updateDoc(profileRef, { phone: '064 123 4567' });
    await updateDoc(profileRef, { preferredPaymentMethod: 'Platna kartica' });
    await assertFails(updateDoc(doc(first.db, 'users', uid), { role: 'admin' }));
    await assertFails(getDocFromServer(doc(second.db, 'users', uid)));
    await setDoc(doc(first.db, 'users', uid, 'private', 'recent'), { items: ['rim'] });
    await assertFails(setDoc(doc(first.db, 'users', uid, 'private', 'recent'), { items: ['a','b','c','d','e','f'] }));
    await assertFails(getDocFromServer(doc(second.db, 'users', uid, 'private', 'recent')));
    const reloaded = createClient('ponovno-pokretanje');
    await signInWithEmailAndPassword(reloaded.auth, email, password);
    assert.equal((await getDocFromServer(doc(reloaded.db, 'users', uid))).data().phone, '064 123 4567');
  });

  await t.test('administrator, javni katalog, nedozvoljene izmene i blokiranje', async () => {
    staff = createClient('administrator');
    const staffEmail = 'android-admin@example.test';
    const adminUid = (await createUserWithEmailAndPassword(staff.auth, staffEmail, password)).user.uid;
    await setDoc(doc(staff.db, 'users', adminUid), profile(adminUid, staffEmail));
    await env.withSecurityRulesDisabled(async (context) => {
      await updateDoc(doc(context.firestore(), 'users', adminUid), { role: 'admin' });
    });
    await signOut(staff.auth);
    await signInWithEmailAndPassword(staff.auth, staffEmail, password);
    assert.equal((await getDocFromServer(doc(staff.db, 'users', adminUid))).data().role, 'admin');
    await setDoc(doc(staff.db, 'flights', outbound.id), outbound);
    await setDoc(doc(staff.db, 'flights', inbound.id), inbound);
    assert.equal((await getDocFromServer(doc(guest, 'flights', outbound.id))).data().price, 89);
    await assertFails(updateDoc(doc(first.db, 'flights', outbound.id), { price: 1 }));
    await updateDoc(doc(staff.db, 'users', uid2), { status: 'Blokiran' });
    await assertFails(updateDoc(doc(second.db, 'users', uid2), { status: 'Aktivan' }));
    await assertFails(setDoc(doc(second.db, 'users', uid2, 'private', 'recent'), { items: ['rim'] }));
    await updateDoc(doc(staff.db, 'users', uid2), { status: 'Aktivan' });
  });

  await t.test('destinacije, omiljeni letovi i vlasništvo nad recenzijama', async () => {
    await setDoc(doc(staff.db, 'cities', 'rim'), {
      id: 'rim', name: 'Rim', country: 'Italija', file: 'rome.jpg', slogan: 'Večni grad',
      about: 'Glavni grad Italije.', attractions: ['Koloseum'], airport: 'Rim (FCO)',
      gallery: [], bestTime: '', currency: '', language: '', timezone: '', budget: '',
    });
    assert.equal((await getDocFromServer(doc(guest, 'cities', 'rim'))).data().file, 'rome.jpg');
    const favorite = doc(first.db, 'users', uid, 'favorites', lockKey(outbound, future(14)));
    await setDoc(favorite, { flight: outbound, date: future(14), createdAt: serverTimestamp() });
    await assertFails(getDocFromServer(doc(second.db, 'users', uid, 'favorites', favorite.id)));
    const review = doc(first.db, 'reviews', 'rim~' + uid);
    await setDoc(review, {
      cityId: 'rim', userId: uid, name: 'Probni putnik', stars: 4, comment: 'Odlična destinacija.',
      createdAt: serverTimestamp(),
    });
    assert.equal((await getDocFromServer(doc(guest, 'reviews', review.id))).data().stars, 4);
    await assertFails(updateDoc(doc(second.db, 'reviews', review.id), { stars: 1 }));
    await updateDoc(review, { stars: 5 });
    await deleteDoc(review);
    assert.equal((await getDocFromServer(doc(guest, 'reviews', review.id))).exists(), false);
  });

  await t.test('jednosmerna rezervacija, ponovljeni zahtev, potvrda i privatnost', async () => {
    await assertFails(book(first.db, uid, 'one-way', '3A'));
    await assertFails(setDoc(doc(first.db, 'stripePayments','forged'), {status:'paid'}));
    await assertFails(setDoc(doc(first.db, 'stripeHolds','forged'), {'1A':'fake'}));
    await seed(uid, 'one-way', '3A');
    await seed(uid, 'one-way', '3A');
    const ref = doc(first.db, 'reservations', 'one-way');
    assert.equal((await getDocFromServer(ref)).data().total, 148);
    await assertFails(getDocFromServer(doc(second.db, 'reservations', 'one-way')));
    await assertFails(updateDoc(ref, { paymentStatus: 'paid' }));
    await assertFails(updateDoc(doc(staff.db,'reservations','one-way'), {paymentStatus:'paid'}));
    const confirmation = doc(first.db, 'notifications', 'confirmation-one-way');
    await updateDoc(confirmation, { isRead: true });
    assert.equal((await getDocFromServer(confirmation)).data().isRead, true);
    await assertFails(setDoc(doc(first.db, 'notifications', 'forged-notice'),
      notice(uid2, 'Lažno obaveštenje', 'admin')));
    await setDoc(doc(staff.db, 'notifications', 'admin-notice'), notice(uid2, 'Izmena reda letenja', 'admin'));
    assert.equal((await getDocFromServer(doc(second.db, 'notifications', 'admin-notice'))).data().isRead, false);
  });

  await t.test('povratno sedište, ponovni izbor, zamrznuta cena i pokušaj pogrešne cene', async () => {
    await seed(uid, 'round-trip', '1A', '1B');
    const reservation = (await getDocFromServer(doc(first.db, 'reservations', 'round-trip'))).data();
    assert.equal(reservation.total, 313);
    await assert.rejects(book(second.db, uid2, 'second-round-trip', '4A', '1B'), /zauzeto/);
    assert.equal((await getDocFromServer(doc(second.db, 'reservations', 'second-round-trip'))).exists(), false);
    const lockRef = doc(guest, 'flightInstances', lockKey(outbound, future(14)));
    assert.equal((await getDocFromServer(lockRef)).data().seats.includes('4A'), false);
    await seed(uid2, 'second-round-trip', '4A', '4B');
    await assertFails(book(second.db, uid2, 'fake-price', '2A', null, future(14), 1));
    await updateDoc(doc(staff.db, 'flights', outbound.id), { price: 1000 });
    assert.equal((await getDocFromServer(doc(first.db, 'reservations', 'round-trip'))).data().flight.price, 89);
    await updateDoc(doc(staff.db, 'flights', outbound.id), { price: 89 });
  });

  await t.test('dva uređaja konkurišu za isto sedište i otkazivanje oslobađa oba smera', async () => {
    const results = await Promise.allSettled([
      seed(uid, 'race-first', '6A'), seed(uid2, 'race-second', '6A'),
    ]);
    assert.equal(results.filter((r) => r.status === 'fulfilled').length, 1);
    await env.withSecurityRulesDisabled(ctx => updateDoc(
      doc(ctx.firestore(), 'reservations', 'round-trip'),
      { paymentStatus: 'paid', paymentIntentId: 'pi_fixture', paymentAmount: 31300 },
    ));
    const flightRef = doc(staff.db, 'flights', inbound.id);
    await assertFails(deleteDoc(flightRef));
    await assertFails(deleteDoc(doc(first.db,'flights',inbound.id)));
    await updateDoc(flightRef,{status:'Otkazan'});
    const cancelRef = doc(staff.db, 'reservations', 'round-trip');
    await assertFails(updateDoc(cancelRef, { status: 'Otkazana' }));
    await assertFails(updateDoc(cancelRef, { paymentAmount: 1 }));
    await assertFails(updateDoc(doc(first.db, 'reservations', 'round-trip'), { status: 'Otkazana' }));
    await runTransaction(staff.db, async (tx) => {
      const booking = (await tx.get(cancelRef)).data();
      const refs = [doc(staff.db, 'flightInstances', booking.outboundInstance),
        doc(staff.db, 'flightInstances', booking.returnInstance)];
      const snapshots = await Promise.all(refs.map((ref) => tx.get(ref)));
      for (const [i, snapshot] of snapshots.entries()) {
        const removed = i === 0 ? booking.outboundSeats : booking.inboundSeats;
        tx.update(snapshot.ref, {
          seats: snapshot.data().seats.filter((seat) => !removed.includes(seat)),
          lastReservation: cancelRef.id,
        });
      }
      tx.update(cancelRef, { status: 'Otkazana' });
    });
    const cancelled=(await getDocFromServer(cancelRef)).data();
    assert.equal(cancelled.status,'Otkazana');
    assert.equal(cancelled.paymentStatus, 'paid');
    assert.equal(cancelled.paymentAmount, 31300);
    assert.equal(cancelled.paymentIntentId, 'pi_fixture');
    for(const [key,seat] of [[cancelled.outboundInstance,'1A'],[cancelled.returnInstance,'1B']]){
      const instance=doc(staff.db,'flightInstances',key);
      assert.ok(!(await getDocFromServer(instance)).data().seats.includes(seat));
      await assertFails(updateDoc(instance,{seats:[]}));
    }
    await updateDoc(flightRef,{status:'Zakazan'});
    await seed(uid, 'reuse-both', '1A', '1B');
  });

  await t.test('povratna rezervacija za devet putnika', async () => {
    const group = ['8A', '8B', '8C', '8D', '8E', '8F', '9A', '9B', '9C'];
    await seed(uid, 'group', group, group);
    const saved = (await getDocFromServer(doc(first.db, 'reservations', 'group'))).data();
    assert.equal(saved.inboundSeats.length, 9);
    assert.equal(saved.total, 2547);
  });

  await t.test('rezervacija se ponovo učitava, katalog je u kešu, plaćanje van mreže staje', async () => {
    const client = createClient('drugi-uredjaj');
    await signInWithEmailAndPassword(client.auth, email, password);
    assert.equal((await getDocFromServer(doc(client.db, 'reservations', 'one-way'))).data().userId, uid);
    const flight = doc(client.db, 'flights', outbound.id);
    await getDocFromServer(flight);
    await disableNetwork(client.db);
    assert.equal((await getDocFromCache(flight)).data().price, 89);
    await assert.rejects(book(client.db, uid, 'offline', '9A'), { code: 'unavailable' });
    await enableNetwork(client.db);
    assert.equal((await getDocFromServer(doc(client.db, 'reservations', 'offline'))).exists(), false);
  });
});
