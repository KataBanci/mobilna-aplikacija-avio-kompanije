# AirVista – pregled za KT3

Pregled lokalnog projekta od 15. decembra 2026. Radno stablo je na početku bilo čisto. Poređenje sa udaljenom granom i sadržajem Word dokumenta nije rađeno. Osnova za poređenje je dostavljeni zahtev. Statusi opisuju dostupnost u kodu. Izvršene provere su navedene zasebno.

## Završne izmene

U poslednjem krugu izmenjena su tri fajla. Ranije lokalne izmene ostale su sačuvane i navedene su zasebno.

| Fajl | Izmena |
|---|---|
| `lib/screens/admin/management_screens.dart` | Dugme „Generiši demonstracione letove“ ispod filtera na ekranu za upravljanje letovima. `_AdminFlightsScreenState._generateDemoFlights` traži potvrdu, prikazuje indikator, sprečava ponovni poziv dok traje obrada i prijavljuje broj dodatih letova ili grešku. |
| `test/admin_test.dart` | Pet novih widget testova sa zamenom za Firebase katalog proverava pristup, odustajanje, zaključavanje i rezultat, popunjen katalog i grešku upisa. |
| `KT3-izvestaj.md` | Ažurirani statusi, komande, ograničenja, rezultati testova i preporuke za Word. |

## Prethodni nalazi i izmene

| Fajl | Nalaz i izmena |
|---|---|
| `lib/consts/validator.dart` | `MyValidators.passwordValidator` je proveravao samo šest znakova. Sada traži najmanje osam Unicode kodnih tačaka, veliko i malo slovo (uključujući č, ć, š, ž i đ) i cifru 0–9. Poruke su na srpskoj latinici. |
| `lib/services/auth_service.dart` | `AuthService.register` i `FirebaseAccounts.register` koriste isti validator. Uklonjeni su izbor i upis proizvoljnog načina plaćanja. Novi profil i izmena ličnih podataka upisuju karticu. |
| `lib/screens/profile_pages.dart` | `PaymentMethodsPage.build` na istom mestu prikazuje karticu i uputstvo za Stripe probno plaćanje. Uklonjen je izbor nepodržanih opcija. |
| `firestore.rules` | Pri kreiranju profila i promeni načina plaćanja dozvoljena je samo platna kartica. Nepromenjena stara vrednost ne ometa izmenu drugih dozvoljenih polja ili blokiranje naloga. |
| `test/validator_test.dart` | Nov fajl sa šest traženih slučajeva i proverom prijave starom lozinkom. |
| `test/widget_test.dart` | Ispravne nove lozinke, provera kartice i Stripe teksta. Stare lozinke probnih naloga ostale su u testu prijave. |
| `test/admin_test.dart` | Nova lozinka test korisnika usklađena pri registraciji i prijavi. |
| `test/firebase_emulator.test.cjs` | Provera odbijanja druge metode, izmene starog profila i prelaska na karticu. |
| `integration_test/firebase_flow_test.dart` | Koristi karticu. Očekuje četiri grada iz baze i automatski dodat Beograd, 20 ruta i 100 šablona u grupama od 40, 40 i 20. Ponovljeni upis preskače svih 100. |
| `KT3-izvestaj.md` | Ovaj pregled, preporuke i rezultati. |

Već je radilo razdvajanje prijave i registracije. U `lib/screens/auth/register.dart` forma već poziva `MyValidators.passwordValidator` i `repeatPasswordValidator`. U `lib/screens/auth/login.dart` koristi se `loginPasswordValidator`, koji traži samo nepraznu lozinku. `_ProfileFormState._changeEmail` traži trenutnu lozinku radi potvrde identiteta. Ne postoji ekran za postavljanje nove lozinke. Posle resetovanja novu lozinku prihvata Firebase stranica izvan aplikacije. Pravila tog projekta i jezik spoljne stranice nisu potvrđeni lokalnim testom.

Stripe je već ograničen na karticu u `functions/index.js` kroz `payment_method_types`. `lib/services/payment_service.dart` već proverava testni javni ključ i postavlja karticu po uspehu. Istorijski podatak `Booking.paymentMethod` se čita kao deo zapisa rezervacije i ne bira metod naplate. Zadržano je čitanje originalnih istorijskih podataka. Serverska logika i webhook nisu menjani.

