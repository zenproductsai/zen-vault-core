# Reporting a security issue

**Please tell us privately first.** Email **hello@zenproducts.ai** with what you found and how to
reproduce it. Do not open a public issue for a security problem.

We will confirm we received your report. If it is a real issue we will tell you what we are doing
about it and when it ships, and we will credit you when it is fixed unless you would rather we did
not.

We are a very small team, so we are not going to promise a response time we cannot keep. We will
not ignore you.

## What we are most interested in

- A way to derive the wrap key without both secrets for a marker 4 vault.
- Any input that makes derivation return a key it should not, rather than failing.
- A marker whose parameters here do not match what the app actually writes. The fixtures in
  `Tests/ZenVaultCoreTests/Fixtures/` are the reference; a mismatch is a real bug.
- Anything that makes a wrong password or a wrong Secret Key open a vault, in any circumstance.
- Misuse of the primitives: nonce handling, the AAD binding, the HKDF `info` strings, the XOR order.

## What is out of scope here

This repository is the cryptographic core only. The app, sync, AutoFill, and storage are not in it,
so findings about those cannot be checked against this code. Please still email us about them.

Also out of scope: that the code is not audited, that Argon2 parameters could always be higher, and
that a weak master password is guessable. We know. The first is something we intend to fix, the
second is a latency trade we make deliberately and document, and the third is true of every vault.

## Please do not

Test against anyone's real vault but your own. Everything you need to exercise this code is in the
fixtures, and their passwords are published alongside them for exactly that reason.
