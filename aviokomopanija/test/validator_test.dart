import 'package:aviokomopanija/consts/validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final validate = MyValidators.passwordValidator;
  test('Prihvata osam znakova sa slovima i brojem', () {
    expect(validate('Čarolija1'), isNull);
    expect(validate('Putnik12'), isNull);
  });
  test('Odbija sedam znakova', () => expect(validate('Putnik1'), isNotNull));
  test('Traži veliko slovo', () => expect(validate('putnik12'), isNotNull));
  test('Traži malo slovo', () => expect(validate('PUTNIK12'), isNotNull));
  test('Traži broj', () => expect(validate('Putovanje'), isNotNull));
  test('Odbija praznu lozinku', () => expect(validate(''), isNotNull));
  test('Prijava prihvata staru lozinku', () {
    expect(MyValidators.loginPasswordValidator('stara1'), isNull);
  });
}
