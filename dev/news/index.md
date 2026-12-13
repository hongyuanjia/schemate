# Changelog

## schemate (development version)

### New

- Add bidirectional JSON Schema (Draft 2020-12) import and export via
  [`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md)
  and
  [`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md).
- Extend
  [`schema_read()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
  and
  [`schema_write()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
  with `format` support (`"auto"` / `"schemate"` / `"json_schema"`) for
  reading and writing both schemate DSL JSON and JSON Schema (Draft
  2020-12).

### Improvements

1.  Improve validation diagnostics for `all`, `any`, `one`, and `not`
    combinators, [\#2](https://github.com/hongyuanjia/schemate/pull/2).
2.  Match S7 base classes in checkmate rules.
3.  Validate `int` and `integerish` rules as exact finite real
    mathematical integers (`is.numeric(x)`) by default (`tol = 0`),
    supporting \>32-bit integers (exact IEEE-754 integers up to
    `±(2^53 - 1)`) for Draft 2020-12 JSON Schema `"integer"`
    compatibility while honoring explicit positive `tol` values,
    rejecting complex inputs (including zero-imaginary complex values
    such as `3+0i`), bit-packed `integer64`, and non-numeric S3 objects
    (`Date`, `POSIXt`, `difftime`), and preserving full double precision
    (`digits = I(17)`) in
    [`schema_write()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md),
    [\#6](https://github.com/hongyuanjia/schemate/pull/6).

## schemate 0.1.1

### Improvements

- Add public
  [`schema_flatten()`](https://hongyuanjia.github.io/schemate/dev/reference/schema_flatten.md)
  for preparing reusable flat schemas before repeated validation.
- Preserve grouped field bindings when predicate-based batch edits
  rewrite every grouped field to structurally equivalent targets.
- Cache fixed
  [`schema_replace_where()`](https://hongyuanjia.github.io/schemate/dev/reference/schema_modify_where.md)
  replacements, including cached flat replacements for `SchemaFlat`
  inputs.
- Cache internal `checkmate` checker lookups.
- Use S7 double dispatch for compact structural comparisons.

## schemate 0.1.0

CRAN release: 2026-06-12

### New

- Added the initial `schema_` API for schema inference, JSON IO,
  editing, flattening, printing, and validation.
- Added a generated standalone distribution workflow on the `standalone`
  branch.
- Added package documentation, vignettes, pkgdown grouping, and example
  schema fixtures.