## Funkcionalnosti za putnika

Putanje u sledećim tabelama su relativne prema `lib/`, osim `functions/` i `firestore.rules` koji su u korenu projekta. „Potpuna“ označava implementiranu funkciju u predviđenom režimu aplikacije.

| Funkcionalnost | Status | Dostupnost i ključni kod |
|---|---|---|
| Zaboravljena lozinka | Potpuna za slanje zahteva | Prijava → Zaboravljena lozinka. `screens/auth/login.dart` → `_LoginScreenState.resetPassword`, `services/auth_service.dart` → `AuthService.resetPassword` → `sendPasswordResetEmail`. |
| Sortiranje | Potpuna | `screens/booking/results_screen.dart` → `_ResultsScreenState._results`, rastuće po ceni ili vremenu polaska. |
| Filtriranje | Potpuna | Isti fajl, `availableFlights` i `_results`. Kompanija, bez presedanja, cena do 110 €, ruta, datum, status, raspoloživost i uslovi povratka. |
| Nedavno pregledane destinacije | Potpuna | `screens/cities_screen.dart` → `_CityDetailsScreenState.initState`, `services/session_lists.dart` → `recordDestination`. Profil → `screens/session_list_screens.dart` → `RecentDestinationsScreen`. Do pet različitih destinacija. |
| Omiljeni letovi | Potpuna | Rezultati → `_results`, `services/session_lists.dart` → `isFavorite`, `toggleFavorite`, `removeFavorite`. Profil → `screens/session_list_screens.dart` → `FavoriteFlightsScreen`. Čuva se i datum. |
| Sačuvani putnici | Potpuna za ime i prezime | `screens/profile_pages.dart` → `_SavedPassengersPageState._edit`, `_remove`, `services/auth_service.dart` → `savePassengers`, `_setPassengers`. Ponovna upotreba u `screens/booking/passenger_screen.dart`. |
| Ponovna provera plaćanja | Potpuna u aktivnom pokušaju | `screens/booking/payment_screen.dart` → `_PaymentScreenState.pay`, `services/payment_service.dart` → `PaymentService.pay`, lokalna funkcija `status`, `functions/index.js` → `stripePaymentStatus`. Do deset provera na dve sekunde dok je stanje processing. Korisnik može ponovo pritisnuti dugme. |
| Neuspeh i otkazivanje plaćanja | Potpuna za obrađene Stripe ishode | `PaymentService.pay` proverava stanje i posle `StripeException`, prikazuje odgovarajuću poruku i uklanja ID završenog neuspešnog pokušaja. `functions/index.js` → `state`, `resolvePayment`, `release`. Otkazivanje rezervacije posle plaćanja ne podrazumeva refundaciju. |
| Prekid veze | Delimična | `PaymentService.pay` zadržava `Booking.reservationAttemptId` i nudi ponavljanje. `services/data_codec.dart` → `bookingData` ne čuva taj ID. Nema garantovanog nastavka nakon gašenja aplikacije. |
| Zaštita od dupliranja | Potpuna za isti pokušaj | `_PaymentScreenState.pay` zaključava dugme. `PaymentService.pay` ponovo koristi ID. `functions/index.js` → `createStripePayment`, `locks`, `resolvePayment`, `stripeWebhook` koriste transakcije, ključ idempotentnosti i proveru uplate. `functions/booking.js` → `quote`, `available`, `matches`. Posebna nova rezervacija sa drugim sedištima je dozvoljena. |
| Centar za pomoć | Potpuna | Profil → `screens/profile_pages.dart` → `HelpCenterPage.build`, `_questions` sa 11 pitanja. |
| Kontaktiranje podrške | Delimična | `HelpCenterPage._openSupportEmail` otvara spoljnu aplikaciju preko mailto. Potreban je `AIRVISTA_SUPPORT_EMAIL` sa stvarnom adresom. Podrazumevana adresa je primer. Nema potvrde isporuke. |
| Lojalnost | Nije implementirana | `services/auth_service.dart` → `FirebaseAccounts._open` inicijalizuje `loyaltyMember: false`. `screens/profile_screen.dart` nema ulaz u program. Nema učlanjenja, bodova ni nagrada. |
| Recenzije | Potpuna | `screens/cities_screen.dart` → `_CityDetailsScreenState.build`, `services/catalog_service.dart` i `services/firebase_catalog.dart` → `saveReview`, `deleteReview`. Jedna ocena 1–5 i opcioni komentar po korisniku i gradu. |
| Interna obaveštenja | Potpuna | `screens/notifications_screen.dart` → `_NotificationBellState.refresh`, `NotificationsScreen.build`. `services/notification_service.dart` → `markRead`, `markAllRead`, `refreshReminders`. `services/firebase_reservations.dart` → `session`, `reminders`, `markRead`. Podsetnici zavise od aplikacije. Nema dokaza o sistemskim push porukama. |

