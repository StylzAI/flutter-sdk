# Stylz Sense for Flutter

Outfit scores, complete the look, similar items, search, Just for you and try-on inside your Flutter app, under your
own brand. Shoppers see your name, colours and fonts only.

The [example store](example/README.md) shows every part of this in a small working app.

Needs Flutter 3.22 (Dart 3.4) or later, iOS 15 or later, and Android 6 (API 23) or later. See [Versions](#versions).

## Set up

```dart
import 'package:stylz_sense/stylz_sense.dart';

final sense = StylzSense(
  partnerKey: 'pk_your-store_…',
  appId: 'com.yourstore.app',
  environment: StylzEnvironment.staging,
  previewCode: '…',
  host: StylzHost(
    openProduct: (context, product) => openYourProductPage(context, product.productUrl),
    openLink: (context, link) => openYourWebView(context, link),
    addToBag: (context, product) => showYourSizePickerAndAdd(context, product),
    openSupport: (context) => openYourSupport(context),
    signIn: (context) async {
      if (!await showYourLoginIfNeeded(context)) return null;
      return yourApi.stylzToken();
    },
    onError: (error, stackTrace) => yourCrashReporter.record(error, stackTrace),
  ),
);

runApp(StylzSenseScope(sense: sense, child: const YourApp()));
```

- `appId` is the bundle or package id you registered with us. If iOS and Android differ, pass the one the app is
  running as.
- `environment` is production unless you say otherwise. `StylzEnvironment.custom('https://…/v1')` takes any server.
- `previewCode` turns the SDK on for you before it's live for shoppers. Leave it out of released builds.
- `addToBag` returns true once the product is in the bag. Without it, no "Add to bag" buttons are shown.
- `signIn` lets shoppers who are logged in to your app skip our phone sign-in. See [The shopper](#the-shopper).
- `openSupport`, `signIn` and `onError` are optional.
- The `context` your functions get is above our screens, so what you open from it has your app's own theme.

We switch the SDK and each feature on from our side. While it's off, or if its settings can't be loaded, every widget
takes no space and nothing opens, so you can release the integration early. If settings couldn't be loaded, call
`sense.start()` to try again, for example when the connection returns.

### Products you pass in

```dart
StylzProduct(
  productUrl: 'https://yourstore.com/products/olive-wrap-top',
  imageUrl: 'https://cdn.shopify.com/s/files/…/olive-wrap-top.jpg',
  title: 'Olive Wrap Top',
  brand: 'Tarini',
  price: 1799,
  currency: 'INR',
)
```

We find the product in your catalogue by these two addresses, so they must be the originals:

- `productUrl`: the product's page on your website, `https://yourstore.com/products/<handle>`, even though the shopper
  is in the app. Not a deep link or a short link.
- `imageUrl`: the image address exactly as it is in your catalogue. Not a resized copy, and not one that goes through
  an image proxy or your own image server. The SDK asks for a smaller size itself when it shows it.

### Where the widgets go

- `StylzSearchButton`: over your home and listing pages, as a `Scaffold`'s `floatingActionButton`.
- `StylzOutfitScoreBadge(product: …)`: in a corner of the picture on your product cards. Put it right in the
  corner: it has its own margin.
- `StylzOutfitScoreButton(product: …)` and `StylzTryOnButton(product: …)`: on your product page, near the price and
  the buy button.
- `StylzCompleteTheLook(product: …)` and `StylzSimilarItems(product: …)`: lower on your product page, as wide as the
  screen, in the page's own scroll view.

Our own pages open from your menus. Show those entries only while they lead somewhere:

```dart
final sense = StylzSenseScope.maybeOf(context);
if (sense != null && sense.has(StylzFeature.justForYou))
  ListTile(title: const Text('Just for you'), onTap: () => sense.openJustForYou(context)),
if (sense != null && sense.has(StylzFeature.tryOn))
  ListTile(title: const Text('My try-ons'), onTap: () => sense.openMyTryOns(context)),
if (sense != null && sense.isOn)
  ListTile(title: const Text('Style profile'), onTap: () => sense.openProfile(context)),
```

### iOS

Add these to `Info.plist`. iOS closes an app that opens the camera without them.

```xml
<key>NSCameraUsageDescription</key>
<string>Take a photo to try clothes on and find your best colours.</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>Choose a photo to try clothes on or to search with.</string>
```

### Android

Your main `AndroidManifest.xml` needs `<uses-permission android:name="android.permission.INTERNET"/>`. Flutter adds it
to debug builds only, so without it the SDK stays off in a released app.

There is nothing else to add. If your own manifest declares the `CAMERA` permission, Android makes the app ask for it
before the camera opens.

### Privacy forms

Both app stores ask what your app collects. The SDK sends the shopper's mobile number, their photos, the products they
look at, your order numbers and a random id for the install. Add these to your answers.

With `signIn`, your token also gives us the shopper's id in your store, and their name and email if you include them.
Add those too, and say in your privacy policy that you share them and the phone number with us for styling. The SDK
sends the token to us once, and never stores or prints it.

## Tell the SDK what happens in your app

```dart
sense.events.addedToBag(product, quantity: 1, variantId: '…');
sense.events.orderPlaced('1001');
sense.events.openedFromLink(uri);
sense.events.track(StylzEvent.pageView, page: StylzPage.product, productUrl: product.productUrl);
```

- `addedToBag`: when a shopper uses one of *your* add-to-bag buttons. The SDK's own buttons record it themselves.
- `orderPlaced`: on your order confirmation, with the order number the shopper sees. It's kept and sent again if it
  can't be sent now, and reporting an order twice counts once.
- `openedFromLink`: when a link opens your app, so orders are credited to its campaign.
- `track` with `pageView`: when a shopper opens a product, collection or other page, once each time. Calling it from a
  page's `initState` is fine, even for the first page: events are kept until your settings have loaded.

## The shopper

### Your own login

Without `signIn`, shoppers sign in to the styling features with their phone number and a code. Pass it to `StylzHost`
and those who are logged in to your app skip that. Your backend signs a short-lived token that says who they are:
[Signing shoppers in with your own login](docs/sign-in.md) has the steps.

We call `signIn` only when a shopper who isn't signed in opens something that needs an account, such as an outfit score,
and again once their session with us has expired. It returns:

- the token. If they aren't logged in yet, open your login first and return the token afterwards. There's no time limit.
- `null` if they decide not to log in. They stay where they were.

If it throws, returns an empty string, or we can't accept the token, we ask for their phone number instead and tell
`onError` why.

- Always complete the future, also when the shopper leaves your login. Until then, other taps that need an account do
  nothing.
- Bring them back to the page they were on. If it's gone, they have to tap again.
- Don't call `sense.session.signOut()` while they log in, because it stops the sign-in.

### Signed in or not

`sense.session` says whether a shopper is signed in and notifies its listeners when that changes.

```dart
ListenableBuilder(
  listenable: sense.session,
  builder: (context, _) => sense.session.isSignedIn
      ? TextButton(onPressed: sense.session.signOut, child: const Text('Sign out of styling'))
      : const SizedBox.shrink(),
);
```

Call `sense.session.signOut()` when the shopper signs out of your app or switches account, so the next person on the
phone doesn't see their photos and scores.

## Your look

Colours, fonts and corner radius come from your settings with us and apply only inside SDK widgets. Override any of
them in code:

```dart
StylzSense(
  theme: const StylzThemeOverrides(
    primary: Color(0xFF111111),
    headingFont: 'YourSerif',
    bodyFont: 'YourSans',
    cornerRadius: 4,
    logo: AssetImage('assets/logo.png'),
  ),
  …
)
```

- **Fonts** are used by family name and must be bundled in your app, as declared under `fonts:` in your `pubspec.yaml`.
  The SDK never downloads fonts. When your settings name a family your app doesn't bundle, the font of your app's own
  theme is used. A family from another package is written `packages/<package>/<family>`.
- **Logo**: Flutter can't draw SVG files. If your logo is an SVG, pass a PNG here or your name is shown instead.

## Try it without a server

```dart
final sense = StylzSense.demo(host: host);
```

Demo mode answers everything from invented sample data in the app, with realistic waits. Any 10-digit number signs in
with the code `1234`, and any token your `signIn` returns is accepted. `StylzDemoServer.products` has products for your
own pages; show their pictures with `StylzImage`. None of it ends up in a release build that doesn't use it.

## Versions

| | Minimum |
| --- | --- |
| Flutter / Dart | 3.22 / 3.4 |
| iOS | 15 |
| Android | API 23, or 24 on recent Flutter versions, whose plugins need it |

| Dependency | Why |
| --- | --- |
| `http` | Requests and photo uploads |
| `http_parser` | Marks an upload as a JPG, PNG or WEBP; `http` already includes it |
| `flutter_secure_storage` | Keeps sign-in tokens in the iOS keychain and Android keystore |
| `shared_preferences` | Keeps the random visitor id, scores and unsent orders |
| `image_picker` | The phone's camera and photo picker |

The accepted ranges are wide so they fit around the versions your app already uses.

## Working on the SDK

- Import Material through `lib/src/material.dart`, never directly. Don't run `dart fix`: it moves imports to
  `material_ui` and `cupertino_ui`, which need Flutter 3.47.
- Give every text field `contextMenuBuilder: stylzContextMenu`.
- Avoid anything newer than Flutter 3.22, such as `Color.withValues` and `PopScope.onPopInvokedWithResult`.
- `flutter analyze` and `flutter test` must pass on both 3.22 and the current Flutter.
- `test/samples` holds an example of each answer the server gives.

## Licence

For Stylz partners only, to use in their own apps. See [LICENSE](LICENSE).
