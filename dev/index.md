# schemate ![](reference/figures/schemate.svg)

> A small, [checkmate](https://mllg.github.io/checkmate/)-first schema
> DSL for R data.

[![CRAN_Status_Badge](https://www.r-pkg.org/badges/version/schemate)](https://cran.r-project.org/package=schemate)
[![CRAN RStudio mirror
downloads](https://cranlogs.r-pkg.org/badges/schemate)](https://CRAN.R-project.org/package=schemate)

`schemate` provides a small,
[checkmate](https://mllg.github.io/checkmate/)-first schema DSL for R
data. It can infer schemas from example objects, edit schema documents,
save them as JSON, read them back, and validate new inputs against the
schema.

During validation, check nodes map to `checkmate::check_*()` rules (for
example, `"check": { "kind": "string", "min.chars": 1 }` validates a
value with `checkmate::check_string(x, min.chars = 1)` at the matched
input path). As a Draft 2020-12 compatibility refinement, `int` and
`integerish` are evaluated by `schemate`’s exact whole-number validator
so they support finite real mathematical integers beyond R’s 32-bit
`integer` limit (exact IEEE-754 integers up to `±(2^53 - 1)` when stored
as `double`) with `tol = 0` by default unless a positive `tol` is
supplied explicitly; use `kind = "integer"` when strict 32-bit R
`integer` storage mode is required.

The package is meant for package authors and pipeline authors who want a
compact R-native schema format without taking on external JavaScript
validator dependencies. It is a good fit for structural contracts around
R objects, nested lists, JSON-like payloads, or package-facing inputs,
and it also supports bidirectional [JSON Schema (Draft
2020-12)](https://json-schema.org/) import and export
([`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md),
[`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md),
and `format` support in
[`schema_read()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
/
[`schema_write()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md))
for its `checkmate`-equivalent subset with zero extra runtime
dependencies. If you need full Draft 2020-12 validation (such as
`if`/`then`/`else` or `unevaluatedProperties`) or tabular data-quality
reporting, use a tool built for that domain.

A typical workflow is:

1.  infer a conservative schema with
    [`schema_infer()`](https://hongyuanjia.github.io/schemate/dev/reference/schema_infer.md);
2.  edit it with `schema_*()` authoring verbs;
3.  save it with
    [`schema_write()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md);
4.  read it back with
    [`schema_read()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md);
5.  validate inputs with
    [`schema_validate()`](https://hongyuanjia.github.io/schemate/dev/reference/schema_validate.md).

## Installation

``` r

install.packages("schemate")
```

### Development Version

To get a bug fix or to use a feature from the development version, you
can install the development version of schemate from GitHub.

``` r

# install.packages("pak")
pak::pak("hongyuanjia/schemate")
```

## Quick Start

The core public API uses a `schema_` prefix and works well in pipelines.
Start from an example object and infer a conservative schema. Schema
objects print as the compact JSON-style DSL that can be reviewed or
stored.

``` r

library(schemate)

person <- list(id = 1L, name = "Ada")
person_schema <- schema_infer(person, keys = "named")
person_schema
```

``` R
## {
##   "check": {
##     "kind": "list"
##   },
##   "keys": {
##     "type": "named"
##   },
##   "fields": {
##     "id": {
##       "check": {
##         "kind": "int"
##       }
##     },
##     "name": {
##       "check": {
##         "kind": "string"
##       }
##     }
##   }
## }
```

For larger payloads, compact the inferred schema into something easier
to edit and review.

``` r

payload <- list(
    items = list(
        list(id = 1L, name = "alpha", label = "Alpha", slug = "alpha"),
        list(id = 2L, name = "beta", label = "Beta", slug = "beta")
    )
)

schema <- payload |>
    schema_infer(keys = "named", arrays = "rest") |>
    schema_compact() |>
    schema_set_desc("$items", "Repository-like result items")
schema
```

``` R
## {
##   "check": {
##     "kind": "list"
##   },
##   "keys": {
##     "type": "named"
##   },
##   "fields": {
##     "items": {
##       "description": "Repository-like result items",
##       "check": {
##         "kind": "list"
##       },
##       "keys": {
##         "type": "unnamed"
##       },
##       "rest": {
##         "check": {
##           "kind": "list"
##         },
##         "keys": {
##           "type": "named"
##         },
##         "fields": {
##           "id": {
##             "check": {
##               "kind": "int"
##             }
##           }
##         },
##         "groups": [
##           {
##             "names": ["name", "label", "slug"],
##             "check": {
##               "kind": "string"
##             }
##           }
##         ]
##       }
##     }
##   }
## }
```

``` r

schema |>
    schema_validate(payload, mode = "test")
```

``` R
## [1] TRUE
```

[`schema_validate()`](https://hongyuanjia.github.io/schemate/dev/reference/schema_validate.md)
defaults to assert mode: invalid input raises an error and valid input
is returned invisibly. Other modes are available when you need a message
or a boolean result.

``` r

bad_payload <- payload
bad_payload$items[[1L]]$id <- "bad"

schema |>
    schema_validate(bad_payload, mode = "check", name = "payload")
```

``` R
## [1] "payload$items[[1]]$id: Must be of type 'single integerish value', not 'character'"
```

``` r

schema |>
    schema_validate(bad_payload, mode = "test", name = "payload")
```

``` R
## [1] FALSE
```

When validating many payloads against the same schema, flatten once and
reuse the flattened schema.

``` r

flat <- schema_flatten(schema)
schema_validate(flat, payload, mode = "test")
```

``` R
## [1] TRUE
```

For a data frame example, see the [Get started
article](https://hongyuanjia.github.io/schemate/articles/schemate.html).

## JSON Workflow

Schemas are stored as a compact JSON DSL. The DSL is not JSON Schema; it
is a thin representation of checkmate checks, field schemas, local
definitions, and combinators. See the [Schema DSL
article](https://hongyuanjia.github.io/schemate/articles/schema-dsl.html)
for the complete format reference.
[`schema_read()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
and
[`schema_write()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
require the suggested package
[jsonlite](https://github.com/jeroen/jsonlite).

``` r

path <- tempfile(fileext = ".json")
schema_write(schema, path)

restored <- schema_read(path)

restored |>
    schema_validate(payload, mode = "test")
```

``` R
## [1] TRUE
```

You can also write the compact JSON DSL directly when a schema is easier
to review as data:

``` r

json_schema <- schema_read('{
  "check": { "kind": "list" },
  "keys": { "type": "named" },
  "fields": {
    "id": { "check": { "kind": "int", "lower": 1 } }
  },
  "rest": { "check": { "kind": "string" } }
}')

good <- list(id = 1L, label = "alpha")
bad <- list(id = 1L, label = 2L)

schema_validate(json_schema, good, mode = "test", name = "payload")
```

``` R
## [1] TRUE
```

``` r

schema_validate(json_schema, bad, mode = "check", name = "payload")
```

``` R
## [1] "payload$label: Must be of type 'string', not 'integer'"
```

Example schema files are installed under `inst/extdata`:

``` r

system.file("extdata", "person-schema.json", package = "schemate")
```

## JSON Schema (Draft 2020-12)

`schemate` can also read and write [JSON Schema (Draft
2020-12)](https://json-schema.org/) documents directly with
[`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md),
[`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md),
[`schema_read()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md),
and
[`schema_write()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
without adding any runtime dependencies beyond `checkmate` and `S7`
(plus optional `jsonlite` for JSON text/file IO).

`schemate` does **not** aim to support arbitrary JSON Schema documents
or act as a fully JSON Schema-compliant validator; its primary goal is
bidirectional export and re-import of `schemate`’s own DSL as Draft
2020-12 JSON Schema (unsupported keywords error loudly — use
[`jsonvalidate`](https://docs.ropensci.org/jsonvalidate/) when full JSON
Schema compliance is required).

[`schema_read()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
auto-detects Draft 2020-12 schemas by default (`format = "auto"`), and
`schema_write(..., format = "json_schema")` exports any `SchemaDoc`,
`SchemaFlat`, or `SchemaNode`:

``` r

js_schema <- schema_read('{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["id"],
  "properties": {
    "id": { "type": "integer", "minimum": 1 },
    "tags": { "type": "array", "items": { "type": "string" }, "uniqueItems": true }
  },
  "additionalProperties": false
}')
js_schema
```

``` R
## {
##   "check": {
##     "kind": "list"
##   },
##   "keys": {
##     "type": "named",
##     "must.include": "id",
##     "subset.of": ["id", "tags"]
##   },
##   "fields": {
##     "id": {
##       "check": {
##         "kind": "int",
##         "lower": 1
##       }
##     },
##     "tags": {
##       "check": {
##         "kind": "character",
##         "any.missing": false,
##         "unique": true
##       }
##     }
##   }
## }
```

``` r

schema_validate(js_schema, list(id = 1L, tags = c("r", "schema")), mode = "test")
```

``` R
## [1] TRUE
```

``` r

schema_validate(js_schema, list(id = 1L, extra = TRUE), mode = "check", name = "payload")
```

``` R
## [1] "payload: Names must be a subset of {'id','tags'}, but has additional elements {'extra'}"
```

``` r

js_path <- tempfile(fileext = ".json")
schema_write(js_schema, js_path, format = "json_schema")
schema_validate(schema_read(js_path), list(id = 1L, tags = c("r", "schema")), mode = "test")
```

``` R
## [1] TRUE
```

See the [JSON Schema (Draft 2020-12)
article](https://hongyuanjia.github.io/schemate/articles/json-schema.html)
for array representations (`representation = "r"` vs `"json"`), lossless
round-tripping (`extensions = TRUE` vs `FALSE`), keyword mapping, and
strict validation rules.

## Validation Modes

[`schema_validate()`](https://hongyuanjia.github.io/schemate/dev/reference/schema_validate.md)
supports four modes:

| Mode     | Return value on success           | Return value on failure    |
|----------|-----------------------------------|----------------------------|
| `assert` | invisibly returns the input       | throws an error            |
| `check`  | `TRUE`                            | diagnostic string          |
| `test`   | `TRUE`                            | `FALSE`                    |
| `expect` | testthat-style expectation object | expectation failure object |

Use `assert` inside application code, `check` when displaying
diagnostics, `test` for control flow, and `expect` in tests.

## Standalone Use

`schemate` also publishes a generated standalone bundle for packages
that want the schema features without depending on `schemate` at
runtime.

``` r

usethis::use_standalone("hongyuanjia/schemate", "schema", ref = "standalone")
```

The imported file contains the core schema lifecycle: inference, edit
helpers, JSON and JSON Schema (Draft 2020-12) IO, flattening, and
validation. The target package still needs to declare the standalone
imports: `checkmate` and `S7` for core schema work, and `jsonlite` in
`Suggests` or `Imports` if it calls
[`schema_read()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
or
[`schema_write()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md).
See the [Standalone Use
article](https://hongyuanjia.github.io/schemate/articles/standalone.html)
for details.

## Relation to Other Tools

`schemate` is closest in spirit to checkmate: schemas ultimately
validate R objects by calling checkmate checks. It adds a schema
lifecycle around those checks: infer, edit, serialize, read, and
validate.

[`pointblank`](https://rstudio.github.io/pointblank/) is a better fit
for tabular data quality workflows, reporting, and column-oriented
validation plans. `schemate` is deliberately narrower and more
structural: it describes R values, R object names, nested lists,
JSON-like payloads, and package-facing input contracts. While `schemate`
supports bidirectional [JSON Schema (Draft
2020-12)](https://json-schema.org/) import and export for its
`checkmate`-equivalent subset with zero extra runtime dependencies, it
is not a full JSON Schema engine; use
[`jsonvalidate`](https://docs.ropensci.org/jsonvalidate/) when you need
the complete Draft 2020-12 vocabulary (such as `if`/`then`/`else`,
`unevaluatedProperties`, `format`, or remote `$ref`).

The R validation ecosystem is broad:

- [`validate`](https://cran.r-project.org/package=validate) captures
  data validation rules that can be documented, stored, and applied to
  data sets.
- [`assertr`](https://docs.ropensci.org/assertr/) is designed for
  assertive data checks inside analysis pipelines.
- [`data.validator`](https://appsilon.github.io/data.validator/) focuses
  on dataset validation with reporting.
- [`vetr`](https://cran.r-project.org/package=vetr) provides
  template-based structural checks for R objects.
- [`testthat`](https://testthat.r-lib.org/) is the right home for
  unit-test expectations; `schema_validate(..., mode = "expect")` is
  intended to fit into that style.

## License

The project is released under the terms of MIT License.
