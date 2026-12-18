# dream_migrate Makefile

.PHONY: test build format check check-snippets docs db-up db-down clean

# Run the tests with line coverage (fails below 100%). The tests need the
# PostgreSQL server of `make db-up`.
test:
	@gleam test

build:
	@gleam build

format:
	@gleam format src test

# Run everything CI runs: format check, build, tests, docs build and the
# snippet check. Start the test server with `make db-up` first.
check:
	@gleam format --check src test
	@gleam build
	@gleam test
	@gleam docs build
	@gleam run -m dream_snippets

check-snippets:
	@gleam run -m dream_snippets

docs:
	@gleam docs build

# Start the PostgreSQL 16 server of the tests, at localhost:5436, and wait
# until it accepts connections.
db-up:
	@docker compose up -d --wait postgres

# Stop the test server. It keeps no data.
db-down:
	@docker compose down

clean:
	@gleam clean
	@rm -f erl_crash.dump