## Administracija i demonstracioni katalog

Ulaz je administratorska prijava u `screens/auth/login.dart`, provera u `services/auth_service.dart` → `FirebaseAccounts.login` i `_open`, zatim `screens/admin/admin_screen.dart` → `_AdminScreenState.build`. Ekrani iz prva četiri reda nalaze se u `screens/admin/management_screens.dart`.

| Oblast | Status | Šta administrator može da uradi |
|---|---|---|
| Letovi | Potpuna | `_AdminFlightsScreenState.build` i `_FlightEditorState.save` omogućavaju pretragu, unos, izmenu i otkazivanje. `services/catalog_service.dart` → `saveFlight` i `services/firebase_reservations.dart` → `updateFlight` obrađuju izmene i obaveštenja. Otkazuju se rezervacije koje još ispunjavaju uslove za otkazivanje. Fizičko brisanje leta je zabranjeno. |
| Destinacije i recenzije | Potpuna | `AdminCitiesScreen.build`, `_CityEditorState.pick` i `build`, `AdminReviewsScreen.build`. Unos, izmena, fotografije, brisanje grada i moderacija recenzija kroz `services/firebase_catalog.dart` → `saveCity`, `deleteCity`, `deleteReview`. |
| Korisnici | Potpuna | `_AdminUsersScreenState.build`, `_AdminUserDetailsState.build`. Pregled, pretraga, detalji i istorija rezervacija. `FirebaseAccounts.setBlocked` blokira ili odblokira drugi profil u Firestore bazi. Nema brisanja Firebase Auth naloga ni dodeljivanja admin uloge kroz ekran. |
| Rezervacije | Potpuna | `_AdminReservationsScreenState.build`, `AdminReservationDetails.build` za pregled, pretragu, podatke o putnicima, istoriju, potvrdu kada je dozvoljena i otkazivanje. `NotificationService.setBookingStatus` → `FirebaseReservations.setStatus`. Administrator ne može da upiše status Stripe naplate. |
| Slanje obaveštenja | Potpuna | `screens/admin/send_notification_screen.dart` → `_SendNotificationScreenState.build`, `NotificationService.send` i `FirebaseReservations.send`. Primaoci su pojedinac, putnici leta ili svi ciljani korisnici. |
| Početni katalog | Potpuna uz parametar | `--dart-define=AIRVISTA_SEED_CATALOG=true` i aktivan udaljeni katalog prikazuju „Unesi početne letove i destinacije“. `_AdminScreenState.seed` → `CatalogService.seed` → `FirebaseCatalog.seed` upisuje samo nedostajuće stavke iz početnih lista. |
| Generisanje demonstracionih letova | Potpuna | Administrator → Letovi → Generiši demonstracione letove → Potvrdi. Potreban je povezan Firebase katalog. Nema posebnog parametra. Ekran poziva `services/firebase_catalog.dart` → `previewDemoFlights` i `seedDemoFlights`. Plan pravi postojeći `services/demo_flights.dart` → `DemoFlightPlan.forCatalog`. |

