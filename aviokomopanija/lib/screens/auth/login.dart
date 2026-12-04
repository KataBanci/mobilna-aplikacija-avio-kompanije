import 'package:flutter/material.dart';
import 'package:aviokomopanija/consts/validator.dart';
import 'package:aviokomopanija/widgets/password_visibility_button.dart';
import 'package:aviokomopanija/screens/home_screen.dart';
import 'package:aviokomopanija/screens/admin/admin_screen.dart';
import 'package:aviokomopanija/screens/auth/register.dart';
import 'package:aviokomopanija/services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.adminOnly = false});
  final bool adminOnly;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final formKey = GlobalKey<FormState>();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool hidePassword = true;
  String? error;
  bool busy = false;

  Future<void> resetPassword() async {
    if (busy || MyValidators.emailValidator(emailController.text) != null) {
      if (!busy) setState(() => error = 'Unesite ispravnu imejl adresu.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await AuthService.resetPassword(emailController.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ako nalog postoji, stići će vam imejl za promenu lozinke.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = AuthService.errorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (busy || !formKey.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final result = await AuthService.login(
      emailController.text,
      passwordController.text,
      adminOnly: widget.adminOnly,
    );
    if (!mounted) return;
    setState(() {
      busy = false;
      error = result;
    });
    if (result != null) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/booking'),
        builder: (_) => AuthService.currentUser?['role'] == 'admin'
            ? const AdminScreen()
            : const HomeScreen(),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Prijava')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Dobro došli nazad.',
                    style: TextStyle(fontFamily: 'serif', fontSize: 32),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Prijavi se imejl adresom i lozinkom.',
                    style: TextStyle(color: Colors.black54),
                  ),
                  const SizedBox(height: 28),
                  TextFormField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Imejl',
                      prefixIcon: Icon(Icons.mail_outline),
                    ),
                    validator: MyValidators.emailValidator,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: passwordController,
                    obscureText: hidePassword,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: 'Lozinka',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: PasswordVisibilityButton(
                        isHidden: hidePassword,
                        onPressed: () =>
                            setState(() => hidePassword = !hidePassword),
                      ),
                    ),
                    validator: MyValidators.loginPasswordValidator,
                    onFieldSubmitted: (_) => login(),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  if (busy) const LinearProgressIndicator(),
                  FilledButton(
                    onPressed: busy ? null : login,
                    child: const Text('Prijavi se'),
                  ),
                  TextButton(
                    onPressed: busy ? null : resetPassword,
                    child: const Text('Zaboravljena lozinka'),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => Navigator.pushReplacement(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const RegisterScreen(),
                            ),
                          ),
                    child: const Text('Nemaš nalog? Registruj se'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
