import 'package:flutter/material.dart';

import '../services/auth_service.dart';

Future<bool> firebaseAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is StateError
                ? error.message
                : AuthService.errorMessage(error),
          ),
        ),
      );
    }
    return false;
  }
}
