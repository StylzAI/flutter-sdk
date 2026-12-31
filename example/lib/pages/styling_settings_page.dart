import 'package:flutter/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import '../store.dart';
import '../styling.dart';

/// For developers: which server the SDK uses, and a switch to see the store without it.
class StylingSettingsPage extends StatelessWidget {
  const StylingSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sense = StylzSenseScope.maybeOf(context);
    final features = [
      for (final feature in StylzFeature.values)
        if (sense?.has(feature) ?? false) feature.name,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('SDK settings')),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('Use the SDK'),
            subtitle: const Text('Turn it off to see the store as it is before Stylz goes live.'),
            value: store.stylingOn,
            onChanged: store.switchStyling,
          ),
          if (isDemo)
            SwitchListTile(
              title: const Text('Sign-in tokens work'),
              subtitle: const Text(
                "Turn it off to see the phone sign-in shoppers get when your token can't be used.",
              ),
              value: store.tokensWork,
              onChanged: store.switchTokens,
            ),
          const _Setting('Mode', isDemo ? 'Demo: sample data in the app, no network' : 'Server'),
          if (!isDemo) ...[
            const _Setting('Environment', environment),
            const _Setting('Partner key', partnerKey),
            const _Setting('App id', appId),
            const _Setting('Preview code', previewCode == '' ? 'Not set' : 'Set'),
          ],
          _Setting(
            'Status',
            sense?.isOn ?? false ? 'On' : 'Off, or its settings could not be loaded',
          ),
          if (features.isNotEmpty) _Setting('Features', features.join(', ')),
        ],
      ),
    );
  }
}

class _Setting extends StatelessWidget {
  const _Setting(this.name, this.value);

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(title: Text(name), subtitle: Text(value));
}
