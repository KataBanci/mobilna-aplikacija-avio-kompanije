import 'dart:async';

import 'firebase_connection.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

abstract class AuthBackend {
  Map<String, String>? get currentUser;
  List<Map<String, String>> get users;
  List<Map<String, String>> get savedPassengers;
  Future<String?> login(
    String email,
    String password, {
    bool adminOnly = false,
  });
  Future<String?> register(String name, String email, String password);
  Future<void> logout();
  Future<void> updateProfile(Map<String, Object> fields);
  Future<void> savePassengers(List<Map<String, String>> passengers);
  Future<void> setBlocked(String email, bool blocked);
}

class AuthService {
  static AuthBackend _backend = FirebaseAccounts();
  static final changes = ValueNotifier<int>(0);
  static void changed() => changes.value++;
  @visibleForTesting
  static void useBackend(AuthBackend backend) => _backend = backend;
  static Future<void> initialize() => (_backend as FirebaseAccounts).start();
  static Future<void> suspendPrivateSession() =>
      (_backend as FirebaseAccounts)._clear();
  static Map<String, String>? get currentUser => _backend.currentUser;
  static String? get uid => currentUser?['uid'];
  static bool get isAdmin => currentUser?['role'] == 'admin';
  static List<Map<String, String>> get users => _backend.users;
  static Iterable<String> get userEmails => users
      .where((u) => u['role'] == 'user' && u['status'] != 'Blokiran')
      .map((u) => u['email']!);
  static String get phone => currentUser?['phone'] ?? '';
  static List<Map<String, String>> get savedPassengers =>
      _backend.savedPassengers;
  static const paymentMethods = [
    'Platna kartica',
    'PayPal',
    'Apple Pay',
    'Google Pay',
  ];
  static String get preferredPaymentMethod =>
      currentUser?['preferredPaymentMethod'] ?? paymentMethods.first;
  static bool get loyaltyMember => currentUser?['loyaltyMember'] == 'true';
  static Future<String?> login(
    String email,
    String password, {
    bool adminOnly = false,
  }) => _backend.login(email, password, adminOnly: adminOnly);
  static Future<String?> register(String name, String email, String password) =>
      _backend.register(name, email, password);
  static Future<void> logout() => _backend.logout();
  static Future<void> updatePersonalDetails(String name, String phone) =>
      _backend.updateProfile({'name': name.trim(), 'phone': phone.trim()});
  static Future<void> savePassengers(List<Map<String, String>> passengers) =>
      _backend.savePassengers(passengers);
  static Future<void> setPreferredPaymentMethod(String method) =>
      _backend.updateProfile({'preferredPaymentMethod': method});
  static Future<void> setLoyaltyMembership(bool member) =>
      _backend.updateProfile({'loyaltyMember': member});
  static Future<void> setBlocked(String email, bool blocked) =>
      _backend.setBlocked(email, blocked);
  static Future<void> resetPassword(String email) =>
      FirebaseConnection.auth.sendPasswordResetEmail(email: email.trim());
  static Future<void> changeEmail(String email, String password) async {
    final user = FirebaseConnection.auth.currentUser!;
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: user.email!, password: password),
    );
    await user.verifyBeforeUpdateEmail(email.trim());
  }

  static String errorMessage(Object error) {
    if (error is FirebaseException) {
      return switch (error.code) {
        'invalid-email' => 'Unesite ispravnu imejl adresu.',
        'weak-password' => 'Lozinka je previše slaba.',
        'email-already-in-use' => 'Nalog sa ovim imejlom već postoji.',
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' => 'Imejl ili lozinka nisu ispravni.',
        'user-disabled' || 'permission-denied' => 'Pristup nije dozvoljen.',
        'network-request-failed' ||
        'unavailable' ||
        'deadline-exceeded' => 'Proverite internet vezu i pokušajte ponovo.',
        'too-many-requests' => 'Previše pokušaja. Pokušajte kasnije.',
        _ => 'Operacija nije uspela. Pokušajte ponovo.',
      };
    }
    return 'Operacija nije uspela. Pokušajte ponovo.';
  }
}

