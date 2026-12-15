class MyValidators {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static String? displayNameValidator(String? value) =>
      value == null || value.trim().isEmpty ? 'Unesi ime.' : null;

  static String? emailValidator(String? value) =>
      value == null || !_emailPattern.hasMatch(value.trim())
      ? 'Unesi ispravan imejl.'
      : null;

  static String? loginPasswordValidator(String? value) =>
      value == null || value.isEmpty ? 'Unesi lozinku.' : null;

  static String? passwordValidator(String? value) {
    if (value == null || value.isEmpty) return 'Unesi lozinku.';
    if (value.runes.length < 8) return 'Unesi najmanje 8 znakova.';
    if (!RegExp(r'\p{Lu}', unicode: true).hasMatch(value)) {
      return 'Dodaj najmanje jedno veliko slovo.';
    }
    if (!RegExp(r'\p{Ll}', unicode: true).hasMatch(value)) {
      return 'Dodaj najmanje jedno malo slovo.';
    }
    if (!RegExp(r'[0-9]').hasMatch(value)) return 'Dodaj najmanje jedan broj.';
    return null;
  }

  static String? repeatPasswordValidator(String? value, String password) =>
      value != password ? 'Lozinke se ne podudaraju.' : null;
}
