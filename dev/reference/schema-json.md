# Read and write schema JSON

`schema_read()` reads schemate DSL JSON or JSON Schema (Draft 2020-12)
into a `SchemaDoc`. `schema_write()` serializes schema objects to
schemate DSL JSON or JSON Schema (Draft 2020-12). Both functions require
the suggested package `jsonlite`.

## Usage

``` r
schema_write(
  x,
  path,
  overwrite = FALSE,
  pretty = TRUE,
  auto_unbox = TRUE,
  format = c("schemate", "json_schema"),
  ...
)

schema_read(txt, format = c("auto", "schemate", "json_schema"), ...)
```

## Arguments

- x:

  A schema object. For `format = "schemate"`, any object accepted by
  [`as.list()`](https://rdrr.io/r/base/list.html), usually a
  `SchemaDoc`. For `format = "json_schema"`, a `SchemaDoc`,
  `SchemaFlat`, or `SchemaNode`.

- path:

  Output file path.

- overwrite:

  Whether an existing output file may be overwritten.

- pretty:

  Whether JSON output should be pretty-printed.

- auto_unbox:

  Passed to
  [`jsonlite::write_json()`](https://rdrr.io/pkg/jsonlite/man/read_json.html).

- format:

  Schema JSON format. For `schema_read()`, `"auto"` (default) detects
  whether the input is `"json_schema"` or `"schemate"` from its
  top-level keywords, erroring if both keyword sets are mixed. For
  `schema_write()`, defaults to `"schemate"`; set `"json_schema"` to
  export Draft 2020-12 JSON Schema via
  [`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md).

- ...:

  Additional arguments passed to
  [`from_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/from_json_schema.md)
  (when reading JSON Schema) or
  [`to_json_schema()`](https://hongyuanjia.github.io/schemate/dev/reference/to_json_schema.md)
  (when writing JSON Schema).

- txt:

  JSON text, local file path, or URL accepted by
  [`jsonlite::fromJSON()`](https://rdrr.io/pkg/jsonlite/man/fromJSON.html).

## Value

`schema_read()` returns a `SchemaDoc`. `schema_write()` invisibly
returns `path`.

## Examples

``` r
schema <- schema_infer(list(id = 1L))
schema
#> {
#>   "check": {
#>     "kind": "list"
#>   },
#>   "fields": {
#>     "id": {
#>       "check": {
#>         "kind": "int"
#>       }
#>     }
#>   }
#> }

path <- tempfile(fileext = ".json")
schema_write(schema, path)
schema_read(path)
#> {
#>   "check": {
#>     "kind": "list"
#>   },
#>   "fields": {
#>     "id": {
#>       "check": {
#>         "kind": "int"
#>       }
#>     }
#>   }
#> }

js_path <- tempfile(fileext = ".json")
schema_write(schema, js_path, format = "json_schema")
schema_read(js_path)
#> {
#>   "check": {
#>     "kind": "list"
#>   },
#>   "fields": {
#>     "id": {
#>       "check": {
#>         "kind": "int"
#>       }
#>     }
#>   }
#> }
```
