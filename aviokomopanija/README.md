# AirVista

Flutter aplikacija za pretragu letova i demonstracione rezervacije, sa interfejsom na srpskom jeziku. Android aplikacija koristi postojeći Firebase projekat `aviokompanija-df04e` i identifikator `com.example.aviokomopanija`.

## Prvo pokretanje sa stvarnom bazom

1. U Firebase Console otvorite postojeći projekat **Aviokompanija**, zatim **Build → Firestore Database → Create database**. Izaberite Standard izdanje, odgovarajuću lokaciju i produkcioni režim. U **Authentication → Sign-in method** proverite da je uključen **Email/Password**. [Firebase uputstvo za Firestore](https://firebase.google.com/docs/firestore/quickstart?platform=flutter)
2. U kartici **Firestore Database → Rules** učitajte sadržaj `firestore.rules` i objavite pravila. Ista pravila možete postaviti Firebase CLI-jem iz direktorijuma `aviokomopanija`. Dodatni složeni indeksi nisu potrebni. Upiti koriste podrazumevane indekse po polju. [Firebase uputstvo za pravila](https://firebase.google.com/docs/firestore/security/get-started)

   ```powershell
   firebase login
   firebase deploy --only firestore:rules --project aviokompanija-df04e
   ```

3. Pokrenite Android aplikaciju i registrujte svoj nalog. U **Authentication → Users** pronađite njegov UID. Vlasnik projekta ili ovlašćena osoba u **Firestore → Data → users → <UID>** menja polje `role` iz `user` u `admin` i proverava da je `status` postavljen na `Aktivan`.
4. Pokrenite Android sa zastavicom za početni katalog. Izaberite **Administratorska prijava** i zatim **Unesi početne letove i destinacije**. Postupak dodaje samo dokumente koji nedostaju, uključujući letove Beograd–Rim i Rim–Beograd i postojeće destinacije. Pri svakodnevnom pokretanju izostavite zastavicu.

   ```powershell
   flutter pub get
   flutter run -d emulator-5554 --dart-define=AIRVISTA_SEED_CATALOG=true
   ```

## Unos demonstracionih letova

Kada kolekcija `cities` već sadrži destinacije, pokrenite aplikaciju iz direktorijuma `aviokomopanija` na Android emulatoru.

```powershell
flutter run -d emulator-5554 --dart-define=AIRVISTA_SEED_DEMO_FLIGHTS=true
```

Izaberite **Administratorska prijava**, pa **Generiši demonstracione letove**. Proverite broj gradova, usmerenih ruta i novih letova u pregledu i kliknite **Potvrdi unos**. Za 32 grada iz početnog kataloga postoje 992 usmerene rute i do 4.960 novih šablona. Svaka ruta dobija tri direktne opcije i dve sa presedanjem. Tačan broj zavisi od toga koji gradovi i demonstracioni letovi već postoje u Firestore-u.

Upis ide u transakcijama od najviše 40 letova, uz najviše 10.000 pokušaja upisa po potvrdi. Ako se upis prekine zbog kvote ili veze, pokrenite novi pregled kada ponovo možete da upisujete. Već upisani ID-jevi se preskaču. Redovno pokrećite aplikaciju bez ove zastavice.

Za gradove iz početnog kataloga ugrađeni su kodovi aerodroma, približne koordinate i pravila sezonskog vremena. Za dodatni aerodrom unesite kod kroz polje **Aerodrom**, npr. `Grad (ABC)`, i koordinate u polje **Vremenska zona** u formatu `Europe/Belgrade; 44.82; 20.31`. Generator prihvata vremenske zone iz početnog kataloga, `UTC` i fiksne pomake kao što je `UTC+05:30`. Pregled navodi gradove čije podatke treba dopuniti pre upisa.

## Chrome

Prijavite se u Firebase CLI i pokrenite FlutterFire CLI iz istog direktorijuma. Izaberite postojeći projekat i njegovu Web aplikaciju ili je registrujte prilikom konfiguracije. Proverite **Authentication → Settings → Authorized domains** i dodajte domen na kom testirate, na primer `localhost` ako izostaje.

```powershell
dart pub global activate flutterfire_cli
flutterfire configure --project=aviokompanija-df04e --platforms=web --out=lib/firebase_options.dart
flutter run -d chrome
```

Postojeći `firebase_options.dart` podržava i `--dart-define=FIREBASE_WEB_API_KEY=...`, `--dart-define=FIREBASE_WEB_APP_ID=...` i `--dart-define=FIREBASE_WEB_SENDER_ID=...` sa vrednostima iz **Project settings → Your apps → Web app**. Android koristi postojeći `google-services.json`. [FlutterFire uputstvo](https://firebase.google.com/docs/flutter/setup)

## Podaci i pristup

| Firestore putanja | Sadržaj |
| --- | --- |
| `users/{uid}` | Profil, kontakt, datum registracije, status, uloga, način plaćanja i članstvo |
| `users/{uid}/private/{passengers,recent}` | Imena sačuvanih putnika i do pet nedavnih destinacija |
| `users/{uid}/favorites/{instanceId}` | Letovi sačuvani po stabilnom ID-u i datumu |
| `flights/{flightId}`, `cities/{cityId}` | Javni katalog. Let bez datuma je šablon. Slike iz `assets/images` ostaju u aplikaciji. |
| `reviews/{cityId}~{uid}` | Ocena, komentar, autor i datum. Jedna recenzija po korisniku i destinaciji. |
| `reservations/{reference}` | Oba smera pod jednom oznakom, putnici, sedišta, usluge, istorijski podaci o letovima i ceni, način i status probnog plaćanja |
| `flightInstances/{flightId}~{YYYY-MM-DD}` | Kalendar zauzetih sedišta, bez putničkih podataka |
| `notifications/{id}` | Obaveštenje za UID primaoca, tip, status čitanja i opcionalna veza sa letom ili rezervacijom |

Rezervacija, potvrda i zauzimanje sedišta upisuju se zajedno u transakciji. Pravila proveravaju vezu sa oba dokumenta o zauzetosti, cene iz kataloga, tarifu, dodatke i sedišta. Datumi letova i rezervacija upisani su kao Firestore `Timestamp` u ponoć UTC za izabrani kalendarski dan. Datumi kreiranja potiču sa servera.

Nedavne destinacije i omiljeni letovi gosta privremeno su u memoriji. Raniji lokalni podaci ostaju na uređaju. Raniji lokalni nalozi kreiraju nove Firebase naloge kroz registraciju. Za eventualni ručni prenos kataloga potrebna je provera i rešavanje konflikata pre upisa. Lozinke i evidenciju starih sedišta iz lokalnog fajla treba izostaviti iz takvog prenosa.

Prethodna verzija na Windows-u mogla je da upiše kopiju u `%LOCALAPPDATA%\airvista\airvista-data.json`, a u pregledaču u Local Storage ključ `airvista-data-v1`. Ažuriranje ih ostavlja na mestu. Čuvajte kopije privatno ako su vam potrebne za pregled starih podataka.

Van mreže moguće je pregledati ranije učitani javni katalog ako ga uređaj ima u kešu. Za otvaranje privatne sesije i potvrdu rezervacije potrebna je veza.

Plaćanje je simulirano. Za probnu karticu koristite `4242 4242 4242 4242`, budući datum isteka `MM/GG` i CVV `123`. Aplikacija u Firestore upisuje samo iznos, način i demonstracioni status. Za stvarnu naplatu potreban je pouzdan serverski postupak koji izračunava cenu, verifikuje potvrdu procesora plaćanja i upisuje rezultate putem Firebase Admin SDK-a. Podsetnici u ovoj verziji nastaju u aplikaciji pri pregledu obaveštenja. Za automatske podsetnike dok je aplikacija zatvorena i ponovljivu obradu masovnih promena leta potreban je zakazani ili događajem pokrenuti serverski posao.

## Provera

Prošli su `flutter pub get`, `flutter analyze` i svih 26 Flutter testova. Firebase Emulator Suite je prošao devet scenarija, uključujući istovremeno zauzimanje sedišta, privatnost i povratnu rezervaciju za devet putnika. Prošli su i Android integracioni test na `emulator-5554` i `flutter build web`. Provera sa stvarnom bazom zahteva podešavanje projekta iz prvog odeljka.

```powershell
flutter pub get
flutter analyze
flutter test
```

Za lokalnu proveru pravila potrebni su Node.js, Java i Firebase CLI. Dodatne Node zavisnosti možete instalirati u Flutterov zanemareni direktorijum.

```powershell
npm install --prefix .dart_tool/firebase-tests firebase @firebase/rules-unit-testing firebase-tools
$env:NODE_PATH = (Join-Path (Get-Location) '.dart_tool/firebase-tests/node_modules')
& .dart_tool/firebase-tests/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-airvista "node --test test/firebase_emulator.test.cjs"
```

Za Android integracioni test pokrenite proveru pravila i Flutter test u istom emulator procesu. Prva komanda priprema katalog koji koristi Android test.

```powershell
& .dart_tool/firebase-tests/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-airvista "node --test test/firebase_emulator.test.cjs && flutter test integration_test/firebase_flow_test.dart -d emulator-5554 --dart-define=AIRVISTA_FIREBASE_EMULATOR=10.0.2.2"
```

Za ručnu proveru prijavite se ili nastavite kao gost i pretražite **Beograd → Rim**. Odaberite odlazni let, a za povratnu kartu i let **Rim → Beograd**. Po prijavi unesite putnike, izaberite tarifu, po jedno sedište za svakog putnika koji ima sedište na oba smera i završite probno plaćanje. U **Putovanjima** proverite oba leta i zajedničku oznaku rezervacije. Zatvorite i ponovo pokrenite aplikaciju, pa proverite sesiju, rezervaciju i potvrdu u obaveštenjima.

## Predložene Git commit poruke

- `Poveži Firebase prijavu, registraciju i korisničku sesiju`
- `Zaštiti korisničke profile i administratorske operacije Firestore pravilima`
- `Poveži katalog, recenzije i korisničke liste sa Firestore bazom`
- `Upisuj rezervacije i sedišta oba smera u jednoj transakciji`
- `Poveži obaveštenja i pripremi početni katalog i Chrome konfiguraciju`
- `Dodaj testove Firebase pravila i Android integracije`

## Obuhvat izmena

- Pokretanje i modeli. `lib/main.dart`, `lib/models/booking.dart`, `lib/consts/validator.dart`, oba Android manifesta, `web/index.html`, `web/manifest.json`, `pubspec.yaml` i `pubspec.lock`.
- Postojeći servisi. `auth_service.dart`, `catalog_service.dart`, `data_codec.dart`, `notification_service.dart` i `session_lists.dart` u `lib/services/`.
- Ekrani. `auth/login.dart`, `auth/register.dart`, `welcome_screen.dart`, `profile_screen.dart`, `profile_pages.dart`, `cities_screen.dart`, `session_list_screens.dart`, `notifications_screen.dart`, `booking_screens.dart`, `booking/search_screen.dart`, `booking/results_screen.dart`, `booking/seats_screen.dart`, `booking/payment_screen.dart`, `booking/trips_screen.dart`, `admin/admin_screen.dart`, `admin/management_screens.dart` i `admin/send_notification_screen.dart` u `lib/screens/`.
- Novi fajlovi. `firebase.json`, `firestore.rules`, `lib/firebase_options.dart`, `lib/services/firebase_connection.dart`, `lib/services/firebase_catalog.dart`, `lib/services/firebase_reservations.dart`, `lib/widgets/firebase_action.dart`, `test/catalog_snapshot.dart`, `test/test_accounts.dart`, `test/firebase_emulator.test.cjs` i `integration_test/firebase_flow_test.dart`.
- Prilagođeni postojeći testovi. `admin_test.dart`, `booking_test.dart`, `notifications_test.dart`, `payment_test.dart`, `round_trip_test.dart` i `widget_test.dart`. Postojeći testovi fotografija i rasporeda pretrage i dalje su deo skupa.
- Uklonjeni su `local_database.dart`, `local_storage.dart`, `local_storage_native.dart` i `local_storage_web.dart` iz aplikacije. Uklonjeni su lokalni nalozi, metode za njihov uvoz i izvoz, i validator administratora koji je prihvatao korisničko ime umesto imejl adrese.
