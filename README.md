![ZenVaultCore. The key derivation behind Zen Passwords, in the open. wrapKey equals HKDF of Argon2id of the password XOR HKDF of the Secret Key. Argon2id at up to 256 MiB per guess, tests passing on macOS and Linux, Apache 2.0 licensed, 220 lines of code.](.github/social-preview.png)

# ZenVaultCore

[![Tests](https://github.com/zenproductsai/zen-vault-core/actions/workflows/tests.yml/badge.svg)](https://github.com/zenproductsai/zen-vault-core/actions/workflows/tests.yml)

The key derivation and sealing code used by [Zen Passwords](https://www.zenproducts.ai/apps/zen-passwords).

This is the part of the app that turns your master password into the key that protects your vault.
It is published so that anyone can read it, run it, and check that it does what we say it does.

**It has not been independently audited.** If you find something wrong with it, please see
[SECURITY.md](SECURITY.md).

## What this is, and what it is not

This repository contains **only** the cryptographic core: about 220 lines of key derivation, plus
the test vectors that pin it. It is deliberately small, because a small thing can be read in an
afternoon and a large thing cannot.

It is **not** the Zen Passwords app. The interface, the sync, the AutoFill extension, the storage
layer and the rest of the product are not here and are not open source. What is here is the part
where a mistake would be unrecoverable, which is the part worth showing you.

There are no dependencies beyond Argon2 itself and, off Apple platforms, swift-crypto. There is no
network code, no file access, no Keychain, and no state. Every function is pure: the same inputs
always produce the same key.

The vectors run on every push against both backends, macOS through CryptoKit and Linux through
swift-crypto, so the cross-platform claim above is checked rather than asserted.

## Verify it yourself

```bash
git clone https://github.com/zenproductsai/zen-vault-core.git
cd zen-vault-core
swift test
```

Six tests should pass. They are not self-referential: the fixtures in
`Tests/ZenVaultCoreTests/Fixtures/` are real encrypted backups produced by the shipping app, so a
pass means this code reproduces what the app actually wrote, rather than merely agreeing with
itself.

The test data is synthetic. The master passwords are printed in the `-expected.json` files on
purpose, so you can decrypt the fixtures and see for yourself.

## How a vault key is derived

A stored one byte marker records the exact parameters a vault was written with. A vault can only
ever be reopened with the same parameters it was created with, so markers are never reused and
never redefined.

| Marker | Derivation |
|---|---|
| 1 | PBKDF2-HMAC-SHA256, 120,000 iterations. Legacy, read only. Vaults migrate off it. |
| 2 | Argon2id, 32 MiB, t=3, p=2 |
| 3 | Argon2id, 64 MiB, t=3, p=4 (RFC 9106 mobile profile) |
| 4 | Two secrets: password **and** Secret Key. Neither alone derives the key. |
| 5 | Argon2id, 128 MiB, t=3, p=4 |
| 6 | Argon2id, 256 MiB, t=3, p=4 |

New vaults calibrate the device at creation time and keep the strongest tier that still unlocks
inside a one second budget, starting at marker 6 and stepping down. This is why the memory cost is
a range rather than a single number.

The derived key never encrypts your data directly. It unwraps a random 256 bit data encryption key,
which is what actually seals each item with AES-GCM. Changing your master password rewraps that key
rather than re-encrypting the vault.

### The two secret derivation (marker 4)

```
wrapKey = HKDF( Argon2id(password, salt) XOR HKDF(secretKey, salt) )
```

Missing or wrong either secret produces a different key, so the vault simply fails to open. A
stolen backup file is therefore not brute forceable with the password alone, because the Secret Key
is never in it. Both HKDF `info` strings and the XOR order are part of the on-disk format.

## Why this package exists

It was extracted after a real bug. The same crypto had been written three times: once in the app,
once in the command line tool, once in the browser based viewer. They drifted. The app moved to
markers 4, 5 and 6 while the other two still only understood 3, which meant a backup exported from
a current build could not be opened by either companion tool.

No test caught it, because the only test vector was for marker 3 and everything agreed about
marker 3. There is now one implementation and a test that fails if any marker the app can produce
lacks a fixture.

## Reading the code

[`Sources/ZenVaultCore/ZenVaultKDF.swift`](Sources/ZenVaultCore/ZenVaultKDF.swift) is the whole
thing. Start at `deriveWrapKey`, which is the single mapping from a stored marker to its
parameters. Everything else is a primitive it calls.

## Licence

Apache License 2.0. See [LICENSE](LICENSE). Apache rather than MIT for the patent grant, which
protects both you and us, and which a permissive licence without one does not give either of us.
