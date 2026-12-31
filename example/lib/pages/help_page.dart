import 'package:flutter/material.dart';

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (context) => const HelpPage()));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Help')),
        body: ListView(
          children: const [
            ListTile(
              title: Text('Delivery'),
              subtitle: Text('Three to five days, free on every order.'),
            ),
            ListTile(
              title: Text('Returns'),
              subtitle: Text('Free within 14 days. We collect from your door.'),
            ),
            ListTile(
              title: Text('Talk to us'),
              subtitle: Text('help@jamunlane.example, 10 am to 7 pm every day.'),
            ),
          ],
        ),
      );
}