Zaštita deluje na tri mesta. `AdminPage` ograničava ekran, a zajednički indikator sprečava istovremeni poziv i posle ponovnog otvaranja ekrana u istoj aplikaciji. `FirebaseCatalog._requireAdmin` proverava ulogu pre pregleda, upisa i svake grupe. Firestore traži aktivan administratorski profil i važeću strukturu leta. ID oblika `demo-v1-CDG-FCO-1` zavisi od rute i rednog broja. Već postojeći ID-jevi se izostavljaju iz plana i ponovo proveravaju u transakciji pre upisa. Dva uređaja mogu pokrenuti posao, ali isti ID se ne upisuje dvaput. Ručno uneti let sa drugim ID-jem se ne deduplikuje po sadržaju. Generator upisuje samo u flights. Uspešno završene grupe ostaju sačuvane i posle greške u narednoj grupi.

**Brojevi zavise od skupa gradova.** U `models/city.dart` su 32 početne destinacije. Direktan konstruktor u `test/demo_flights_test.dart` daje 32 × 31 = 992 usmerene rute i **4.960 šablona**. Metoda `forCatalog` dodaje Beograd ako katalog nije prazan i nema BEG. Za početni katalog to daje 33 × 32 × 5 = **5.280**. U `models/demo_airports.dart` postoji 34 ugrađenih aerodroma uključujući Beograd i Peking. Za svih 34 račun je 34 × 33 × 5 = **5.610**. To su proračuni za prazan skup postojećih ID-jeva. `demoAirport` može prihvatiti i dodatne gradove sa odgovarajućim kodom, zonom i koordinatama.

Svaka usmerena ruta ima pet šablona, tri direktna i dva sa presedanjem. Datum šablona je prazan. `DemoFlightPlan.maxWritesPerRun` ograničava obradu na **10.000 po pokretanju**, u grupama do 40. To nije ukupno ograničenje baze. Postojeći ID-jevi se preskaču.

## Modeli, čitanje i upisi

Mapiranja su u `services/data_codec.dart`. Pravila u `firestore.rules` odnose se na klijenta. Serverske upise obrađuje `functions/index.js`. Pregled se odnosi na lokalne datoteke i izolovanu bazu emulatora. Nije pregledan sadržaj stvarne baze niti potvrđeno koja su pravila objavljena.

| Kolekcija | Model, metode i prava |
|---|---|
| `users` | `services/auth_service.dart` → `FirebaseAccounts._open`, `_read`, `_watchDirectory`, `updateProfile`, `setBlocked`. Mapa profila, datum registracije iz Timestamp vrednosti. Sopstveni profil se kreira sa korisničkom ulogom, čita i ograničeno menja. Aktivni administrator lista naloge i drugima menja status. Nema klijentskog brisanja. |
| `users/{uid}/private` | Dokumenti passengers i recent sadrže listu items. `savePassengers`, `_setPassengers` i `SessionLists.session`, `recordDestination`. Samo aktivni vlasnik, do 50 putnika i pet destinacija. Uklanjanje stavke menja listu. Brisanje dokumenta nije dozvoljeno. |
| `users/{uid}/favorites` | `services/session_lists.dart` → `SavedFlight`, `session`, `toggleFavorite`, `removeFavorite`. Snimak leta, datum i vreme kreiranja. Aktivni vlasnik čita, dodaje ili briše. Direktna izmena nije dozvoljena. |
| `flights` | `models/booking.dart` → `Flight`. `flightData`, `flightFromData`, `firestoreFlight` čuvaju ID, rutu, vremena, cenu, status, datume i kapacitet. `writeDay` upisuje UTC ponoć, `readDate` prihvata Timestamp i tekst. `FirebaseCatalog.start`, `saveFlight`. Javno čitanje, administratorsko kreiranje i izmena. |
| `cities` | `models/city.dart` → `City`. `cityData`, `cityFromData` mapiraju i aerodrom, galeriju, atrakcije i putne podatke. Ugrađena naslovna fotografija ide na prvo mesto galerije uz oznaku inline:gallery/0. `FirebaseCatalog.start`, `saveCity`, `deleteCity`. Javno čitanje, administratorski upis, izmena i brisanje sa pripadajućim recenzijama kroz aplikaciju. |
| `reviews` | `services/catalog_service.dart` → `CityReview`, `FirebaseCatalog.start`, `saveReview`, `deleteReview`. Javno čitanje, aktivni autor kreira i menja dokument cityId~uid uz očuvan createdAt. Autor ili administrator briše. |
| `reservations` | `models/booking.dart` → `Booking`, `bookingData`, `bookingFromData`. Snimci oba leta, datumi, putnici, sedišta, dodaci, istorija i plaćanje. `bookedTotal` čuva obračunatu cenu. Kreira server posle potvrde. `FirebaseReservations.session` čita za vlasnika ili administratora. `setStatus` i `updateFlight` menjaju dozvoljena polja. Nema klijentskog brisanja. |
| `flightInstances` | `services/firebase_reservations.dart` → `instanceId`, `start`, `setStatus`. Javno čitljiva zauzetost po letu i danu. Server evidentira sedišta. Administrator pri otkazivanju u istoj transakciji oslobađa odgovarajuća sedišta oba smera. Klijent ne kreira niti briše dokument. |
| `notifications` | `services/notification_service.dart` → `AppNotification`, `FirebaseReservations.session`, `_notice`, `send`, `reminders`, `markRead`. Administrator i primalac čitaju. Primalac označava pročitano i može kreirati ograničen podsetnik. Administrator šalje poruke, server kreira potvrdu. Nema klijentskog brisanja. |
| `stripePayments` | `functions/index.js` → `createStripePayment`, `resolvePayment`, `stripePaymentStatus`, `stripeWebhook`, `release`. Serverski zapis pokušaja i ishoda, po završetku uklanjaju se privremena polja. Nema direktnog klijentskog pristupa. |
| `stripeHolds` | `functions/index.js` → `locks`, `createStripePayment`, `release`, `cleanup`, `stripeWebhook`. Privremeno zadržana sedišta po instanci leta. Oslobađaju se uklanjanjem stavki iz mape. Nema direktnog klijentskog pristupa. |

