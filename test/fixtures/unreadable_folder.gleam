//// A migration folder with a file that cannot be read. Git cannot keep a
//// file without read permission, so the test run makes it in `build`.

/// Makes the folder, and gives its path.
pub fn unreadable_folder() -> String {
  make_unreadable_file("build/fixtures/unreadable")
}

@external(erlang, "dream_migrate_fixture_ffi", "make_unreadable_file")
fn make_unreadable_file(folder: String) -> String
