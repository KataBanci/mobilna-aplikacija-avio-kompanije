# AirVista · Vežbe 9

Plaćanje je dostupno u Android debug aplikaciji uz USE_LOCAL_STRIPE_FUNCTIONS=true. Koristi Stripe Sandbox, online Auth i Firestore projekta aviokompanija-df04e i lokalne Functions na portu 5001. Testni upisi u online bazu ostaju u njoj. Koristite probni nalog, izmišljene podatke putnika i namenski testni let.

## Priprema

1. Pre prve online probe uporedite aktivna Firestore pravila sa firestore.rules i objavite pregledana pravila u Firebase Console. Lokalna izmena sama ne štiti online bazu. Sačuvajte eventualne dodatne online izmene. Ne objavljujte Functions i ne uključujte Blaze.
2. Servisni JSON za taj projekat držite izvan Git repozitorijuma, na primer u C:\Users\PC\AirVista-private\firebase-admin.json. Ograničite pristup privatnom fajlu. U terminalu 2 zamenite putanju svojom.
3. U functions/.env.local unesite STRIPE_PUBLISHABLE_KEY sa prefiksom pk_test_. U functions/.secret.local unesite STRIPE_SECRET_KEY sa prefiksom sk_test_ iz istog Sandbox naloga i STRIPE_WEBHOOK_SECRET sa prefiksom whsec_ koji daje pokrenuti listener. Svaka promenljiva je u zasebnom redu IME=vrednost. Posle izmene restartujte Functions. Ako lokalni fajlovi nedostaju, kopirajte istoimene .example fajlove bez nastavka .example. Ne delite ključeve ni izlaz listenera.
4. Pokrenite Android emulator iz Device Managera. Ne prosleđujte AIRVISTA_FIREBASE_EMULATOR u ovom načinu rada.

## Terminal 1 · Stripe

Samo na računaru na kojem je dozvoljeno pokretanje Stripe CLI. Ako Windows i dalje blokira stripe.exe, ovde zaustavite online probu. Ne menjajte zaštitu. Ako prijava već postoji, preskočite login.

```powershell
Set-Location C:\aviokompanija\aviokomopanija
stripe.exe login
stripe.exe listen --events payment_intent.succeeded --forward-to http://127.0.0.1:5001/aviokompanija-df04e/us-central1/stripeWebhook
```

Ostavite listener uključen. Unesite njegov whsec_ u .secret.local pre terminala 2.

## Terminal 2 · Node 22 i Firebase CLI 14

Za provere su preuzeti prenosivi alati u privremeni direktorijum. Redovi sa $tools važe dok taj direktorijum postoji. Ako je obrisan, koristite Node 22 i Firebase CLI 14 dostupne na PATH. npm ci je potreban pri prvom pokretanju ili promeni lock fajla.

```powershell
Set-Location C:\aviokompanija\aviokomopanija
$tools = "$env:TEMP\airvista-tools"
$env:Path = "$tools\node;$tools\node_modules\.bin;$env:Path"
$env:GOOGLE_APPLICATION_CREDENTIALS = 'C:\Users\PC\AirVista-private\firebase-admin.json'
if (!(Test-Path -LiteralPath $env:GOOGLE_APPLICATION_CREDENTIALS)) { throw 'Proverite putanju do servisnog ključa.' }
npm.cmd ci --prefix functions
firebase.cmd emulators:start --only functions --project aviokompanija-df04e
```

Koristite nov terminal bez FIRESTORE_EMULATOR_HOST i FIREBASE_AUTH_EMULATOR_HOST. Ako Firebase CLI zatraži prijavu, koristite firebase.cmd login sa nalogom za taj projekat.

## Terminal 3 · Flutter

```powershell
Set-Location C:\aviokompanija\aviokomopanija
flutter pub get
flutter run --dart-define=USE_LOCAL_STRIPE_FUNCTIONS=true
```

Odaberite Android emulator ako se pojavi izbor. Aplikacija pristupa računaru preko 10.0.2.2. HTTP je dozvoljen samo za taj host u debug konfiguraciji.

## Tok i ograničenja

