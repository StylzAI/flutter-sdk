# Signing shoppers in with your own login

Shoppers who are logged in to your store can use the styling features without logging in again. Your backend confirms
who they are with a short-lived signed token, and we sign them in from it.

## 1. Make a signing key

Create an RSA key pair for each environment, and send us the **public** keys only:

```shell
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out stylz-signing-key.pem
openssl pkey -in stylz-signing-key.pem -pubout -out stylz-signing-key.pub.pem
```

Keep the private key on your backend. Anyone who has it can sign in as any shopper, so never put it in your website or
app, and tell us at once if it leaks. To change keys, send us the new public key first: we accept both until you've
switched.

## 2. Add an endpoint that issues the token

It must need your normal login, and take the shopper from that session, never from the request. It returns a JWT signed
with `RS256`:

| Claim                   | Value                                                                                    |
| ----------------------- | ---------------------------------------------------------------------------------------- |
| `iss`                   | The name we gave you, for example `your-store`                                           |
| `aud`                   | `https://sense.stylz.in` in production, `https://sense-staging.stylz.in` for staging     |
| `sub`                   | Your id for the shopper. It must never change                                            |
| `iat`, `exp`            | When it was issued and when it expires, at most 10 minutes later. We suggest 5           |
| `phone_number`          | `+91` and 10 digits, for example `+919876543210`                                         |
| `phone_number_verified` | `true`, and only if the shopper has proved the number is theirs, for example with a code |
| `name`                  | Optional                                                                                 |
| `email`                 | Optional. We ignore it unless `email_verified` is also `true`                            |

We find the shopper's account by their phone number, so a wrong or unverified number would open someone else's. Leave
`phone_number` out when you don't have a verified one, and we'll ask the shopper for it ourselves.

```js
import jwt from "jsonwebtoken";

app.get("/auth/stylz-token", requireLogin, (req, res) => {
  const { id, phone, phoneVerified, fullName } = req.user;
  const token = jwt.sign(
    { name: fullName, ...(phoneVerified && { phone_number: phone, phone_number_verified: true }) },
    process.env.STYLZ_SIGNING_KEY,
    {
      algorithm: "RS256",
      issuer: "your-store",
      audience: "https://sense.stylz.in",
      subject: String(id),
      expiresIn: "5m",
    },
  );
  res.set("Cache-Control", "no-store").json({ token });
});
```

## 3. Hand us the token

We ask for it only when a shopper opens something that needs an account. Your function returns:

- the token, once the shopper is logged in. If they aren't yet, open your own login and return the token afterwards
- `null` if they decide not to log in

If it throws, or we can't accept the token, we show our own phone login instead.

It must always finish, with a token, `null` or an error, including when the shopper closes your login. We don't time it
out, because logging in can take minutes, so one that never finishes leaves the shopper unable to sign in. We never call
it again while an earlier call is still running.

On your website, once on each page load. Our script tag is `async`, so `StylzSense` may not exist yet:

```js
function setUpStylz() {
  StylzSense.setSignIn(async () => {
    if (!(await showLoginIfNeeded())) return null;
    const response = await api.get("/auth/stylz-token");
    return response.data.token;
  });
}

if (window.StylzSense) setUpStylz();
else document.addEventListener("stylz-sense:ready", setUpStylz, { once: true });
```

While your function runs, our panel waits behind your page's own layers. Your login must open over the page the shopper
is on, with a `z-index` above 1001. Moving to another page cancels the sign-in, and so does closing our panel: a token
that arrives after that isn't used.

In your Flutter app:

```dart
StylzHost(
  signIn: (context) async {
    if (!await showLoginIfNeeded(context)) return null;
    return yourApi.stylzToken();
  },
  // …
)
```

## 4. Sign them out

When a shopper logs out of your store, or switches account, sign them out of ours too, so the next person on the device
doesn't see their photos: `window.StylzSense?.signOut()` on your website, `sense.session.signOut()` in your app. It
does nothing when nobody is signed in.

It also cancels a sign-in that is under way. Call it when a shopper logs out, or when a different shopper replaces the
one who was logged in, but not on every login: the login may be the one we asked for, and it would be cancelled.

## Privacy

Your privacy policy needs to say that you share the shopper's name, phone number and email with us for styling.
