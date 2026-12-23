# Constraint Matrix Analysis

## What Each Package Requires

This table shows the version constraints each package places on shared dependencies.

| Package (version)             | dream_errors | gleam_crypto | gleam_json | gleam_stdlib | gleam_time | dream_config | dream_quality | dream_snippets | dream_standards | dream_test | gleam_erlang |
|-------------------------------|--------------|--------------|------------|--------------|------------|--------------|---------------|----------------|-----------------|------------|--------------|
| dream_errors (2.0.0)          | -            | -            | -          | >= 1.0.0     | -          | -            | -             | -              | -               | -          | -            |
| gleam_crypto (1.6.0)          | -            | -            | -          | >= 1.0.0     | -          | -            | -             | -              | -               | -          | -            |
| gleam_json (3.1.0)            | -            | -            | -          | >= 0.51.0    | -          | -            | -             | -              | -               | -          | -            |
| gleam_stdlib (1.2.0)          | -            | -            | -          | -            | -          | -            | -             | -              | -               | -          | -            |
| gleam_time (1.11.0)           | -            | -            | -          | >= 0.44.0    | -          | -            | -             | -              | -               | -          | -            |
| dream_config (2.0.0) [dev]    | -            | -            | -          | >= 1.0.0     | -          | -            | -             | -              | -               | -          | -            |
| dream_quality (1.0.0) [dev]   | >= 2.0.0     | -            | >= 3.0.0   | >= 1.0.0     | -          | -            | -             | -              | -               | -          | -            |
| dream_snippets (1.0.0) [dev]  | -            | -            | -          | >= 1.0.0     | -          | -            | -             | -              | -               | -          | -            |
| dream_standards (1.0.0) [dev] | -            | -            | -          | >= 1.0.0     | -          | -            | >= 1.0.0      | -              | -               | -          | -            |
| dream_test (3.1.0) [dev]      | -            | -            | >= 3.0.2   | >= 0.60.0    | -          | -            | -             | -              | -               | -          | >= 1.0.0     |
| gleam_erlang (1.3.0) [dev]    | -            | -            | -          | >= 0.53.0    | -          | -            | -             | -              | -               | -          | -            |

## Bottleneck Analysis

These packages are forcing the highest minimum versions:

- **dream_errors**: Minimum >= 2.0.0 (forced by: dream_quality)
- **gleam_json**: Minimum >= 3.0.2 (forced by: dream_test)
- **gleam_stdlib**: Minimum >= 1.0.0 (forced by: dream_errors, gleam_crypto, dream_config, dream_quality, dream_snippets, dream_standards)
- **dream_quality**: Minimum >= 1.0.0 (forced by: dream_standards)
- **gleam_erlang**: Minimum >= 1.0.0 (forced by: dream_test)



## Interpretation

- If you want to support older versions of a dependency, you need to also
  support older versions of the packages that force it higher.
- Packages marked with `-` don't have a direct dependency on that column's package.
- Packages marked with `[dev]` are dev-dependencies.