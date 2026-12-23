//// Tests for the held connection, its session timeouts and the migration
//// lock, on the PostgreSQL test server.

import dream_migrate/postgres.{postgres}
import dream_migrate/report.{Report}
import dream_migrate/settings.{
  set_lock_timeout_milliseconds, set_statement_timeout_milliseconds, settings,
}
import dream_postgres/config.{TimeoutAfter, set_query_timeout}
import dream_test/matchers.{
  be_equal, be_error, be_none, be_ok, be_some, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/session_probe.{
  SecondRun, SessionFacts, advisory_lock_count, cut_own_connection, empty_run,
  send_lost_second_run, send_second_run, send_session_facts,
}
import fixtures/test_database.{
  closed_port_config, out_of_range_port_config, with_test_database,
}
import gleam/erlang/process.{new_subject, receive}
import gleam/option.{None}
import matchers/be_config_invalid.{be_config_invalid}
import matchers/be_connect_failed.{be_connect_failed}
import matchers/be_lock_timed_out.{be_lock_timed_out}
import matchers/extract_sql_state.{extract_sql_state}

pub fn tests() -> TestSuite {
  describe("the connection of a run", [
    group("one locked connection", [
      it(
        "holds the migration lock and the timeouts of the settings while the run works",
        fn() {
          use config <- with_test_database()
          // Arrange
          let facts = new_subject()
          let run_settings =
            settings()
            |> set_lock_timeout_milliseconds(1234)
            |> set_statement_timeout_milliseconds(5678)

          // Act
          let _run =
            postgres(config).with_locked_connection(
              run_settings,
              send_session_facts(facts, _),
            )

          // Assert
          receive(facts, 5000)
          |> should
          |> be_ok()
          |> be_equal(SessionFacts(
            locks: 1,
            lock_timeout: "1234ms",
            statement_timeout: "5678ms",
          ))
          |> or_fail_with("Expected one advisory lock and both timeouts")
        },
      ),
      it("hands back what the run gave", fn() {
        use config <- with_test_database()
        // Act
        let run = postgres(config).with_locked_connection(settings(), empty_run)

        // Assert
        run
        |> should
        |> be_ok()
        |> be_equal(Ok(Report(ran: [], down_lock: None)))
        |> or_fail_with("Expected the empty report of the run")
      }),
      it("releases the migration lock after the run", fn() {
        use config <- with_test_database()
        // Arrange
        let _run =
          postgres(config).with_locked_connection(settings(), empty_run)

        // Act
        let locks = advisory_lock_count(config)

        // Assert
        locks
        |> should
        |> be_equal(0)
        |> or_fail_with("Expected no advisory lock after the run")
      }),
      it(
        "lets the next run take the lock at once after a run lost its connection",
        fn() {
          use config <- with_test_database()
          // Arrange
          let _first =
            postgres(config).with_locked_connection(
              settings(),
              cut_own_connection,
            )
          let quick = settings() |> set_lock_timeout_milliseconds(100)

          // Act
          let second = postgres(config).with_locked_connection(quick, empty_run)

          // Assert
          second
          |> should
          |> be_ok()
          |> be_equal(Ok(Report(ran: [], down_lock: None)))
          |> or_fail_with("Expected the second run to get the lock at once")
        },
      ),
      it("leaves no lock on the server after a run lost its connection", fn() {
        use config <- with_test_database()
        // Arrange
        let _run =
          postgres(config).with_locked_connection(
            settings(),
            cut_own_connection,
          )

        // Act
        let locks = advisory_lock_count(config)

        // Assert
        locks
        |> should
        |> be_equal(0)
        |> or_fail_with("Expected no advisory lock after the lost connection")
      }),
    ]),
    group("when the run cannot start", [
      it("refuses a config that is not valid before it connects", fn() {
        // Act
        let run =
          postgres(out_of_range_port_config()).with_locked_connection(
            settings(),
            empty_run,
          )

        // Assert
        run
        |> should
        |> be_error()
        |> be_config_invalid()
        |> extract_sql_state()
        |> be_none()
        |> or_fail_with("Expected a config that is not valid")
      }),
      it("says so when it cannot connect", fn() {
        // Act
        let run =
          postgres(closed_port_config()).with_locked_connection(
            settings(),
            empty_run,
          )

        // Assert
        run
        |> should
        |> be_error()
        |> be_connect_failed()
        |> extract_sql_state()
        |> be_none()
        |> or_fail_with("Expected a failed connection")
      }),
      it("gives up when another run holds the lock past the lock timeout", fn() {
        use config <- with_test_database()
        // Arrange
        let second =
          SecondRun(
            config: config,
            settings: settings() |> set_lock_timeout_milliseconds(200),
          )
        let results = new_subject()

        // Act
        let _first =
          postgres(config).with_locked_connection(settings(), send_second_run(
            second,
            results,
            _,
          ))

        // Assert
        receive(results, 10_000)
        |> should
        |> be_ok()
        |> be_error()
        |> be_lock_timed_out()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("55P03")
        |> or_fail_with("Expected the lock timeout to end the wait")
      }),
      it("gives up when the statement timeout ends the wait for the lock", fn() {
        use config <- with_test_database()
        // Arrange
        let second =
          SecondRun(
            config: config,
            settings: settings()
              |> set_lock_timeout_milliseconds(0)
              |> set_statement_timeout_milliseconds(200),
          )
        let results = new_subject()

        // Act
        let _first =
          postgres(config).with_locked_connection(settings(), send_second_run(
            second,
            results,
            _,
          ))

        // Assert
        receive(results, 10_000)
        |> should
        |> be_ok()
        |> be_error()
        |> be_lock_timed_out()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("57014")
        |> or_fail_with("Expected the statement timeout to end the wait")
      }),
      it(
        "gives up when the query timeout of the config ends the wait for the lock",
        fn() {
          use config <- with_test_database()
          // Arrange
          let second =
            SecondRun(
              config: config
                |> set_query_timeout(TimeoutAfter(milliseconds: 200)),
              settings: settings(),
            )
          let results = new_subject()

          // Act
          let _first =
            postgres(config).with_locked_connection(settings(), send_second_run(
              second,
              results,
              _,
            ))

          // Assert
          receive(results, 10_000)
          |> should
          |> be_ok()
          |> be_error()
          |> be_lock_timed_out()
          |> extract_sql_state()
          |> be_none()
          |> or_fail_with("Expected the client timeout to end the wait")
        },
      ),
      it(
        "says the connection failed when it is lost while it waits for the lock",
        fn() {
          use config <- with_test_database()
          // Arrange
          let second = SecondRun(config: config, settings: settings())
          let results = new_subject()

          // Act
          let _first =
            postgres(config).with_locked_connection(
              settings(),
              send_lost_second_run(second, results, _),
            )

          // Assert
          receive(results, 10_000)
          |> should
          |> be_ok()
          |> be_error()
          |> be_connect_failed()
          |> extract_sql_state()
          |> be_some()
          |> be_equal("57P01")
          |> or_fail_with("Expected a lost connection")
        },
      ),
    ]),
  ])
}
