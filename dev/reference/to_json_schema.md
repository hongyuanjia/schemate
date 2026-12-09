# Export a schemate schema to JSON Schema (Draft 2020-12)

`to_json_schema()` converts a `SchemaDoc`, `SchemaFlat`, or `SchemaNode`
into a JSON Schema (Draft 2020-12) R list ready for serialization with
`jsonlite::toJSON(..., auto_unbox = TRUE, null = "null")` or
[`schema_write()`](https://hongyuanjia.github.io/schemate/dev/reference/schema-json.md).

## Usage

``` r
to_json_schema(
  x,
  representation = c("r", "json"),
  extensions = TRUE,
  id = NULL,
  title = NULL,
  schema = "https://json-schema.org/draft/2020-12/schema"
)
```

## Arguments

- x:

  A `SchemaDoc`, `SchemaFlat`, or `SchemaNode`.

- representation:

  How R atomic vector checks are exported: `"r"` (default) exports them
  as standard JSON Schema arrays (`type: "array"` with scalar `items`);
  `"json"` treats arrays as unnamed lists and either attaches
  `x-schemate` (`extensions = TRUE`) or errors (`extensions = FALSE`) on
  atomic vector checks.

- extensions:

  Whether to emit on-demand `x-schemate` metadata for lossless
  round-tripping (`TRUE`, default), or require strict pure Draft 2020-12
  output (`FALSE`).

- id:

  Optional `$id` URI string for the root JSON Schema document.

- title:

  Optional `title` string for the root JSON Schema document.

- schema:

  Optional `$schema` URI string. Defaults to
  `"https://json-schema.org/draft/2020-12/schema"`; pass `NULL` to omit
  `$schema`.

## Value

A named R list representing a Draft 2020-12 JSON Schema document.

## Details

All JSON-array fields (`required`, `enum`, multi-type `type`, `allOf`,
`anyOf`, `oneOf`, `prefixItems`, and `x-schemate` arrays) are returned
as unnamed lists so that `jsonlite::toJSON(..., auto_unbox = TRUE)`
never unboxes single-element arrays.

When `extensions = TRUE` (default), `x-schemate` extension metadata is
emitted only on nodes where pure Draft 2020-12 alone cannot losslessly
round-trip the `schemate` schema (zero-noise policy). When
`extensions = FALSE`, no `x-schemate` keys are emitted and any
R-specific check kind or non-JSON-Schema validation argument raises an
error.

## Examples

``` r
doc <- schema_doc(list(
    check = list(kind = "list"),
    keys = list(type = "named", must.include = "id", subset.of = c("id", "tags")),
    fields = list(
        id = list(check = list(kind = "int", lower = 1L)),
        tags = list(check = list(kind = "character", any.missing = FALSE))
    )
))

to_json_schema(doc)
#> $`$schema`
#> [1] "https://json-schema.org/draft/2020-12/schema"
#> 
#> $type
#> [1] "object"
#> 
#> $required
#> $required[[1]]
#> [1] "id"
#> 
#> 
#> $properties
#> $properties$id
#> $properties$id$type
#> [1] "integer"
#> 
#> $properties$id$minimum
#> [1] 1
#> 
#> 
#> $properties$tags
#> $properties$tags$type
#> [1] "array"
#> 
#> $properties$tags$items
#> $properties$tags$items$type
#> [1] "string"
#> 
#> 
#> 
#> 
#> $additionalProperties
#> [1] FALSE
#> 
```
