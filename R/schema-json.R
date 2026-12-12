#' @include schema-doc.R
#' @include schema-json-schema.R
#' @include schema-json-schema-export.R
schema_json__read_json <- function(txt, simplifyVector = TRUE) {
    schema_utils__require_namespace("jsonlite", "read schema JSON")
    jsonlite::fromJSON(
        txt,
        simplifyVector = simplifyVector,
        simplifyDataFrame = FALSE,
        simplifyMatrix = FALSE
    )
}

schema_json__source_kind <- function(txt) {
    if (inherits(txt, "connection")) {
        return("connection")
    }
    if (checkmate::test_string(txt) && !jsonlite::validate(txt)) {
        if (grepl("^https?://", txt, useBytes = TRUE)) {
            return("url")
        }
        if (file.exists(txt)) {
            return("file")
        }
    }
    "text"
}

schema_json__read_source <- function(txt, kind = schema_json__source_kind(txt)) {
    if (identical(kind, "connection")) {
        return(paste(readLines(txt, warn = FALSE), collapse = "\n"))
    }
    if (identical(kind, "url")) {
        con <- url(txt, open = "r", encoding = "UTF-8")
        on.exit(close(con), add = TRUE)
        return(paste(readLines(con, warn = FALSE), collapse = "\n"))
    }
    if (identical(kind, "file")) {
        con <- file(txt, open = "r", encoding = "UTF-8")
        on.exit(close(con), add = TRUE)
        return(paste(readLines(con, warn = FALSE), collapse = "\n"))
    }
    txt
}

#' Read and write schema JSON
#'
#' `schema_read()` reads schemate DSL JSON or JSON Schema (Draft 2020-12) into
#' a `SchemaDoc`. `schema_write()` serializes schema objects to schemate DSL
#' JSON or JSON Schema (Draft 2020-12). Both functions require the suggested
#' package `jsonlite`.
#'
#' @param txt JSON text, local file path, or URL accepted by
#'   `jsonlite::fromJSON()`.
#' @param x A schema object. For `format = "schemate"`, any object accepted by
#'   `as.list()`, usually a `SchemaDoc`. For `format = "json_schema"`, a
#'   `SchemaDoc`, `SchemaFlat`, or `SchemaNode`.
#' @param path Output file path.
#' @param overwrite Whether an existing output file may be overwritten.
#' @param pretty Whether JSON output should be pretty-printed.
#' @param auto_unbox Passed to `jsonlite::write_json()`.
#' @param format Schema JSON format. For `schema_read()`, `"auto"` (default)
#'   detects whether the input is `"json_schema"` or `"schemate"` from its
#'   top-level keywords, erroring if both keyword sets are mixed. For
#'   `schema_write()`, defaults to `"schemate"`; set `"json_schema"` to export
#'   Draft 2020-12 JSON Schema via [to_json_schema()].
#' @param ... Additional arguments passed to [from_json_schema()] (when reading
#'   JSON Schema) or [to_json_schema()] (when writing JSON Schema).
#'
#' @return `schema_read()` returns a `SchemaDoc`. `schema_write()` invisibly
#'   returns `path`.
#'
#' @examplesIf requireNamespace("jsonlite", quietly = TRUE)
#' schema <- schema_infer(list(id = 1L))
#' schema
#'
#' path <- tempfile(fileext = ".json")
#' schema_write(schema, path)
#' schema_read(path)
#'
#' js_path <- tempfile(fileext = ".json")
#' schema_write(schema, js_path, format = "json_schema")
#' schema_read(js_path)
#'
#' @rdname schema-json
#' @export
schema_write <- function(
    x,
    path,
    overwrite = FALSE,
    pretty = TRUE,
    auto_unbox = TRUE,
    format = c("schemate", "json_schema"),
    ...
) {
    schema_utils__require_namespace("jsonlite", "write schema JSON")
    checkmate::assert_string(path, min.chars = 1L)
    checkmate::assert_flag(overwrite)
    format <- checkmate::matchArg(format, c("schemate", "json_schema"))
    if (!overwrite && file.exists(path)) {
        stop(sprintf("File already exists: %s", path), call. = FALSE)
    }

    payload <- if (identical(format, "json_schema")) {
        to_json_schema(x, ...)
    } else {
        if (length(list(...)) > 0L) {
            stop("Extra arguments in `...` are only supported when `format = 'json_schema'`.", call. = FALSE)
        }
        as.list(x)
    }

    # Preserve full IEEE-754 double precision (`digits = I(17)`) so >32-bit
    # bounds, fractional bounds, and small `tol` values round-trip bit-exactly.
    jsonlite::write_json(
        payload,
        path,
        pretty = pretty,
        auto_unbox = auto_unbox,
        null = "null",
        na = "null",
        digits = I(17)
    )

    invisible(path)
}

#' @rdname schema-json
#' @export
schema_read <- function(txt, format = c("auto", "schemate", "json_schema"), ...) {
    schema_utils__require_namespace("jsonlite", "read schema JSON")
    format <- checkmate::matchArg(format, c("auto", "schemate", "json_schema"))
    dots <- list(...)

    src_kind <- schema_json__source_kind(txt)
    path <- if (src_kind %in% c("url", "file")) txt else NULL

    raw <- NULL
    source_txt <- txt
    if (identical(format, "auto")) {
        source_txt <- schema_json__read_source(txt, kind = src_kind)
        raw <- schema_json__read_json(source_txt, simplifyVector = FALSE)
        format <- schema_json_schema__detect_format(raw)
    }

    if (identical(format, "schemate")) {
        if (length(dots) > 0L) {
            stop(
                "Extra arguments in `...` are only supported when reading JSON Schema (`format = 'json_schema'`).",
                call. = FALSE
            )
        }
        json <- schema_json__read_json(source_txt, simplifyVector = TRUE)
        return(schema_doc(json, path))
    }

    if (is.null(raw)) {
        raw <- schema_json__read_json(source_txt, simplifyVector = FALSE)
    }

    if (!is.list(raw) || is.null(names(raw))) {
        stop("JSON Schema document root must be a JSON object.", call. = FALSE)
    }

    if (!"path" %in% names(dots)) {
        dots$path <- path
    }
    do.call(from_json_schema, c(list(x = raw), dots))
}
# vim: fdm=marker :
