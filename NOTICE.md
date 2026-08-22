# NOTICE

## Origin and attribution

**huahua-buzz-mobile** is a fork of the `mobile/` directory of [block/buzz](https://github.com/block/buzz), maintained by [azure5100](https://github.com/azure5100) and published as a standalone repository. The import baseline is upstream commit `7ff5fc31` (2026-08-02, "feat(acp): deliver system prompt via _meta.systemPrompt (#4395)") — a `main`-branch snapshot, not the `v0.4.11` tag.

- Upstream project: **Buzz** — https://github.com/block/buzz
- Upstream license: Apache License 2.0
- Upstream copyright and license headers in the source files remain intact.

## Local modifications

This repository contains three categories of changes relative to the upstream snapshot:

1. **Import baseline** — the upstream `mobile/` tree at commit `7ff5fc31` (2026-08-02), imported as a standalone repo (no functional change).
2. **`gpt_markdown` pinned to `1.1.6`** — locks the Markdown rendering dependency for reproducible builds.
3. **Private-relay pairing switch (debug-only)** — a compile-time opt-in (`--dart-define=ALLOW_PRIVATE_RELAY=true`, `kDebugMode`-gated) that lets debug builds pair with relays on the local network (RFC 1918 LAN addresses; the `wss://` requirement for non-localhost relays still applies). Release builds are unaffected and always enforce the upstream strict relay validation. See `docs/PAIRING.md`.

All local changes are made under the same Apache-2.0 license.

## License

This repository is licensed under the **Apache License 2.0** — see [LICENSE](LICENSE) for the full text.

Unless required by applicable law or agreed to in writing, the software is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.

"Buzz" and related marks are the property of their respective owners; this fork is not affiliated with or endorsed by the upstream project.