Pravila za očekivane upise odgovaraju proverenim tokovima. Ograničenje provere je što pravila za privatne liste uglavnom proveravaju veličinu, a za omiljeni let tip mape. Svaki element nije validiran jednako strogo kao u Dart čitačima. Uklanjanje grada ne čisti automatski privatne liste svih korisnika. Promena leta i obrada povezanih rezervacija koriste odvojene transakcije. Ne treba tvrditi da je cela operacija atomska.

## Pokretanje i podešavanja

Komande se izvršavaju iz `C:\aviokompanija\aviokomopanija` u PowerShell-u. Svaki red ispod je zaseban primer. Koristi se Android emulator sa oznakom emulator-5554.

```powershell
# Redovno pokretanje, uključujući generator za administratora
flutter run -d emulator-5554
# Dodatno prikaži unos početnog kataloga na glavnom admin panelu
flutter run -d emulator-5554 --dart-define=AIRVISTA_SEED_CATALOG=true
# Izolovani lokalni Auth i Firestore emulatori za demo-airvista
flutter run -d emulator-5554 --dart-define=AIRVISTA_FIREBASE_EMULATOR=10.0.2.2
# Stripe Sandbox, uz lokalne funkcije pokrenute prema STRIPE.md
flutter run -d emulator-5554 --debug --dart-define=USE_LOCAL_STRIPE_FUNCTIONS=true
```

Redovno pokretanje koristi projekat podešen u Android konfiguraciji. Za izolovane provere pokrenuti Auth na portu 9099 i Firestore na 8080 i pripremiti administratorski nalog u emulatoru. Stripe režim usmerava Functions na 10.0.2.2:5001. Sam taj parametar ne preusmerava Auth i Firestore. Za veb postoje `FIREBASE_WEB_API_KEY`, `FIREBASE_WEB_APP_ID` i `FIREBASE_WEB_SENDER_ID` u `lib/firebase_options.dart`.

### Podrška i lojalnost

U `lib/screens/profile_pages.dart` → `HelpCenterPage.build` red za imejl je aktivan kad je `AIRVISTA_SUPPORT_EMAIL` neprazan i ne završava se na .example. Za pokretanje sa stvarnom adresom koju daje vlasnik projekta koristiti sledeće komande.

```powershell
$supportEmail = Read-Host 'Unesite adresu korisničke podrške'
flutter run -d emulator-5554 "--dart-define=AIRVISTA_SUPPORT_EMAIL=$supportEmail"
```