class FirebaseAccounts implements AuthBackend {
  FirebaseAuth get _auth => FirebaseConnection.auth;
  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseConnection.firestore.collection('users');

  @override
  Map<String, String>? currentUser;
  @override
  List<Map<String, String>> users = [];
  @override
  List<Map<String, String>> savedPassengers = [];

  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _profile;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _directory;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _passengers;
  bool _signingIn = false;
  int _generation = 0;

  Future<void> start() async {
    await _authSubscription?.cancel();
    final initial = Completer<void>();
    _authSubscription = _auth.authStateChanges().listen(
      (user) async {
        try {
          if (!_signingIn &&
              (!initial.isCompleted || user?.uid != currentUser?['uid'])) {
            await _open(user);
          }
          if (!initial.isCompleted) initial.complete();
        } catch (error, stack) {
          if (!initial.isCompleted) initial.completeError(error, stack);
        }
      },
      onError: (Object error, StackTrace stack) {
        if (!initial.isCompleted) initial.completeError(error, stack);
      },
    );
    await initial.future;
  }

  Future<void> _clear() async {
    _generation++;
    currentUser = null;
    users = [];
    savedPassengers = [];
    AuthService.changed();
    await Future.wait([
      if (_profile != null) _profile!.cancel(),
      if (_directory != null) _directory!.cancel(),
      if (_passengers != null) _passengers!.cancel(),
    ]);
    _profile = null;
    _directory = null;
    _passengers = null;
  }

  Map<String, String> _read(Map<String, dynamic> data) => data.map(
    (key, value) => MapEntry(
      key,
      value is Timestamp ? value.toDate().toIso8601String() : value.toString(),
    ),
  );

  Future<bool> _open(User? user, {String? name, bool adminOnly = false}) async {
    await _clear();
    if (user == null) return false;
    final generation = _generation;
    try {
      await user.reload();
    } on FirebaseAuthException catch (error) {
      if (![
        'user-disabled',
        'user-not-found',
        'user-token-expired',
      ].contains(error.code)) {
        rethrow;
      }
      await _auth.signOut();
      return false;
    }
    user = _auth.currentUser;
    if (user == null || generation != _generation) return false;
    final signedInUser = user;
    final ref = _users.doc(user.uid);
    var profile = await ref.get(const GetOptions(source: Source.server));
    if (!profile.exists) {
      // Only the authenticated UID can finish its own incomplete registration.
      await FirebaseConnection.firestore.runTransaction((transaction) async {
        if ((await transaction.get(ref)).exists) return;
        final verifiedUser = signedInUser;
        transaction.set(ref, {
          'uid': signedInUser.uid,
          'name':
              name ??
              verifiedUser.displayName ??
              verifiedUser.email!.split('@').first,
          'email': verifiedUser.email!,
          'phone': '',
          'role': 'user',
          'status': 'Aktivan',
          'registeredAt': FieldValue.serverTimestamp(),
          'preferredPaymentMethod': AuthService.paymentMethods.first,
          'loyaltyMember': false,
        });
      });
      profile = await ref.get(const GetOptions(source: Source.server));
    }
    if (profile.data()?['status'] != 'Aktivan') {
      await _auth.signOut();
      return false;
    }
    if (profile.data()?['email'] != user.email) {
      await user.getIdToken(true);
      await ref.update({'email': user.email});
      profile = await ref.get(const GetOptions(source: Source.server));
    }
    if (adminOnly && profile.data()?['role'] != 'admin') {
      await _auth.signOut();
      throw StateError('Ovaj nalog nema administratorski pristup.');
    }
    final passengersRef = ref.collection('private').doc('passengers');
    final passengers = await passengersRef.get();
    if (generation != _generation || _auth.currentUser?.uid != user.uid) {
      return false;
    }
    currentUser = _read(profile.data()!);
    _setPassengers(passengers);
    if (AuthService.isAdmin) {
      final directory = await _users.get();
      if (generation != _generation) return false;
      users = directory.docs.map((doc) => _read(doc.data())).toList();
    }
    AuthService.changed();
    _profile = ref.snapshots(includeMetadataChanges: true).listen((doc) async {
      if (generation != _generation || doc.metadata.isFromCache) return;
      if (doc.data()?['status'] != 'Aktivan') {
        await logout();
        return;
      }
      final wasAdmin = AuthService.isAdmin;
      currentUser = _read(doc.data()!);
      if (wasAdmin != AuthService.isAdmin) {
        if (wasAdmin) {
          await _directory?.cancel();
          users = [];
        } else {
          _watchDirectory(generation);
        }
      }
      AuthService.changed();
    }, onError: (Object _) {});
    if (AuthService.isAdmin) _watchDirectory(generation);
    _passengers = passengersRef.snapshots().listen((doc) {
      if (generation == _generation) _setPassengers(doc);
    }, onError: (Object _) {});
    return true;
  }

