# Import a JSON Schema (Draft 2020-12) document

`from_json_schema()` converts a parsed JSON Schema (Draft 2020-12) R
list into a `SchemaDoc`. It accepts both lists parsed with
`jsonlite::fromJSON(..., simplifyVector = FALSE)` and hand-authored R
lists.

## Usage

``` r
from_json_schema(
  x,
  representation = c("r", "json"),
  extensions = TRUE,
  path = NULL
)
```

## Arguments

- x:

  A parsed JSON Schema R list.

- representation:

  How JSON arrays are mapped into `schemate` checks: `"r"` (default)
  maps homogeneous scalar arrays to R atomic vector checks (`character`,
  `numeric`, `integerish`, `logical`, `subset`) and complex or tuple
  arrays to unnamed `list` containers; `"json"` maps all JSON arrays to
  unnamed `list` containers.

- extensions:

  Whether to honor `x-schemate` extension metadata when present (`TRUE`,
  default) for lossless round-tripping, or ignore `x-schemate` and
  import pure Draft 2020-12 semantics only (`FALSE`).

- path:

  Optional source path stored as runtime metadata on the returned
  `SchemaDoc`.

## Value

A `SchemaDoc`.

## Details

JSON Schema `"integer"` nodes map to `int` (scalars) and `integerish`
(homogeneous atomic arrays under `representation = "r"`), validating
finite exact mathematical integers without a 32-bit limit (exact
IEEE-754 integers up to `+/-(2^53 - 1)` in R `double`).

Unsupported Draft 2020-12 keywords (such as `format`,
`if`/`then`/`else`, `dependentRequired`, `unevaluatedProperties`,
`contains`, `propertyNames`, `multipleOf`, `exclusiveMinimum`,
`exclusiveMaximum`, remote `$ref`, or boolean schemas at node positions)
raise an error rather than being silently ignored. Pure documentation
annotations (`title`, `$id`, `$comment`, `default`, `examples`,
`deprecated`, `readOnly`, `writeOnly`) are accepted and ignored during
validation, while `description` maps to node `desc`.

## Examples

``` r
js <- list(
    `$schema` = "https://json-schema.org/draft/2020-12/schema",
    type = "object",
    required = c("id"),
    properties = list(
        id = list(type = "integer", minimum = 1L),
        tags = list(type = "array", items = list(type = "string"))
    ),
    additionalProperties = FALSE
)

doc <- from_json_schema(js)
schema_validate(doc, list(id = 1L, tags = c("a", "b")), mode = "test")
#> [1] TRUE
```