Bez podešavanja se prikazuje postojeći primer iz `_exampleEmail` na domenu .example i dodir je onemogućen. Sa podešenom adresom `_openSupportEmail` otvara spoljni klijent sa popunjenim primaocem i naslovom. Korisnik šalje poruku. Ako otvaranje ne uspe, prikazuje se „Aplikacija za e-poštu nije dostupna.“ Dostupnost primaoca nije proverena.

U `lib/screens` nema prikaza programa lojalnosti, bodova ili pripadajućih pogodnosti. Jedini trag u aplikaciji je polje `loyaltyMember` pri kreiranju profila. Lokalna pravila traže logičku vrednost zbog postojeće šeme. Program nije dodat.

### Stripe i privremeno zadržana sedišta

Stripe kod je ostao nepromenjen. Detalji dopunjuju tabelu funkcionalnosti putnika.

| Situacija | Ponašanje i ograničenje |
|---|---|
| Provera statusa | Implementirana u aktivnom pokušaju. Posle PaymentSheet poziva se `stripePaymentStatus`. Za processing postoji do deset dodatnih provera u razmacima od dve sekunde. Ponovni pritisak na „Plati rezervaciju“ poziva `createStripePayment` sa istim ID-jem. Može se ponovo otvoriti PaymentSheet za pending ili failed. Plaćanje se potvrđuje tek nakon obrade uspešnog webhook događaja. |
| Prekid veze | Delimičan oporavak. Greška veze ne označava uplatu automatski neuspešnom. Dok je isti objekat Booking aktivan, korisnik može ponoviti zahtev. Nema pozadinskog ponavljanja posle iscrpljenih provera. |
| Zatvaranje i ponovno pokretanje | Automatsko obnavljanje nezavršenog pokušaja nije implementirano. ID postoji samo u memoriji. Nova pretraga ga takođe briše. Server može završiti obradu bez otvorene aplikacije. Posle prijave već potvrđena rezervacija se učitava u Putovanjima preko `FirebaseReservations.session`. Pre novog pokušaja proveriti Putovanja. |
| Duplikati | Za isti ID server proverava vlasnika i sažetak zahteva, koristi stabilan Stripe ključ i transakcije. Promenjeni podaci uz isti ID izazivaju konflikt. Ponovljeni webhook za već plaćen zapis ne kreira novu rezervaciju. Novi ID predstavlja zaseban pokušaj, a zauzeta ili zadržana sedišta se proveravaju na serveru. |
| Oslobađanje sedišta | Implementirano transakcijski, uz odloženo čišćenje. `createStripePayment` postavlja rok od 15 minuta. `resolvePayment` proverava Stripe stanje pri zahtevu za otkazivanje ili po isteku. `release` uklanja samo zadržavanja tog pokušaja. Uspešan webhook pretvara zadržavanje u zauzeće u flightInstances. Za processing ili succeeded sedišta se ne oslobađaju samo zbog isteka. |
| Tačnost roka | Nema nezavisnog tajmera za čišćenje. `cleanup` pri pozivu `createStripePayment` učitava do deset isteklih zapisa i preskače trenutni. Provera statusa može obraditi i istek konkretnog pokušaja. Bez daljeg poziva zadržavanje može potrajati duže od 15 minuta. |

### Firestore pravila i ručna objava

Lokalni `firebase.json` koristi `firestore.rules`. Postojeći `match /flights/{id}` zahteva `admin()` i `validFlight` za kreiranje i izmenu. Novi ekran koristi isti servis i strukturu dokumenata. Izmena pravila u ovom krugu nije bila potrebna. Projekat je pročitan iz `android/app/google-services.json`. Sledeća komanda je pripremljena samo za ručno objavljivanje pravila iz korena Flutter projekta, uz prijavljen Firebase CLI.

```powershell
firebase.cmd deploy --only firestore:rules --project aviokompanija-df04e
```

Na ovoj mašini Firebase CLI i Node postoje lokalno u projektu. Ako nisu na PATH, pre prethodne komande u istoj sesiji postaviti putanju.

```powershell
$env:Path = "$PWD\.dart_tool\airvista-tools\node-v22.14.0-win-x64;$PWD\.dart_tool\airvista-tools\node_modules\.bin;$env:Path"
```

## Izvršene provere

