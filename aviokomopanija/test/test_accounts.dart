import 'dart:convert';

import 'package:aviokomopanija/services/auth_service.dart';

class _Accounts {
  static bool get isAdmin => currentUser?['role'] == 'admin';
  static List<Map<String, String>> get users => _users
      .map(
        (u) => {
          for (final entry in u.entries)
            if (entry.key != 'password') entry.key: entry.value,
          'status': u['status'] ?? 'Aktivan',
          'phone': u['phone'] ?? '',
          'registeredAt': u['registeredAt'] ?? '2026-01-01',
        },
      )
      .toList();
  static void setBlocked(String email, bool blocked) {
    if (!isAdmin || email == currentUser?['email']) return;
    final user = _users.firstWhere((u) => u['email'] == email);
    user['status'] = blocked ? 'Blokiran' : 'Aktivan';
  }

  static final List<Map<String, String>> _users = [
    {
      'name': 'Administrator',
      'email': 'admin@example.test',
      'password': 'admin123',
      'role': 'admin',
      'registeredAt': DateTime.now().toIso8601String(),
    },
    {
      'name': 'Kata Banči',
      'email': 'putnik@example.test',
      'password': 'putnik1234',
      'role': 'user',
      'registeredAt': DateTime.now().toIso8601String(),
    },
  ];
  static Map<String, String>? currentUser;
  static Map<String, String>? get _account {
    final email = currentUser?['email'];
    for (final user in _users) {
      if (user['email'] == email) return user;
    }
    return null;
  }

  static List<Map<String, String>> get savedPassengers {
    final data = jsonDecode(_account?['savedPassengers'] ?? '[]') as List;
    return data.map((entry) => Map<String, String>.from(entry as Map)).toList();
  }

  static void savePassengers(List<Map<String, String>> passengers) =>
      _saveProfileValue('savedPassengers', jsonEncode(passengers));

  static void _saveProfileValue(String key, String value) {
    final account = _account;
    if (account == null) return;
    account[key] = value;
  }

  static String? register(String name, String email, String password) {
    final normalizedEmail = email.trim().toLowerCase();
    if (!normalizedEmail.contains('@')) return 'Imejl nije ispravan.';
    if (_users.any((user) => user['email'] == normalizedEmail)) {
      return 'Nalog sa ovim imejlom već postoji.';
    }
    _users.add({
      'name': name.trim(),
      'email': normalizedEmail,
      'password': password,
      'role': 'user',
      'registeredAt': DateTime.now().toIso8601String(),
      'status': 'Aktivan',
    });
    return null;
  }

  static bool login(String email, String password) {
    currentUser = null;
    for (final user in _users) {
      if (user['email'] == email.trim().toLowerCase() &&
          user['password'] == password) {
        if (user['status'] == 'Blokiran') return false;
        currentUser = user;
        return true;
      }
    }
    return false;
  }

  static void logout() => currentUser = null;
}

class TestAccounts implements AuthBackend {
  static void install() {
    _Accounts.logout();
    _Accounts._users.removeWhere(
      (u) =>
          !['admin@example.test', 'putnik@example.test'].contains(u['email']),
    );
    for (final user in _Accounts._users) {
      user['status'] = 'Aktivan';
      user.remove('savedPassengers');
      user.remove('preferredPaymentMethod');
      user.remove('loyaltyMember');
    }
    AuthService.useBackend(TestAccounts());
  }

  @override
  Map<String, String>? get currentUser {
    final user = _Accounts.currentUser;
    return user == null
        ? null
        : {
            for (final e in user.entries)
              if (e.key != 'password') e.key: e.value,
            'uid': user['email']!,
          };
  }

  @override
  List<Map<String, String>> get users => _Accounts.users;
  @override
  List<Map<String, String>> get savedPassengers => _Accounts.savedPassengers;
  @override
  Future<String?> login(
    String email,
    String password, {
    bool adminOnly = false,
  }) async {
    if (!_Accounts.login(email, password)) {
      return 'Imejl ili lozinka nisu ispravni.';
    }
    if (adminOnly && !(_Accounts.isAdmin)) {
      _Accounts.logout();
      return 'Ovaj nalog nema administratorski pristup.';
    }
    return null;
  }

  @override
  Future<String?> register(String name, String email, String password) async =>
      _Accounts.register(name, email, password);
  @override
  Future<void> logout() async => _Accounts.logout();
  @override
  Future<void> updateProfile(Map<String, Object> fields) async {
    _Accounts.currentUser?.addAll(
      fields.map((k, v) => MapEntry(k, v.toString())),
    );
  }

  @override
  Future<void> savePassengers(List<Map<String, String>> passengers) async =>
      _Accounts.savePassengers(passengers);
  @override
  Future<void> setBlocked(String email, bool blocked) async =>
      _Accounts.setBlocked(email, blocked);
}