  void _watchDirectory(int generation) {
    _directory = _users.snapshots().listen((snapshot) {
      if (generation != _generation || !AuthService.isAdmin) return;
      users = snapshot.docs.map((doc) => _read(doc.data())).toList();
      AuthService.changed();
    }, onError: (Object _) {});
  }

  void _setPassengers(DocumentSnapshot<Map<String, dynamic>> doc) {
    savedPassengers = (doc.data()?['items'] as List? ?? [])
        .map((entry) => Map<String, String>.from(entry as Map))
        .toList();
  }

  @override
  Future<String?> login(
    String email,
    String password, {
    bool adminOnly = false,
  }) async {
    _signingIn = true;
    try {
      final result = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return await _open(result.user, adminOnly: adminOnly)
          ? null
          : 'Nalog je blokiran.';
    } catch (error) {
      await _clear();
      return error is StateError
          ? error.message
          : AuthService.errorMessage(error);
    } finally {
      _signingIn = false;
    }
  }

  @override
  Future<String?> register(String name, String email, String password) async {
    if (name.trim().isEmpty) return 'Unesite ime i prezime.';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.trim())) {
      return 'Unesite ispravnu imejl adresu.';
    }
    if (password.length < 6) return 'Lozinka mora imati najmanje šest znakova.';
    _signingIn = true;
    User? user;
    try {
      user = (await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      )).user!;
      await user.updateDisplayName(name.trim());
      await _open(user, name: name.trim());
      await logout();
      return null;
    } catch (error) {
      if (user != null) {
        await logout();
        return 'Nalog je kreiran. Prijavite se istim imejlom i lozinkom da dovršite registraciju.';
      }
      return AuthService.errorMessage(error);
    } finally {
      _signingIn = false;
    }
  }

  DocumentReference<Map<String, dynamic>> get _own =>
      _users.doc(currentUser!['uid']);

  @override
  Future<void> logout() async {
    await _clear();
    await _auth.signOut();
  }

  @override
  Future<void> updateProfile(Map<String, Object> fields) async {
    final uid = currentUser!['uid'];
    await _own.update(fields);
    if (currentUser?['uid'] != uid) return;
    currentUser?.addAll(
      fields.map((key, value) => MapEntry(key, value.toString())),
    );
    AuthService.changed();
  }

  @override
  Future<void> savePassengers(List<Map<String, String>> passengers) async {
    await _own.collection('private').doc('passengers').set({
      'items': passengers,
    });
  }

  @override
  Future<void> setBlocked(String email, bool blocked) async {
    final user = users.firstWhere((u) => u['email'] == email);
    if (user['uid'] == currentUser?['uid']) return;
    await _users.doc(user['uid']).update({
      'status': blocked ? 'Blokiran' : 'Aktivan',
    });
  }
}
