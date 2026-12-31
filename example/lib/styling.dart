import 'package:flutter/material.dart';
import 'package:stylz_sense/stylz_sense.dart';
import 'package:url_launcher/url_launcher.dart';

import 'catalogue.dart';
import 'pages/help_page.dart';
import 'pages/product_page.dart';
import 'pages/sign_in_page.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets/size_picker.dart';

const partnerKey = String.fromEnvironment('STYLZ_PARTNER_KEY');
const appId = String.fromEnvironment('STYLZ_APP_ID', defaultValue: 'com.example.stylzsense');
const environment = String.fromEnvironment('STYLZ_ENVIRONMENT', defaultValue: 'staging');
const previewCode = String.fromEnvironment('STYLZ_PREVIEW_CODE');
const isDemo = partnerKey == '';

/// The SDK as the store uses it: a real server when a partner key is given, sample data otherwise.
StylzSense createSense(Store store, {StylzDemoServer? demoServer}) {
  if (isDemo) {
    return StylzSense.demo(
      host: _host(store),
      theme: _look,
      server: demoServer ?? createDemoServer(),
    );
  }
  return StylzSense(
    partnerKey: partnerKey,
    appId: appId,
    environment: environment == 'staging'
        ? StylzEnvironment.staging
        : const StylzEnvironment.custom(environment),
    previewCode: previewCode.isEmpty ? null : previewCode,
    host: _host(store),
    theme: _look,
  );
}

/// The SDK as it is while Stylz has it switched off for a store: every widget is still there and draws nothing.
StylzSense createSwitchedOffSense(Store store) => StylzSense.demo(
      host: _host(store),
      server: createDemoServer()..config['enabled'] = false,
    );

StylzDemoServer createDemoServer({bool delays = true}) {
  final server = StylzDemoServer(delays: delays);
  server.config['brand']['name'] = 'Jamun Lane';
  server.config['links'] = {
    'terms': 'https://example.com/terms',
    'privacy': 'https://example.com/privacy',
  };
  return server;
}

/// What the SDK asks the store to do.
StylzHost _host(Store store) => StylzHost(
      openProduct: (context, product) => ProductPage.open(context, store.productFor(product)),
      openLink: (context, link) => launchUrl(link, mode: LaunchMode.inAppBrowserView),
      addToBag: (context, product) async {
        final item = store.productFor(product);
        final size = await chooseSize(context, item);
        if (size == null) return false;
        store.addToBag(item, size);
        return true;
      },
      openSupport: HelpPage.open,
      signIn: isDemo ? (context) => _signIn(context, store) : null,
      onError: (error, stackTrace) => debugPrint('Send to your crash reporter: $error'),
    );

Future<String?> _signIn(BuildContext context, Store store) async {
  if (!store.isSignedIn && !await SignInPage.open(context)) return null;
  return store.stylingToken();
}

/// The store's own look, instead of the one in its settings.
const _look = StylzThemeOverrides(
  primary: StoreColors.jamun,
  onPrimary: Colors.white,
  accent: StoreColors.pink,
  surface: Colors.white,
  surfaceMuted: StoreColors.lilac,
  text: StoreColors.ink,
  textMuted: StoreColors.inkMuted,
  border: StoreColors.line,
  headingFont: StoreFonts.heading,
  cornerRadius: 18,
);

/// Records that the shopper opened a page, once each time [child] appears.
class PageViewRecorder extends StatefulWidget {
  const PageViewRecorder(this.page, {super.key, this.product, required this.child});

  final StylzPage page;
  final Product? product;
  final Widget child;

  @override
  State<PageViewRecorder> createState() => _PageViewRecorderState();
}

class _PageViewRecorderState extends State<PageViewRecorder> {
  @override
  void initState() {
    super.initState();
    StylzSenseScope.read(context)?.events.track(
          StylzEvent.pageView,
          page: widget.page,
          productUrl: widget.product?.url,
        );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
