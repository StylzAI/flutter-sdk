import 'package:flutter/material.dart';

import '../store.dart';

/// The store's own login.
class SignInPage extends StatelessWidget {
  const SignInPage({super.key});

  /// Returns true once the shopper has signed in, and false when they go back.
  static Future<bool> open(BuildContext context) async =>
      await Navigator.of(context).push(
        MaterialPageRoute<bool>(builder: (context) => const SignInPage()),
      ) ??
      false;

  void _signIn(BuildContext context) {
    StoreScope.read(context).signIn();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Sign in to Jamun Lane')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const Text("This is a sample store, so there's no password and nothing is sent."),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => _signIn(context),
              child: const Text('Continue as ${Store.sampleShopper}'),
            ),
          ],
        ),
      );
}
