<div align="center">
  <img src="https://raw.githubusercontent.com/TrustBound/dream/main/ricky_and_lucy.png" alt="Ricky Moony and Lucy, a moon shaped mascot for Dream with the star shaped mascot for Gleam, each with cute cartoon eyes and a smile" width="200">

<b>Database migrations you can trust in production.</b>

</div>

<br />

<div align="center">
  <a href="https://hex.pm/packages/dream_migrate"><img src="https://img.shields.io/hexpm/v/dream_migrate" alt="Hex Package"></a>
  <a href="https://github.com/TrustBound/dream_migrate/releases"><img src="https://img.shields.io/github/v/release/TrustBound/dream_migrate?label=Release" alt="Latest Release"></a>
  <a href="https://hexdocs.pm/dream_migrate"><img src="https://img.shields.io/badge/hex-docs-lightgreen.svg" alt="HexDocs"></a>
  <a href="https://github.com/TrustBound/dream_migrate/actions/workflows/ci.yml?query=branch%3Amain"><img src="https://img.shields.io/endpoint?url=https://raw.githubusercontent.com/TrustBound/dream_migrate/badges/coverage.json" alt="Coverage"></a>
  <a href="https://github.com/TrustBound/dream_migrate/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT License"></a>
  <a href="https://gleam.run"><img src="https://img.shields.io/badge/gleam-%E2%9C%A8-ffaff3" alt="Gleam"></a>
</div>

<br />

## What is Dream Migrate?

Dream Migrate changes your database schema one reviewed step at a time, and keeps an exact record of every step. A migration is applied completely or not at all, and a migration that fails is never recorded as applied. Your app and your production deploy run the same migrations in the same way.

## Features

The features are listed here as each one is built.

## A Quick Example

The quick example comes with the first release.

## Installation

```sh
gleam add dream_migrate
```

## Guides

The guides come with the first release.

## Requirements

- Gleam 1.19.2 or newer.
- Erlang/OTP 27 or newer. Dream Migrate runs on Erlang only.

## About Dream

[Dream](https://github.com/TrustBound/dream) is a collection of Gleam packages for building production web applications. Each package implements its standards completely, shares the same naming and style as the others, and is fully tested. TrustBound builds Dream for its own production systems and shares it in the hope that it helps yours.

Dream Migrate works on its own. You don't need the rest of Dream to use it.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
