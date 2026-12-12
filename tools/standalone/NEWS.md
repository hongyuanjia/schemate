# Standalone Changelog

## 2026-12-12
- Support >32-bit finite real mathematical integers (`is.numeric(x)`, exact
  IEEE-754 integers up to `±(2^53 - 1)`) with exact whole-number semantics
  (`tol = 0` by default, honoring explicit positive `tol`, and rejecting
  complex values, bit-packed `integer64`, and non-numeric S3 objects such as
  `Date`, `POSIXt`, and `difftime`) in `int` and `integerish` validation and
  Draft 2020-12 JSON Schema `"integer"` import/validation.
- Use exact whole-number detection (`x == trunc(x)`) in JSON Schema scalar and
  integer-keyword parsing, and preserve full IEEE-754 double precision
  (`digits = I(17)`) in `schema_write()`.

## 2026-12-11
- Unify `checkmate` argument normalization helpers in `schema-utils.R` and
  derive JSON Schema detection keys from `SCHEMA_SPEC_KEYWORDS`.
- Verify export-pruned standalone import + validation in
  `tools/standalone/test-local.R` and support `--base <ref>` in
  `tools/standalone/check-news.R`.

## 2026-12-08
- Add bidirectional JSON Schema (Draft 2020-12) import and export via
  `from_json_schema()` and `to_json_schema()`.
- Extend `schema_read()` and `schema_write()` with `format` support for
  schemate DSL JSON and JSON Schema (Draft 2020-12).

## 2026-06-14
- Add file-level copyright and SPDX license metadata to the generated bundle.
- Improve validation diagnostics for `all`, `any`, `one`, and `not`
  combinators.

## 2026-06-13
- Match S7 base classes in checkmate rules.

## 2026-06-06
- Rename missing-target controls from `error_if_missing` to
  `missing = "error"` / `missing = "ignore"` across schema deletion and
  predicate-based batch edit helpers.
- Add public `schema_flatten()` for reusing flattened schemas across repeated
  validation calls.
- Speed up exact field validation for wide schemas and reduce key-copying
  overhead while compacting grouped fields.
- Speed up schema compaction's structural equality checks by comparing S7 slots
  directly and normalizing `keys` rules consistently with `check_names()`.
- Reduce intermediate S7 object construction while compiling grouped fields and
  compacting container field groups.
- Preserve grouped field bindings when predicate-based batch edits rewrite every
  grouped field to structurally equivalent targets.
- Cache fixed `schema_replace_where()` replacements, including cached flat
  replacements for `SchemaFlat` inputs.
- Run standalone local verification against a temporary copy of the full package
  test suite, then remove the copied tests.
- Use S7 double dispatch for compact structural comparisons.

## 2026-06-05
- Treat `fields`, `patterns`, and `positions` as optional child validators
  during schema validation; use `keys` and `check` rules for required keys and
  length constraints.

## 2026-06-04
- Add schema path query and batch edit helpers: `schema_paths()`,
  `schema_find()`, `schema_modify_where()`, `schema_replace_where()`,
  `schema_where_path()`, and `schema_where_check()`.
- Cleanup roxygen2 documentation comments when bundling.
- Share standalone DESCRIPTION generation logic between generation and local
  tests, while preserving the source package DESCRIPTION.

## 2026-06-03

- Initial standalone schema bundle for `schemate`.
- Includes schema inference, schema editing, JSON reading/writing, and schema
  validation in a single `standalone-schema.R` file.
- Rename non-exported functions with consistent prefixes.
- Add `patterns` and `rest` schema support, including `schema_set_rest()` and
  `schema_del_rest()`.
- Add `positions` schema support for unnamed list prefix validation, including
  `schema_add_position()` and `schema_del_position()`.
- Add `schema_infer(arrays = "rest")` and `schema_compact()` for compacting
  inferred JSON array schemas.
- Allow logical field edit paths to traverse grouped schema fields.
- Allow `groups` entries to contain complete schema nodes for JSON round-trips.
- Treat `jsonlite` as optional; JSON IO requires it at runtime, while printing
  has a base R fallback.
- Refactor schema compaction internals to use S7 dispatch.
- Remove the unimplemented `defs` argument from `schema_compact()`.
- Expand package documentation and examples for nested objects, data frames,
  rest schemas, positions, and validation diagnostics.
- Narrow the standalone changelog pre-commit reminder to source and standalone
  tooling changes.
