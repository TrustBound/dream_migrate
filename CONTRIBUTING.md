# Contributing to dream_migrate

dream_migrate applies database migrations. A fault in it can leave a production database half changed, so every change comes with tests that show what it does. Open an issue before you add a function, a setting or a command, and say what it is for.

## Check the release dependencies

The release branch pins Dream Postgres 3 and the development checker, Dream Quality, to full Git commits. CI compares the Git sources in the root manifest and lock, then runs the complete Dream Standards checks. For a pull request, give the checker the metadata file with `--pull-request` and the destination with `--base`. A release branch as the source of a pull request into `main` does not authorize Git dependencies.

Before merging into `main`, replace the pins with measured Hex ranges, refresh the lock and Rangefinder reports, and run the checks again.

## Run the tests

1. Run `make db-up`. It starts the PostgreSQL 16 server of the tests at localhost:5436, with Docker.
2. Run `gleam test`.
3. Make sure that the line coverage is 100%. The test main fails the run below 100%.
4. Run `make db-down` when you are done. The server keeps no data.

The tests are black-box tests with [dream_test](https://github.com/TrustBound/dream_test). Each test has the parts Arrange, Act and Assert, makes one assertion, and compares exact values.

- Each test is its own `it`, written out. Do not make tests from a list of cases.
- A test name says what a user of the package gets, not which function runs.
- Every assertion is a matcher. A custom matcher goes in its own file in `test/matchers`, and is written so that other tests can use it.
- Test data goes in `test/fixtures`.

## Write the code

Follow the [Dream naming conventions](https://github.com/TrustBound/dream/blob/main/docs/reference/naming-conventions.md). Import names unqualified, and qualify a name only when two names clash. Give each module and each function one job. Do not nest `case` expressions, and do not use `panic` or `let assert` in `src`.

## Write the docs

Every code block in the README, the guides, the doc comments and the release notes is a copy of a tested file. `gleam run -m dream_snippets` checks each block against its file.

1. Put the code in a file in `test/snippets`, and add a test for it to `test/dream_migrate/snippets_test.gleam`.
2. Put a heading directly above the block. End the heading with the "Tested snippet" badge, which links to the file at the release tag, for example `https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/read_folder.gleam`. Add `#L4-L9` to the link for a part of a file.
3. In the README, add the guide badge after the tested snippet badge. It links to the section of the guide that shows the same code.
4. Give each fence a language.

## Before a commit

Run `make check`: the format check, the build, the tests, the docs build and the snippet check.

A commit message has the form `feat: <name>`, `fix: <name>` or `docs: <name>`, a blank line, and then the sections `Why This Change Was Made`, `What Was Changed` and `Note to Future Engineer`.
