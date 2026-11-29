//// An empty folder in `build`, for a test that writes migration files.

/// Makes the folder `build/fixtures/{name}` with nothing in it, and gives
/// its path.
pub fn empty_build_folder(name: String) -> String {
  make_empty_folder("build/fixtures/" <> name)
}

@external(erlang, "dream_migrate_fixture_ffi", "make_empty_folder")
fn make_empty_folder(folder: String) -> String