| Provera završnog stanja | Pokrenuto | Prošlo | Palo |
|---|---:|---:|---:|
| flutter test --no-pub | 45 | 45 | 0 |
| node --test functions/booking.test.js | 5 | 5 | 0 |
| node --test test/firebase_emulator.test.cjs, Auth i Firestore | 10 | 10 | 0 |
| node --test functions/webhook.emulator.cjs, Firestore | 2 | 2 | 0 |
| flutter test --no-pub integration_test/firebase_flow_test.dart, Pixel 7 | 1 | 1 | 0 |
| **Ukupno** | **63** | **63** | **0** |

Brojanje prati rezultate testnih alata, uključujući roditeljske Node testove. U prvom Flutter prolazu ovog kruga prošla su 43 testa, a dva nova widget testa su prekoračila vreme čekanja na simulirani upis. Kreiranje objekta Completer premešteno je u asinhrono okruženje samog widget testa. Ponovljeni paket je prošao svih 45 testova. Sa ponavljanjem ovog kruga izvršeno je **108 testova, 106 uspešnih i dva neuspešna**. Oba pokretanja `flutter analyze --no-pub` prošla su bez nalaza i ne ulaze u zbir. Android build je upozorio na buduću kompatibilnost Kotlin dodatka stripe_android.

Widget testovi proveravaju dugme sa simuliranim servisom. Android test poziva stvarni servis direktno preko emulatora i proverava 100 novih, zatim 100 preskočenih letova i prazan naredni plan. Pun upis svih 5.280 šablona kroz dugme nije izvršen. Brojevi za 33 i 34 grada su proračuni.

Android test je pokrenut uz `AIRVISTA_FIREBASE_EMULATOR=10.0.2.2` i lokalni projekat demo-airvista. Provereni su registracija, obnova profila, zahtev za reset, odbijanje nepotvrđene rezervacije, generisanje, preskakanje duplikata i blokiranje. Webhook test koristi simulirane Stripe odgovore. Testovi ne potvrđuju stvarnu dostavu imejla, postavljanje nove lozinke na spoljnoj stranici, pun tok PaymentSheet sa Stripe Sandbox servisom, prekid mreže usred stvarne autorizacije ili prijem poruke podrške.

## Preporuke za Word i predaju

1. Navesti pravila za registraciju i odvojeno opisati reset preko Firebase linka. Pre tvrdnje o istim pravilima nakon reseta proveriti podešavanja Firebase Authentication i probati staru prijavu i novu lozinku na toj stranici.
2. Navesti samo karticu u Stripe Sandbox režimu. `lib/main.dart` i `PaymentService.pay` zahtevaju Android debug režim i `--dart-define=USE_LOCAL_STRIPE_FUNCTIONS=true` uz lokalne funkcije. Dokumentovati ponovni pritisak na dugme u istoj sesiji. Za predaju sa demonstracijom naplate proveriti uspeh, odbijanje, otkazivanje i prekid veze sa testnom karticom.
3. Izostaviti program lojalnosti. Kontakt opisati kao otvaranje imejl aplikacije uz podešenu adresu. Obaveštenja su interna. Sačuvani putnici obuhvataju ime i prezime.
4. Razdvojiti unos početnog kataloga od generatora. Dodati snimak ekrana Letovi sa novim dugmetom, potvrdom i rezultatom. Navesti pet šablona po usmerenoj ruti i skup gradova za svaki zbir. Objasniti da ponavljanje preskače postojeće ID-jeve.
5. Uvrstiti tabelu provera i ograničenja. Pravila su izmenjena samo lokalno. Nisu izvršeni deploy, commit, push ili migracija stvarnih podataka.

6. Navesti da se nezavršen pokušaj ne obnavlja automatski nakon gašenja i da rok zadržavanja sedišta zavisi od naknadne serverske provere. Izbegavati tvrdnju da su sedišta garantovano slobodna posle tačno 15 minuta.

**Ocena** — lokalne automatizovane provere prolaze. Predaja je uslovna dok se ne usklade tvrdnje u Word dokumentu i ne potvrde spoljni tokovi koji se predstavljaju kao provereni.

**Predlog commit poruke** — `Omogući administratoru generisanje demonstracionih letova i dodaj testove i KT3 izveštaj`
