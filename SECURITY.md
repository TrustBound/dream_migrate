# Security Policy

## Supported Versions

| Version | Supported          |
| ------- | ------------------ |
| 0.x     | ✅ Active support  |

## What dream_migrate Is

dream_migrate reads migration files from a folder of your app and applies them to your database. It runs the SQL that the files hold, as the database role that you give it.

## What dream_migrate Is Responsible For

- **The record**: a migration that fails is never recorded as applied.
- **The files**: it reads only the migration folder that you give it, and it refuses a file that it cannot read completely.
- **The errors**: an error names the file and the line. It never holds a password or a connection string.

## What You Are Responsible For

- **The SQL**: dream_migrate runs the SQL of your migration files as it is written. Review every migration file before it is merged.
- **The database role**: give dream_migrate a role that may change the schema, and give your app a role that may not.
- **The folder**: who can write to the migration folder of your app, and of your release image.

## Reporting a Vulnerability

**Do not report security vulnerabilities through public GitHub issues.**

Email: **engineering@trustbound.ai**

### What to Include

- **Type of vulnerability**
- **Location** in dream_migrate's code (file and function)
- **Steps to reproduce** with a minimal example
- **Impact**: what can an attacker do?
- **Proof of concept** if you have one

Report vulnerabilities in **dream_migrate's code**, not in your application code or in the SQL of your migrations.

### What to Expect

1. **Acknowledgment** within 48 hours
2. **Assessment** within 7 days
3. **Fix** coordinated with you on timing
4. **Release** with a security advisory
5. **Credit** in the advisory, if you want it

## Known Non-Issues

These are not dream_migrate vulnerabilities:

- SQL in a migration file that does harm when it runs. dream_migrate runs what the file holds.
- A migration folder that people who should not change it can write to.

## Dependencies

- **gleam_stdlib**
- **gleam_crypto**: the sha256 of each migration file
- **gleam_time**: the check that a migration timestamp is a real date and time
- **dream_errors**: the shared error type of the Dream packages

## Questions?

- **Security questions**: engineering@trustbound.ai
- **Other issues**: [GitHub Issues](https://github.com/TrustBound/dream_migrate/issues)
- **General discussion**: [GitHub Discussions](https://github.com/TrustBound/dream/discussions)
