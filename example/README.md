# Example store

Jamun Lane, a small made-up fashion store that uses the `stylz_sense` SDK in every place a real store would.

## Run it

```sh
cd example
flutter run
```

It starts in demo mode: sample data inside the app, no server and nothing to set up.

## See the sign-in

1. Open a product and tap "Outfit score". You aren't logged in to the store, so its own login opens.
2. Log in. The SDK signs you in from the store's token, asks the style profile questions once, and shows the score.
3. Open Account and sign out. That signs you out of the SDK too.

To see the phone sign-in shoppers get when your token can't be used, open Account, then SDK settings, and turn off
"Sign-in tokens work" before you sign in. Any 10-digit number works, with the code `1234`.

## Where to look

Start with [`lib/styling.dart`](lib/styling.dart). It holds the whole set-up.

| What | Where |
| --- | --- |
| Create the SDK, set the look, answer its requests (`StylzHost`) | `lib/styling.dart` |
| `StylzSenseScope` above `MaterialApp`, and `StylzSearchButton` | `lib/app.dart` |
| Turn your product into a `StylzProduct`, and back | `lib/catalogue.dart` |
| `StylzOutfitScoreBadge` over a product card's picture | `lib/widgets/product_tile.dart` |
| `StylzOutfitScoreButton`, `StylzTryOnButton`, `StylzCompleteTheLook` and `StylzSimilarItems` | `lib/pages/product_page.dart` |
| The size picker behind the SDK's "Add to bag" buttons | `lib/widgets/size_picker.dart` |
| Page views | `PageViewRecorder` in `lib/styling.dart` |
| `events.addedToBag`, for the store's own button | `lib/pages/product_page.dart` |
| `events.orderPlaced` | `lib/pages/checkout_page.dart` |
| Signing in with the store's own login (`signIn`) | `lib/styling.dart` and `lib/pages/sign_in_page.dart` |
| Just for you, My try-ons and Style profile in a menu, and signing out | `lib/pages/account_page.dart` |
| Camera and photo texts for iOS | `ios/Runner/Info.plist` |
| A test that the store tells the SDK about each step | `test/store_test.dart` |

`lib/store.dart` and the other pages are the store itself and have nothing to do with the SDK.

To see the store without the SDK, open Account, then SDK settings, and turn off "Use the SDK".

## Try it with a real server

```sh
flutter run \
  --dart-define=STYLZ_PARTNER_KEY=pk_your-store_… \
  --dart-define=STYLZ_APP_ID=com.yourstore.app \
  --dart-define=STYLZ_ENVIRONMENT=staging \
  --dart-define=STYLZ_PREVIEW_CODE=…
```

| Value | |
| --- | --- |
| `STYLZ_PARTNER_KEY` | Your key. Without it the app runs in demo mode. |
| `STYLZ_APP_ID` | An app id registered with us. `com.example.stylzsense` when left out. |
| `STYLZ_ENVIRONMENT` | `staging`, or any server's address, such as `http://localhost:3100/v1`. `staging` when left out. |
| `STYLZ_PREVIEW_CODE` | Needed until we turn the SDK on for your shoppers. |

Shoppers sign in with their phone number here, because the example has no backend to sign a token.

SDK settings, under Account, shows which server is in use and whether your settings loaded.

The sample products aren't in your catalogue, so they have no pictures, scores or similar items on a real server. Put a
few of your own in `catalogue` in `lib/catalogue.dart`. Search and Just for you work without that, and what they find
opens in the store's product page.

On an Android emulator, `localhost` is the emulator itself. Run `adb reverse tcp:3100 tcp:3100` first to reach a server
on your computer.

## Tests

```sh
flutter test                    # the store and what it tells the SDK
flutter test integration_test   # on a phone, simulator or emulator: sign-in is kept in its secure storage
```
