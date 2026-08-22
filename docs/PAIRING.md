# Pairing your phone with a Buzz community

Pairing is how a phone joins a Buzz community: it loads the community's relay address and your encrypted identity in one secure handshake. After pairing, the app talks to the community relay directly — no cloud middleman.

## How pairing works

1. **Get a pairing code.** In the Buzz desktop app (or your community's administration surface), open the pairing QR code.
2. **Scan or paste.** On first launch, Buzz Mobile shows the pairing screen. Scan the QR, or paste the code manually.
3. **SAS check.** Both the phone and the desktop show a short SAS code. Only confirm on both sides if the codes **match exactly** — this proves no one is intercepting the handshake.
4. **Transfer.** The app performs an ephemeral-key handshake (ECDH) and receives your community credentials, encrypted (NIP-44). Credentials are stored in the device secure storage (Android Keystore / iOS Keychain).

You can pair additional communities later from the app (the same flow, with an already-signed-in identity).

### Pairing code formats

- `nostrpair://…` — NIP-AB pairing code (current format).
- `buzz://…` — legacy format, still accepted.

Both carry the relay address(es) the app will connect to, plus the pairing payload.

## Relay URL rules

Before connecting, the app validates every relay URL from the pairing code:

| Build | `wss://` public host | `wss://`/`ws://` localhost | RFC 1918 LAN IP (e.g. `192.168.x.x`) |
|---|---|---|---|
| Release | ✅ allowed | ❌ blocked | ❌ blocked |
| Debug | ✅ allowed | ✅ allowed (local dev) | ❌ blocked |
| Debug + `ALLOW_PRIVATE_RELAY=true` | ✅ allowed | ✅ allowed | ✅ allowed (`wss://` only) |

The switch relaxes the private-address check only — non-localhost relays must still be `wss://`, so a LAN relay needs TLS (e.g. `wss://192.168.x.x:…`), not plaintext `ws://`.

Additional rules that always apply:

- The URL must be an **origin**: no path (other than `/`), no query, no fragment, no userinfo.
- Scheme must be `ws` or `wss`; release builds require `wss`.

### Private / self-hosted relays

To pair a debug build with a relay on your local network (for example, a self-hosted Buzz relay on `192.168.x.x`):

```bash
flutter run --dart-define=ALLOW_PRIVATE_RELAY=true
```

This opt-in only exists in debug builds (`kDebugMode`-gated) — release builds always enforce the strict rules above. The LAN relay must be reachable over TLS: plaintext `ws://` remains localhost-only, so use a `wss://` endpoint (for example, behind a TLS reverse proxy). The switch is intended for local development and LAN testing, not for distributing builds to other people.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| "Relay URL must use WSS" | The pairing code points at a plaintext `ws://` host (non-localhost) | Use a `wss://` relay — the switch relaxes the private-address check, not the `wss://` requirement |
| "Relay URL must be an origin" | The relay URL has a path/query/fragment | Use the bare origin, e.g. `wss://relay.example.com` |
| Pairing hangs on "connecting" | Relay is unreachable from the phone's network | Check the phone is on the same network (LAN relay) or has internet access; verify the relay is up |
| SAS codes don't match | Someone/something is between the two devices | **Do not confirm.** Regenerate the pairing code and retry |
| Scanner won't open | Camera permission not granted | Grant camera permission and reopen the pairing screen |
