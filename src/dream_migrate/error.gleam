//// The errors of Dream Migrate.

/// What is wrong with a migration file, or with the folder that holds it.
pub type Reason {
  /// The file has no `--- migration:up` line before its first SQL. `line`
  /// is the first line with text, or the last line of a file with no text.
  MissingUpMarker(line: Int)
  /// A line starts with `--- migration:` but is not a marker that Dream
  /// Migrate knows.
  UnknownMarker(line: Int, marker: String)
  /// A known marker is in the wrong place, for example a second
  /// `--- migration:up` line.
  MarkerOutOfPlace(line: Int, marker: String)
  /// The up section has no SQL. `line` is the line of its marker.
  EmptyUpSection(line: Int)
  /// The down section has no SQL. `line` is the line of its marker.
  EmptyDownSection(line: Int)
  /// The file ends before its `--- migration:end` line. `line` is the last
  /// line of the file.
  MissingEndMarker(line: Int)
  /// The file has text after its `--- migration:end` line.
  TextAfterEndMarker(line: Int)
}
