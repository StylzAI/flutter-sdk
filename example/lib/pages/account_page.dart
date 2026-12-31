import 'package:flutter/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import '../store.dart';
import '../styling.dart';
import 'help_page.dart';
import 'sign_in_page.dart';
import 'styling_settings_page.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  void _signOut(BuildContext context) {
    StoreScope.read(context).signOut();
    StylzSenseScope.read(context)?.session.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sense = StylzSenseScope.maybeOf(context);
    return PageViewRecorder(
      StylzPage.other,
      child: Scaffold(
        appBar: AppBar(title: Text(store.shopperName ?? 'Your account')),
        body: ListView(
          children: [
            if (sense != null && sense.isOn) ...[
              const _Heading('Your style'),
              if (sense.has(StylzFeature.justForYou))
                _Entry(Icons.auto_awesome, 'Just for you', () => sense.openJustForYou(context)),
              if (sense.has(StylzFeature.tryOn))
                _Entry(Icons.checkroom, 'My try-ons', () => sense.openMyTryOns(context)),
              _Entry(Icons.face_outlined, 'Style profile', () => sense.openProfile(context)),
            ],
            const _Heading('Jamun Lane'),
            _Entry(Icons.help_outline, 'Help', () => HelpPage.open(context)),
            _Entry(
              Icons.tune,
              'SDK settings',
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (context) => const StylingSettingsPage()),
              ),
            ),
            if (store.isSignedIn)
              _Entry(Icons.logout, 'Sign out', () => _signOut(context))
            else
              _Entry(Icons.login, 'Sign in', () => SignInPage.open(context)),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
      );
}

class _Entry extends StatelessWidget {
  const _Entry(this.icon, this.title, this.onTap);

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        onTap: onTap,
      );
}