- createStripePayment proverava potpisani Firebase token i aktivnost profila. Iz flights čita oba smera i proverava putnike, kategorije, datume, sedišta i cenu. Dodaje tarifu, prtljag, ostale usluge i prvi red po pravilima modela Booking. Ukupan EUR množi sa 100. Klijentska cena služi za otkrivanje promene. Transakcija čita flightInstances i privatne stripeHolds za oba smera i čuva pokušaj u stripePayments. Isti identifikator i sadržaj koriste isti Stripe idempotency key i PaymentIntent.
- Flutter PaymentService otvara PaymentSheet sa nazivom AirVista. Korisnik podatke kartice unosi u Stripe. Tekst sistemskog Stripe prozora zavisi od jezika uređaja i podrške SDK-a. Raniji izbor demonstracionih metoda na ekranu zamenjen je karticom. Profil i ranije preference su sačuvani.
- stripePaymentStatus proverava vlasnika i vraća pending, processing, failed, cancelled ili paid. Kada korisnik zatvori PaymentSheet, aplikacija traži otkazivanje. Za prekinute sesije provera statusa ili sledeće pokretanje plaćanja pokreće čišćenje nakon 15 minuta (do 10 isteklih pokušaja po novom zahtevu). Nema pozadinskog tajmera. Ključ sedišta se oslobađa tek kad nema izdatog PaymentIntent-a ili Stripe potvrdi otkazivanje. Privremena zadržavanja nisu javna i sukob je zato ponekad vidljiv tek na dugmetu za plaćanje.
- stripeWebhook proverava potpis izvornog tela, testni režim, vlasnika, referencu, PaymentIntent, iznos i EUR. Jedna transakcija zaključava sedišta u flightInstances, pravi reservations i notifications, uklanja privremene podatke i označava pokušaj kao paid. Isti događaj ili drugo obaveštenje za isti plaćeni pokušaj ne pravi duplikat. Podaci o uplati u rezervaciji su paymentIntentId, paymentStatus, paymentAmount u centima, paymentCurrency i paidAt. Stare rezervacije čuvaju svoj opis ili prikazuju da podaci nedostaju.
- Ako Stripe uspe, a dostava događaja izostane, pokušaj ostaje u obradi i sedišta ostaju zadržana. Proverite listener i ponovite dostavu originalnog događaja. Ponovni pritisak proverava isti pokušaj dok je ekran sačuvan. Posle ponovnog pokretanja aplikacije najpre proverite Moja putovanja. Administrativno otkazivanje rezervacije ne vrši Stripe refundaciju.

## Ručne provere

1. Za uspeh unesite 4242 4242 4242 4242, budući datum, CVC 123 i ZIP 10001 ako se traži za SAD. Proverite isti iznos, sedišta, jednu rezervaciju, jedno obaveštenje i status Plaćeno kod korisnika i administratora.
2. Za odbijanje koristite 4000 0000 0000 0002. Ne sme biti potvrde. Ponovite unos u PaymentSheet-u.
3. Zatvorite PaymentSheet. Proverite otkazivanje i ponovni pokušaj sa sačuvanim putnicima.
4. Na dva naloga izaberite isti testni let, datum i sedište. Dok je prvi PaymentSheet otvoren drugi pokušaj mora biti odbijen. Proverite povratni smer i oslobađanje nakon otkazivanja.
5. Ponovljenu dostavu i neispravan potpis proverite izolovanim testom ispod. Za njega u novom terminalu koristite PATH iz terminala 2 i Javu iz Android Studija. Ne postavljajte servisni ključ.

```powershell
Set-Location C:\aviokompanija\aviokomopanija
$tools = "$env:TEMP\airvista-tools"
$env:Path = "$tools\node;$tools\node_modules\.bin;C:\Program Files\Android\Android Studio\jbr\bin;$env:Path"
$env:NODE_PATH = "$tools\node_modules"
npm.cmd test --prefix functions
firebase.cmd emulators:exec --only firestore --project demo-airvista "node --test functions/webhook.emulator.cjs"
firebase.cmd emulators:exec --only auth,firestore --project demo-airvista "node --test test/firebase_emulator.test.cjs"
```

## Izmene u projektu

- pubspec.yaml i pubspec.lock dodaju flutter_stripe i platformske pakete 11.4.0. Postojeći cloud_functions 7.1.0 je zadržan uz firebase_core 5.2.0, firebase_auth 7.1.0 i cloud_firestore 7.2.0. Flutter 3.47.7 i Dart 3.13.5 su prošli proveru. Android build upozorava na buduću nekompatibilnost Kotlin Gradle dodatka u stripe_android.
- MainActivity.kt, oba styles.xml i debug AndroidManifest.xml podržavaju Stripe. Novi android/app/src/debug/res/xml/debug_network_security_config.xml ograničava HTTP.
- firebase.json dodaje lokalni runtime. firestore.rules ograničava upis. .gitignore štiti lokalnu konfiguraciju. README.md upućuje na ovaj vodič.
- Novi functions/index.js sadrži tri funkcije, functions/booking.js obračun i validaciju, functions/package.json zavisnosti, a package-lock.json tačne verzije. @firebase/database-types je zaključan na 1.0.22 jer je 1.0.23 povukao @firebase/util 1.15.4 koji traži Node 24. Oba .example fajla daju format konfiguracije. Lokalni fajlovi sa istim imenima bez .example su ignorisani.
- Novi lib/services/payment_service.dart povezuje Stripe i pozive funkcija. lib/main.dart bira emulator. firebase_reservations.dart preusmerava upis, booking.dart i data_codec.dart čitaju statuse. booking_screens.dart, payment_screen.dart, confirmation_screen.dart, reservation_screen.dart i admin/management_screens.dart prikazuju tok i status.
- Novi functions/booking.test.js proverava obračun, dostupnost i uslove za potvrdu. functions/webhook.emulator.cjs proverava potpis i duplikate isključivo u izolovanoj bazi. Prilagođeni su test/payment_test.dart, test/round_trip_test.dart, test/firebase_emulator.test.cjs i integration_test/firebase_flow_test.dart jer klijent više ne može sam potvrditi uplatu.
