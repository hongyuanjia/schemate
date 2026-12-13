# JSON Schema (Draft 2020-12)

`schemate` uses `SchemaDoc` as a single intermediate representation for
both its compact `checkmate`-first DSL and [JSON Schema (Draft
2020-12)](https://json-schema.org/). You can import Draft 2020-12
schemas with
[`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md),
export `SchemaDoc`, `SchemaFlat`, or `SchemaNode` objects with
[`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md),
and read or write JSON files with
[`schema_read()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
and
[`schema_write()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md).

The primary goal is bidirectional export and re-import of `schemate`’s
own DSL as Draft 2020-12 JSON Schema — `schemate` does **not** aim to
support arbitrary JSON Schema documents or serve as a general-purpose,
fully compliant JSON Schema validator. Validation compiles through
`SchemaFlat` to `checkmate::check_*()` rules (with `int` and
`integerish` evaluated by `schemate`’s exact \>32-bit whole-number
validator), with zero extra runtime dependencies beyond `checkmate` and
`S7` (plus the suggested package `jsonlite` when reading or writing JSON
text/files).

## Reading And Validating JSON Schema

[`schema_read()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
defaults to `format = "auto"`: it inspects top-level keywords (and
nested `$defs`/`not` when only shared keys are present) to detect
whether a document is Draft 2020-12 JSON Schema or the compact
`schemate` DSL, and errors loudly if both vocabularies are mixed. You
can also pass `format = "json_schema"` explicitly, or call
[`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md)
directly on an R list.

``` r

schema <- schema_read('{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "title": "Run Configuration",
  "description": "Configuration payload for a simulation run.",
  "$defs": {
    "non_empty_id": {
      "type": "string",
      "minLength": 1,
      "pattern": "^[a-z0-9_-]+$"
    }
  },
  "type": "object",
  "required": ["run_id", "sites"],
  "properties": {
    "run_id": { "$ref": "#/$defs/non_empty_id" },
    "mode": { "type": ["string", "null"], "enum": ["fast", "full", null] },
    "tags": {
      "type": "array",
      "items": { "type": "string", "minLength": 1 },
      "uniqueItems": true
    },
    "sites": {
      "type": "array",
      "minItems": 1,
      "items": {
        "type": "object",
        "required": ["id", "lat", "lon"],
        "properties": {
          "id": { "$ref": "#/$defs/non_empty_id" },
          "lat": { "type": "number", "minimum": -90, "maximum": 90 },
          "lon": { "type": "number", "minimum": -180, "maximum": 180 }
        },
        "additionalProperties": false
      }
    }
  },
  "additionalProperties": false
}')

flat <- schema_flatten(schema)

good <- list(
    run_id = "run_01",
    mode = "fast",
    tags = c("baseline", "qc"),
    sites = list(
        list(id = "site_a", lat = 29.56, lon = 106.55)
    )
)

schema_validate(flat, good, mode = "test", name = "config")
#> [1] TRUE

bad <- good
bad$sites[[1L]]$lat <- 120
schema_validate(flat, bad, mode = "check", name = "config")
#> [1] "config$sites[[1]]$lat: Element 1 is not <= 90"
```

Because
[`schema_read()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md)
parses JSON Schema with `simplifyVector = FALSE`, mixed scalar `enum`
lists such as `["auto", 1, true, null]` preserve their distinct JSON
types instead of being coerced to character.

## Exporting To Draft 2020-12

[`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md)
converts any `SchemaDoc`, `SchemaFlat`, or `SchemaNode` into a Draft
2020-12 R list ready for
`jsonlite::toJSON(..., auto_unbox = TRUE, null = "null")` or
`schema_write(..., format = "json_schema")`. All JSON-array keywords
(`required`, `enum`, multi-type `type`, `allOf`, `anyOf`, `oneOf`,
`prefixItems`) are emitted as unnamed lists so single-element arrays are
never unboxed to scalars.

``` r

js <- to_json_schema(
    schema,
    id = "https://example.org/schemas/run-config.json",
    title = "Run Configuration"
)

cat(jsonlite::toJSON(js, pretty = TRUE, auto_unbox = TRUE, null = "null"))
#> {
#>   "$schema": "https://json-schema.org/draft/2020-12/schema",
#>   "$id": "https://example.org/schemas/run-config.json",
#>   "title": "Run Configuration",
#>   "description": "Configuration payload for a simulation run.",
#>   "$defs": {
#>     "non_empty_id": {
#>       "type": "string",
#>       "minLength": 1,
#>       "pattern": "^[a-z0-9_-]+$"
#>     }
#>   },
#>   "type": "object",
#>   "required": [
#>     "run_id",
#>     "sites"
#>   ],
#>   "properties": {
#>     "run_id": {
#>       "$ref": "#/$defs/non_empty_id"
#>     },
#>     "mode": {
#>       "type": [
#>         "string",
#>         "null"
#>       ],
#>       "enum": [
#>         "fast",
#>         "full",
#>         null
#>       ]
#>     },
#>     "tags": {
#>       "type": "array",
#>       "uniqueItems": true,
#>       "items": {
#>         "type": "string",
#>         "minLength": 1
#>       }
#>     },
#>     "sites": {
#>       "type": "array",
#>       "minItems": 1,
#>       "items": {
#>         "type": "object",
#>         "required": [
#>           "id",
#>           "lat",
#>           "lon"
#>         ],
#>         "properties": {
#>           "id": {
#>             "$ref": "#/$defs/non_empty_id"
#>           },
#>           "lat": {
#>             "type": "number",
#>             "minimum": -90,
#>             "maximum": 90
#>           },
#>           "lon": {
#>             "type": "number",
#>             "minimum": -180,
#>             "maximum": 180
#>           }
#>         },
#>         "additionalProperties": false
#>       }
#>     }
#>   },
#>   "additionalProperties": false
#> }

path <- tempfile(fileext = ".json")
schema_write(schema, path, format = "json_schema", title = "Run Configuration")
restored <- schema_read(path)
schema_validate(restored, good, mode = "test")
#> [1] TRUE
```

Pass `schema = NULL` to
[`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md)
or `schema_write(..., format = "json_schema")` if you want to omit the
root `"$schema"` key.

## Array Representation: `"r"` vs `"json"`

Both
[`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md)
and
[`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md)
accept `representation = c("r", "json")`:

- `"r"` (default) matches idiomatic R objects and
  `jsonlite::fromJSON(..., simplifyVector = TRUE)`:
  - Homogeneous scalar arrays (`items` of `string`, `number`, `integer`,
    or `boolean`, or string `enum` without `prefixItems`) map to R
    atomic vector checks (`character`, `numeric`, `integerish`,
    `logical`, `subset`) with `any.missing = FALSE`.
  - Object arrays, nested arrays, combinator arrays, and tuple arrays
    (`prefixItems`, including closed tuples with `items: false`) map to
    unnamed `list` containers (`keys = list(type = "unnamed")`,
    `positions`, `rest`).
- `"json"` matches raw JSON ASTs parsed with
  `jsonlite::fromJSON(..., simplifyVector = FALSE)`:
  - Every JSON array maps to an unnamed `list` container, distinguishing
    a scalar `"a"` from a 1-element array `list("a")`.

``` r

arr_js <- list(
    type = "array",
    items = list(type = "string", minLength = 1L),
    minItems = 1L
)

r_doc <- from_json_schema(arr_js, representation = "r")
json_doc <- from_json_schema(arr_js, representation = "json")

schema_validate(r_doc, c("alpha", "beta"), mode = "test")
#> [1] TRUE
schema_validate(r_doc, list("alpha", "beta"), mode = "test")
#> [1] FALSE

schema_validate(json_doc, list("alpha", "beta"), mode = "test")
#> [1] TRUE
schema_validate(json_doc, c("alpha", "beta"), mode = "test")
#> [1] FALSE
```

Fixed-length tuples use `prefixItems` with `items: false`, which maps to
`positions` plus `max.len = length(prefixItems)` in both
representations:

``` r

tuple_doc <- from_json_schema(list(
    type = "array",
    prefixItems = list(
        list(type = "string"),
        list(type = "integer")
    ),
    items = FALSE
))

schema_validate(tuple_doc, list("x", 1L), mode = "test")
#> [1] TRUE
schema_validate(tuple_doc, list("x", 1L, "extra"), mode = "check", name = "tuple")
#> [1] "tuple: Must have length <= 2, but has length 3"
```

## Extensions And Round-Trip Fidelity

`schemate` supports two export/import modes via `extensions = TRUE`
(default) and `extensions = FALSE`:

- **Zero-noise rule (`extensions = TRUE`)**: when standard Draft 2020-12
  output already round-trips to an equivalent `SchemaNode`,
  [`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md)
  emits **no** `x-schemate` key at all.
- **On-demand `x-schemate` (`extensions = TRUE`)**: when a schema uses
  R-specific or finer-grained constructs (such as root `version`,
  `groups`, `count`, strict `integer`/`double` storage modes,
  `data_frame` / `data_table` / `tibble`, `factor`, `date`, `posixct`,
  bare `list`, `ignore.case = TRUE`, or `keys$identical.to`),
  [`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md)
  emits a standard Draft 2020-12 approximation alongside a minimal
  `x-schemate` payload so
  [`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md)
  restores the original `SchemaDoc` losslessly.
- **Strict standard mode (`extensions = FALSE`)**:
  - On export, `to_json_schema(..., extensions = FALSE)` forbids
    `x-schemate` and errors loudly with the node path whenever a node
    cannot be faithfully represented in pure Draft 2020-12: R-only kinds
    (`data_frame`, `data_table`, `tibble`, `factor`, `date`, `posixct`,
    `r6`, `function`, etc.), non-JSON `checkmate` arguments
    (`ignore.case = TRUE`, `fixed`, `sorted = TRUE`, `na.ok = TRUE`,
    `list(any.missing = FALSE)`, `keys$identical.to`,
    `keys$permutation.of`, `keys$disjunct.from`,
    `keys$type = "strict"`/`"unique"`, leaf `keys`), atomic vectors
    allowing `NA` (omitted or `any.missing = TRUE`), unbounded or
    single-bounded `number`/`numeric` without `finite = TRUE`, strict
    `integer`/`double` storage kinds, bare `list`, unnamed
    homogeneous-scalar `list` or non-string `subset` under
    `representation = "r"`, atomic vectors under
    `representation = "json"`, keyed containers with `keys = NULL`,
    named containers with `null.ok = TRUE` and non-NULL `keys`,
    `keys$subset.of` not matching declared `fields` (or combined with
    `patterns`/`rest`), `fields` overlapping `patterns`, empty / `NA` /
    non-finite `choices`, and contradictory length or character bounds
    (such as `len = 2, min.len = 3`). Semantically equivalent `groups`
    expansion and non-validating root `version` metadata are allowed
    cleanly.
  - On import, `from_json_schema(..., extensions = FALSE)` ignores any
    `x-schemate` metadata and compiles pure Draft 2020-12 semantics
    only.

``` r

r_only <- schema_doc(list(
    version = "1.0.0",
    check = list(kind = "list"),
    keys = list(type = "named", must.include = c("n", "a", "b")),
    fields = list(
        n = schema_check("count", positive = TRUE),
        tbl = list(
            check = list(kind = "data_frame", min.rows = 1L),
            fields = list(x = schema_check("double", any.missing = FALSE))
        )
    ),
    groups = list(
        schema_group(c("a", "b"), schema_check("string", min.chars = 1L))
    )
))

# Lossless round-trip with extensions = TRUE
js_lossless <- to_json_schema(r_only, extensions = TRUE)
restored_r <- from_json_schema(js_lossless, extensions = TRUE)
identical(as.list(r_only), as.list(restored_r))
#> [1] TRUE

# Pure Draft 2020-12 import ignores x-schemate
pure_import <- from_json_schema(js_lossless, extensions = FALSE)
is.null(pure_import@version)
#> [1] TRUE

# Strict pure export errors loudly on R-only data_frame / double
try(to_json_schema(r_only, extensions = FALSE))
#> Error : Cannot export schema to pure JSON Schema at '$$tbl':
#> - Container check kind `data_frame` is R-specific and cannot be exported when `extensions = FALSE`.
```

## Keyword Mapping And Strict Validation

`schemate` targets the bidirectional Draft 2020-12 subset that maps
cleanly to `checkmate` without synthetic wrappers:

| Draft 2020-12 keyword | `schemate` representation |
|----|----|
| `$defs`, `$ref` (`#/$defs/<name>`) | `SchemaDoc@defs`, `SchemaNodeRef` (with RFC 6901 `~0`/`~1` escaping) |
| `allOf`, `anyOf`, `oneOf`, `not` | `all`, `any`, `one`, `not` |
| `description` | node `@desc` |
| `type: "string"`, `minLength`, `maxLength`, `pattern` | `string` (`min.chars`, `max.chars`, `pattern`) |
| `type: "number"` / `"integer"`, `minimum`, `maximum` | `number` (`finite = TRUE` unless doubly bounded) / `int` (`lower`, `upper`; exact finite whole numbers, including \>32-bit values up to IEEE-754 safe integer `±(2^53 - 1)`) |
| `type: "boolean"`, `type: "null"`, [`{}`](https://rdrr.io/r/base/Paren.html) | `flag`, `null`, `vector(null.ok = TRUE)` |
| `type: ["<T>", "null"]` | `null.ok = TRUE` on scalar/atomic leaves, or `any(..., null)` on containers |
| `enum` (strings / nullable strings / mixed scalars), scalar `const` | `choice` / `true` / `false` / `null` / bounded `int` or `number` / `any` |
| `type: "object"`, `properties`, `patternProperties`, `required`, `additionalProperties`, `minProperties`, `maxProperties` | `list` with `fields`, `patterns`, `rest`, `keys` (`type = "named"`, `must.include`, `subset.of`), `min.len`, `max.len` |
| `type: "array"`, `items`, `prefixItems`, `minItems`, `maxItems`, `uniqueItems` | atomic vector (`"r"` scalar items) or unnamed `list` (`positions`, `rest`, `min.len`, `max.len`) |

Pure Draft 2020-12 documentation annotations (`title`, `$id`,
`$comment`, `default`, `examples`, `deprecated`, `readOnly`,
`writeOnly`) are accepted on import and ignored during validation.

To avoid silent semantic drift,
[`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md)
**errors loudly** with the schema path and offending keyword on
unsupported constructs:

- non-Draft-2020-12 `$schema` URIs;
- `format`, `if`/`then`/`else`,
  `dependentRequired`/`dependentSchemas`/`dependencies`,
  `unevaluatedProperties`/`unevaluatedItems`,
  `contains`/`minContains`/`maxContains`, `propertyNames`, `multipleOf`,
  `exclusiveMinimum`/`exclusiveMaximum`,
  `contentEncoding`/`contentMediaType`/`contentSchema`, and
  `$anchor`/`$dynamicRef`/`$dynamicAnchor`/`$vocabulary`;
- remote or non-`#/$defs/` `$ref` pointers and `$defs` keys containing
  `/`;
- boolean schemas (`true`/`false`) at node positions (except
  `additionalProperties: true/false` and `items: false` with
  `prefixItems`);
- non-scalar `const`/`enum` values and `uniqueItems: true` on non-atomic
  list arrays;
- `additionalProperties: false` combined with `patternProperties`, or
  `properties` keys that overlap a `patternProperties` regex;
- unknown keywords outside `x-schemate`.

If your workflow relies on full Draft 2020-12 evaluation (such as
conditional `if`/`then`/`else` or `unevaluatedProperties`), use
[`jsonvalidate`](https://docs.ropensci.org/jsonvalidate/).

## Practical Limitations And Caveats

Keep three R/JSON interoperability details in mind when validating R
objects against imported JSON Schemas:

1.  **Empty JSON objects [`{}`](https://rdrr.io/r/base/Paren.html) in
    R**: `type: "object"` compiles to `keys = list(type = "named")`. A
    plain R [`list()`](https://rdrr.io/r/base/list.html) is unnamed
    (`names(list())` is `NULL`) and fails `keys$type = "named"`;
    construct an empty named object with
    `stats::setNames(list(), character())` (matching what
    `jsonlite::fromJSON("{}")` returns).
2.  **Single-element arrays vs scalars in `"r"` mode**:
    `jsonlite::fromJSON(..., simplifyVector = TRUE)` parses both `["a"]`
    and `"a"` as `character(1)`. When single-element arrays must be
    distinguished from scalars, parse inputs with
    `simplifyVector = FALSE` and import the schema with
    `representation = "json"`.
3.  **Regular expression engines**: Draft 2020-12 specifies ECMA-262
    regular expressions, whereas `schemate` evaluates `pattern` and
    `patternProperties` using R’s regex engine
    ([`grepl()`](https://rdrr.io/r/base/grep.html) / `checkmate`).

## Standalone Bundle And Pruning

The generated standalone bundle (`R/standalone-schema.R`) includes both
[`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md)
and
[`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md).
Internally, JSON Schema support is split cleanly into two source
modules:

- `R/schema-json-schema.R`: shared constants/helpers and
  [`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md);
- `R/schema-json-schema-export.R`:
  [`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md)
  and export-only helpers.

Downstream packages that vendor the standalone bundle and only need to
read and validate Draft 2020-12 schemas can prune the
`schema-json-schema-export.R` section cleanly without affecting import
or validation.
