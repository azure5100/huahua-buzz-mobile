# huahua-buzz-mobile

**Buzz Mobile for Android** — the Flutter mobile client for [Buzz](https://github.com/block/buzz), a Nostr-based messaging platform for human–agent collaboration.

> **huahua出品** · Maintained by [azure5100](https://github.com/azure5100)

[![License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)

## What is this?

Buzz Mobile puts your Buzz communities in your pocket: channels, DMs, activity feed, forums, profiles, and agent activity — the same relay-backed experience as the desktop app, on your phone. Pair it with any Buzz community by scanning a QR code, and your identity follows you (NIP-44 encrypted, stored in the OS secure keystore).

## Quick start

```bash
flutter pub get
flutter run          # debug build on a connected device/emulator
```

Requires Flutter 3.41.x / Dart 3.11.x. See [docs/BUILDING.md](docs/BUILDING.md) for full build and release-signing instructions, and [docs/PAIRING.md](docs/PAIRING.md) to connect your phone to a community.

## Features

- **Channels & DMs** — threaded chat, image/video sharing, link previews, agent activity
- **QR pairing** — scan a pairing code from the Buzz desktop app; SAS-verified end-to-end handshake
- **Identity & security** — NIP-44 encrypted Nostr identity, stored in Android Keystore / iOS Keychain
- **Catppuccin theming** — light (Latte) and dark (Macchiato), matching the desktop client
- **Pulse / forum / search** — full community surface, not a read-only viewer

## Origin

This repository is a fork of the `mobile/` directory of [block/buzz](https://github.com/block/buzz) (Apache-2.0). The import baseline is upstream commit `7ff5fc31` (2026-08-02, "feat(acp): deliver system prompt via _meta.systemPrompt (#4395)") — a `main`-branch snapshot, not the `v0.4.11` tag. Local changes:

| Change | Commit intent | Notes |
|---|---|---|
| Import baseline | Upstream `mobile/` tree at commit `7ff5fc31` (2026-08-02) | No functional change |
| `gpt_markdown` pinned to `1.1.6` | Reproducible builds | Locks a dependency that upstream ranges |
| Private-relay pairing switch | Debug-only opt-in | See below |

### Private-relay switch (debug builds only)

Upstream Buzz Mobile only connects to public `wss://` relays. This repo adds a compile-time switch so a **debug** build can pair with a relay on your local network (e.g. a self-hosted Buzz relay):

```bash
flutter run --dart-define=ALLOW_PRIVATE_RELAY=true
```

- Guarded by `kDebugMode` — **release builds are never relaxed**, and the switch has no effect there.
- When enabled, relay validation additionally accepts private-network destinations (RFC 1918 LAN IPs). The `wss://` requirement for non-localhost relays still applies — plaintext `ws://` remains restricted to localhost.
- Off by default. Not intended for production or distribution.

Details: [docs/PAIRING.md](docs/PAIRING.md) → "Private / self-hosted relays".

## Documentation

| Doc | What it covers |
|---|---|
| [docs/BUILDING.md](docs/BUILDING.md) | Environment setup, Android builds, release signing, APK output |
| [docs/PAIRING.md](docs/PAIRING.md) | QR / code pairing, relay URL rules, SAS verification, troubleshooting |
| [NOTICE.md](NOTICE.md) | Attribution, local modifications, license statement |

## License

Apache-2.0 — see [LICENSE](LICENSE). Based on [block/buzz](https://github.com/block/buzz); attribution and modification history in [NOTICE.md](NOTICE.md).
