#' @include schema-doc.R
#' @include schema-flat.R

# shared constants & helpers {{{
SCHEMA_JSON_SCHEMA_DRAFT_2020_12 <- "https://json-schema.org/draft/2020-12/schema"

SCHEMA_JSON_SCHEMA_ANNOTATIONS <- c(
    "title",
    "$id",
    "$comment",
    "default",
    "examples",
    "deprecated",
    "readOnly",
    "writeOnly"
)

SCHEMA_JSON_SCHEMA_UNSUPPORTED_KEYWORDS <- c(
    "format",
    "if",
    "then",
    "else",
    "dependentRequired",
    "dependentSchemas",
    "dependencies",
    "unevaluatedProperties",
    "unevaluatedItems",
    "contains",
    "minContains",
    "maxContains",
    "propertyNames",
    "multipleOf",
    "exclusiveMinimum",
    "exclusiveMaximum",
    "contentEncoding",
    "contentMediaType",
    "contentSchema",
    "$anchor",
    "$dynamicRef",
    "$dynamicAnchor",
    "$vocabulary",
    "definitions",
    "additionalItems"
)

SCHEMA_JSON_SCHEMA_SUPPORTED_KEYWORDS <- c(
    "$schema",
    "$defs",
    "$ref",
    "description",
    "type",
    "enum",
    "const",
    "minLength",
    "maxLength",
    "pattern",
    "minimum",
    "maximum",
    "properties",
    "patternProperties",
    "required",
    "additionalProperties",
    "minProperties",
    "maxProperties",
    "items",
    "prefixItems",
    "minItems",
    "maxItems",
    "uniqueItems",
    "allOf",
    "anyOf",
    "oneOf",
    "not",
    "x-schemate"
)

SCHEMA_JSON_SCHEMA_SHARED_KEYS <- c("$defs", "$ref", "description", "not")

SCHEMA_JSON_SCHEMA_DETECT_KEYS <- setdiff(
    c(
        SCHEMA_JSON_SCHEMA_SUPPORTED_KEYWORDS,
        SCHEMA_JSON_SCHEMA_ANNOTATIONS,
        SCHEMA_JSON_SCHEMA_UNSUPPORTED_KEYWORDS
    ),
    SCHEMA_JSON_SCHEMA_SHARED_KEYS
)

SCHEMA_JSON_SCHEMA_SCHEMATE_KEYS <- c(
    "version",
    "check",
    "fields",
    "groups",
    "patterns",
    "positions",
    "rest",
    "keys",
    "all",
    "any",
    "one"
)

SCHEMA_JSON_SCHEMA_TYPES <- c("string", "number", "integer", "boolean", "null", "object", "array")
SCHEMA_JSON_SCHEMA_STRING_KEYWORDS <- c("minLength", "maxLength", "pattern")
SCHEMA_JSON_SCHEMA_NUMBER_KEYWORDS <- c("minimum", "maximum")
SCHEMA_JSON_SCHEMA_OBJECT_KEYWORDS <- c(
    "properties",
    "patternProperties",
    "required",
    "additionalProperties",
    "minProperties",
    "maxProperties"
)
SCHEMA_JSON_SCHEMA_ARRAY_KEYWORDS <- c("items", "prefixItems", "minItems", "maxItems", "uniqueItems")
SCHEMA_JSON_SCHEMA_COMBINATOR_KEYWORDS <- c("allOf", "anyOf", "oneOf", "not")
SCHEMA_JSON_SCHEMA_EXT_KEYS <- c("version", "check", "keys", "groups")

SCHEMA_JSON_SCHEMA_VECTOR_CHECK_ARGS <- c(
    "choices",
    "types",
    "levels",
    "classes",
    "key",
    "index",
    "y",
    "d",
    "extension"
)

SCHEMA_JSON_SCHEMA_VECTOR_NAMES_ARGS <- c(
    "subset.of",
    "must.include",
    "permutation.of",
    "identical.to",
    "disjunct.from"
)

SCHEMA_JSON_SCHEMA_ATOMIC_VECTOR_KINDS <- c(
    "character",
    "numeric",
    "double",
    "integerish",
    "integer",
    "logical",
    "subset"
)

SCHEMA_JSON_SCHEMA_NA_VECTOR_KINDS <- c(
    "character",
    "numeric",
    "integerish",
    "logical"
)

schema_json_schema__error <- function(path, message) {
    stop(sprintf("JSON Schema at '%s' is invalid:\n- %s", path, message), call. = FALSE)
}

schema_json_schema__empty_object <- function() {
    stats::setNames(list(), character())
}

schema_json_schema__as_json_array <- function(x) {
    if (is.null(x) || !length(x)) {
        return(list())
    }
    unname(as.list(x))
}

schema_json_schema__escape_pointer_token <- function(token) {
    token <- gsub("~", "~0", token, fixed = TRUE)
    gsub("/", "~1", token, fixed = TRUE)
}

schema_json_schema__unescape_pointer_token <- function(token) {
    token <- gsub("~1", "/", token, fixed = TRUE)
    gsub("~0", "~", token, fixed = TRUE)
}

schema_json_schema__is_whole_number <- function(x) {
    checkmate::test_number(x, finite = TRUE) &&
        abs(x - round(x)) <= sqrt(.Machine$double.eps)
}

schema_json_schema__to_safe_int <- function(val) {
    if (schema_json_schema__is_whole_number(val) && abs(val) <= .Machine$integer.max) {
        return(as.integer(round(val)))
    }
    val
}

schema_json_schema__assert_nonneg_int <- function(x, keyword, path) {
    if (!schema_json_schema__is_whole_number(x) || x < 0) {
        schema_json_schema__error(
            path,
            sprintf("Keyword `%s` must be a non-negative integer.", keyword)
        )
    }
    schema_json_schema__to_safe_int(x)
}

schema_json_schema__assert_number <- function(x, keyword, path) {
    if (!checkmate::test_number(x, finite = TRUE)) {
        schema_json_schema__error(
            path,
            sprintf("Keyword `%s` must be a finite number.", keyword)
        )
    }
    x
}

schema_json_schema__assert_flag <- function(x, keyword, path) {
    if (!checkmate::test_flag(x)) {
        schema_json_schema__error(
            path,
            sprintf("Keyword `%s` must be a boolean (`true` or `false`).", keyword)
        )
    }
    x
}

schema_json_schema__assert_string <- function(x, keyword, path) {
    if (!checkmate::test_string(x)) {
        schema_json_schema__error(
            path,
            sprintf("Keyword `%s` must be a string.", keyword)
        )
    }
    x
}

schema_json_schema__check_max_chars <- function(kind, path) {
    if (!"max.chars" %in% schema_utils__checkmate_args(kind)) {
        schema_json_schema__error(
            path,
            sprintf(
                "Keyword `maxLength` requires `checkmate::check_%s(max.chars = ...)`, which is not supported by the installed version of `checkmate`.",
                kind
            )
        )
    }
}

schema_json_schema__extract_array <- function(x, keyword, path) {
    if (is.list(x)) {
        if (!is.null(names(x))) {
            schema_json_schema__error(path, sprintf("Keyword `%s` must be a JSON array, not an object.", keyword))
        }
        return(unname(x))
    }
    if (is.atomic(x) && !is.null(x)) {
        if (!is.null(names(x))) {
            schema_json_schema__error(path, sprintf("Keyword `%s` must be an unnamed array.", keyword))
        }
        return(unname(as.list(x)))
    }
    schema_json_schema__error(path, sprintf("Keyword `%s` must be a JSON array.", keyword))
}

schema_json_schema__extract_string_array <- function(x, keyword, path, unique = FALSE, min_len = 0L) {
    arr <- schema_json_schema__extract_array(x, keyword, path)
    if (length(arr) < min_len) {
        schema_json_schema__error(
            path,
            sprintf("Keyword `%s` must contain at least %d item(s).", keyword, min_len)
        )
    }
    if (!length(arr)) {
        return(character())
    }
    out <- character(length(arr))
    for (i in seq_along(arr)) {
        val <- arr[[i]]
        if (!checkmate::test_string(val)) {
            schema_json_schema__error(
                path,
                sprintf("Keyword `%s` item %d must be a string.", keyword, i)
            )
        }
        out[[i]] <- val
    }
    if (unique && anyDuplicated(out)) {
        schema_json_schema__error(
            path,
            sprintf("Keyword `%s` must not contain duplicate values ('%s').", keyword, out[duplicated(out)][[1L]])
        )
    }
    out
}

schema_json_schema__normalize_checkmate_args <- function(fun, args) {
    if (!length(args)) {
        return(list())
    }

    defaults <- as.list(formals(fun))
    matched <- match.call(
        definition = fun,
        call = as.call(c(list(quote(check), quote(.x)), args)),
        expand.dots = TRUE
    )
    matched <- as.list(matched)[-1L]
    matched$x <- NULL

    out <- list()
    for (name in names(matched)) {
        if (name %in% names(defaults) && !identical(defaults[[name]], quote(expr = ))) {
            def_expr <- defaults[[name]]
            if (identical(matched[[name]], def_expr)) {
                next
            }
            def_val <- tryCatch(eval(def_expr, envir = environment(fun)), error = function(e) NULL)
            if (!is.null(def_val) && identical(matched[[name]], def_val)) {
                next
            }
        }
        out[[name]] <- matched[[name]]
    }

    out
}

schema_json_schema__normalize_check_args <- function(kind, args) {
    schema_json_schema__normalize_checkmate_args(schema_utils__checkmate_fun(kind), args)
}

schema_json_schema__normalize_names_args <- function(args) {
    schema_json_schema__normalize_checkmate_args(checkmate::check_names, args)
}

schema_json_schema__detect_node_formats <- function(x, allow_shorthand = FALSE) {
    if (!is.list(x)) {
        return(character())
    }
    nms <- names(x)
    if (is.null(nms)) {
        return(character())
    }

    sm_keys <- if (allow_shorthand) c(SCHEMA_JSON_SCHEMA_SCHEMATE_KEYS, "kind") else SCHEMA_JSON_SCHEMA_SCHEMATE_KEYS
    js_hits <- intersect(nms, SCHEMA_JSON_SCHEMA_DETECT_KEYS)
    sm_hits <- intersect(nms, sm_keys)

    if (length(js_hits) && length(sm_hits)) {
        stop(
            sprintf(
                "Cannot auto-detect schema format: keys mix JSON Schema (%s) and schemate (%s) keywords.",
                paste0("'", js_hits, "'", collapse = ", "),
                paste0("'", sm_hits, "'", collapse = ", ")
            ),
            call. = FALSE
        )
    }

    found <- character()
    if (length(js_hits)) {
        found <- c(found, "json_schema")
    }
    if (length(sm_hits)) {
        found <- c(found, "schemate")
    }
    if (length(found)) {
        return(unique(found))
    }

    # Only shared keys (`$defs`, `$ref`, `description`, `not`) at this level: inspect nested `$defs` / `not`
    if ("$defs" %in% nms && is.list(x[["$defs"]])) {
        for (def_node in x[["$defs"]]) {
            found <- c(found, schema_json_schema__detect_node_formats(def_node, allow_shorthand = FALSE))
        }
    }
    if ("not" %in% nms && is.list(x[["not"]])) {
        found <- c(found, schema_json_schema__detect_node_formats(x[["not"]], allow_shorthand = TRUE))
    }

    unique(found)
}

schema_json_schema__detect_format <- function(x) {
    if (!is.list(x) || is.null(names(x))) {
        return("schemate")
    }

    found <- schema_json_schema__detect_node_formats(x, allow_shorthand = FALSE)
    if (length(found) > 1L) {
        stop(
            "Cannot auto-detect schema format: document mixes JSON Schema and schemate keywords across definitions/nodes.",
            call. = FALSE
        )
    }

    if (identical(found, "json_schema")) "json_schema" else "schemate"
}

schema_json_schema__decode_tagged_value <- function(val) {
    tag <- val[["$schemate_type"]]
    if (identical(tag, "POSIXct")) {
        secs <- as.numeric(val[["epoch"]])
        if ("tzone" %in% names(val) && is.character(val[["tzone"]])) {
            return(structure(secs, class = c("POSIXct", "POSIXt"), tzone = val[["tzone"]]))
        }
        return(structure(secs, class = c("POSIXct", "POSIXt")))
    }

    raw_vals <- val[["values"]]
    if (!is.list(raw_vals)) {
        raw_vals <- as.list(raw_vals)
    }
    is_null_el <- function(el) is.null(el) || (is.list(el) && !length(el))
    if (identical(tag, "character")) {
        return(vapply(raw_vals, function(el) if (is_null_el(el)) NA_character_ else as.character(el), character(1L)))
    }
    if (identical(tag, "logical")) {
        return(vapply(raw_vals, function(el) if (is_null_el(el)) NA else as.logical(el), logical(1L)))
    }
    if (identical(tag, "integer")) {
        return(vapply(raw_vals, function(el) if (is_null_el(el)) NA_integer_ else as.integer(el), integer(1L)))
    }
    if (identical(tag, "double")) {
        return(vapply(raw_vals, function(el) {
            if (is_null_el(el)) {
                return(NA_real_)
            }
            if (is.character(el)) {
                return(switch(el, `NA` = NA_real_, `NaN` = NaN, `Inf` = Inf, `-Inf` = -Inf, as.numeric(el)))
            }
            as.numeric(el)
        }, numeric(1L)))
    }
    val
}

schema_json_schema__decode_arg_value <- function(val, name, vector_args) {
    if (is.list(val) && !is.null(names(val)) && "$schemate_type" %in% names(val)) {
        return(schema_json_schema__decode_tagged_value(val))
    }
    if (is.list(val) && is.null(names(val))) {
        if (!length(val)) {
            if (name %in% vector_args) {
                return(character(0))
            }
            return(list())
        }
        if (all(vapply(val, function(el) is.character(el) && length(el) == 1L, logical(1L)))) {
            return(vapply(val, identity, character(1L)))
        }
        if (all(vapply(val, function(el) is.logical(el) && length(el) == 1L, logical(1L)))) {
            return(vapply(val, identity, logical(1L)))
        }
        if (all(vapply(val, function(el) is.integer(el) && length(el) == 1L, logical(1L)))) {
            return(vapply(val, identity, integer(1L)))
        }
        if (all(vapply(val, function(el) is.numeric(el) && !is.logical(el) && length(el) == 1L, logical(1L)))) {
            return(vapply(val, as.numeric, numeric(1L)))
        }
    }
    val
}

schema_json_schema__decode_check_args <- function(kind, args, path) {
    if (is.null(args)) {
        return(list())
    }
    if (!is.list(args) || (length(args) && is.null(names(args)))) {
        schema_json_schema__error(path, "`x-schemate$check$args` must be a named object.")
    }
    if (!length(args)) {
        return(list())
    }

    out <- stats::setNames(vector("list", length(args)), names(args))
    for (nm in names(args)) {
        val <- schema_json_schema__decode_arg_value(args[[nm]], nm, SCHEMA_JSON_SCHEMA_VECTOR_CHECK_ARGS)
        if (identical(kind, "date") && nm %in% c("lower", "upper") && is.character(val)) {
            val <- as.Date(val)
        } else if (identical(kind, "posixct") && nm %in% c("lower", "upper") && is.character(val)) {
            val <- as.POSIXct(val, tz = "UTC")
        }
        out[[nm]] <- val
    }
    out
}

schema_json_schema__decode_names_args <- function(args, path) {
    if (!is.list(args) || (length(args) && is.null(names(args)))) {
        schema_json_schema__error(path, "`x-schemate$keys` must be `false`, `null`, or a named object.")
    }
    if (!length(args)) {
        return(list())
    }

    out <- stats::setNames(vector("list", length(args)), names(args))
    for (nm in names(args)) {
        out[[nm]] <- schema_json_schema__decode_arg_value(args[[nm]], nm, SCHEMA_JSON_SCHEMA_VECTOR_NAMES_ARGS)
    }
    out
}
# }}}

# import: from_json_schema {{{
schema_json_schema__import_ctx <- function(defs = character(), representation = "r", extensions = TRUE) {
    ctx <- new.env(parent = emptyenv())
    ctx$defs <- defs
    ctx$representation <- representation
    ctx$extensions <- extensions
    ctx
}

schema_json_schema__assert_draft_2020_12 <- function(schema_uri, path) {
    schema_json_schema__assert_string(schema_uri, "$schema", path)
    if (!grepl("^https?://json-schema\\.org/draft/2020-12/schema#?$", schema_uri, useBytes = TRUE)) {
        schema_json_schema__error(
            path,
            sprintf(
                "Unsupported `$schema` '%s'; only JSON Schema Draft 2020-12 ('%s') is supported.",
                schema_uri,
                SCHEMA_JSON_SCHEMA_DRAFT_2020_12
            )
        )
    }
}

schema_json_schema__assert_schema_object <- function(x, path) {
    if (checkmate::test_flag(x)) {
        schema_json_schema__error(
            path,
            sprintf("Boolean schema (`%s`) is not supported at node positions.", if (x) "true" else "false")
        )
    }
    if (!is.list(x)) {
        schema_json_schema__error(path, "Schema node must be a JSON object (named R list).")
    }
    if (length(x) > 0L) {
        res <- checkmate::check_names(names(x), type = "unique")
        if (!isTRUE(res)) {
            schema_json_schema__error(path, sprintf("Schema node must be a uniquely named object: %s", res))
        }
    }
}

schema_json_schema__validate_keywords <- function(x, path, root = FALSE) {
    nms <- names(x)
    if (!length(nms)) {
        return(invisible(TRUE))
    }

    if (!root && "$schema" %in% nms) {
        schema_json_schema__error(path, "`$schema` is only supported at the root schema document.")
    }
    if (!root && "$defs" %in% nms) {
        schema_json_schema__error(path, "`$defs` is only supported at the root schema document.")
    }

    unsup <- intersect(nms, SCHEMA_JSON_SCHEMA_UNSUPPORTED_KEYWORDS)
    if (length(unsup)) {
        schema_json_schema__error(
            path,
            sprintf(
                "Unsupported JSON Schema keyword(s): %s.",
                paste0("`", unsup, "`", collapse = ", ")
            )
        )
    }

    allowed <- c(SCHEMA_JSON_SCHEMA_SUPPORTED_KEYWORDS, SCHEMA_JSON_SCHEMA_ANNOTATIONS)
    unknown <- setdiff(nms, allowed)
    if (length(unknown)) {
        schema_json_schema__error(
            path,
            sprintf(
                "Unknown JSON Schema keyword(s): %s.",
                paste0("`", unknown, "`", collapse = ", ")
            )
        )
    }

    invisible(TRUE)
}

schema_json_schema__extract_desc <- function(x, path) {
    if (!"description" %in% names(x) || is.null(x[["description"]])) {
        return(NULL)
    }
    desc <- schema_json_schema__assert_string(x[["description"]], "description", path)
    if (!nzchar(desc)) {
        return(NULL)
    }
    desc
}

schema_json_schema__validate_ext <- function(ext, path, root = FALSE) {
    if (is.null(ext)) {
        return(NULL)
    }
    if (!is.list(ext) || (length(ext) && !isTRUE(checkmate::check_names(names(ext), type = "unique")))) {
        schema_json_schema__error(path, "`x-schemate` must be a named object.")
    }
    allowed <- if (root) SCHEMA_JSON_SCHEMA_EXT_KEYS else setdiff(SCHEMA_JSON_SCHEMA_EXT_KEYS, "version")
    unknown <- setdiff(names(ext), allowed)
    if (length(unknown)) {
        schema_json_schema__error(
            path,
            sprintf(
                "Unknown key(s) in `x-schemate`: %s.",
                paste0("`", unknown, "`", collapse = ", ")
            )
        )
    }
    ext
}

schema_json_schema__parse_ref <- function(ref, path, defs) {
    schema_json_schema__assert_string(ref, "$ref", path)

    if (!startsWith(ref, "#/$defs/")) {
        schema_json_schema__error(
            path,
            sprintf(
                "Unsupported `$ref` '%s'; only local `#/$defs/<name>` pointers are supported.",
                ref
            )
        )
    }

    raw_token <- substring(ref, nchar("#/$defs/") + 1L)
    if (!nzchar(raw_token)) {
        schema_json_schema__error(path, "`$ref` must specify a definition name after `#/$defs/`.")
    }
    if (grepl("/", raw_token, fixed = TRUE)) {
        schema_json_schema__error(
            path,
            sprintf("Unsupported `$ref` '%s'; nested JSON pointers under `#/$defs/` are not supported.", ref)
        )
    }

    def_name <- schema_json_schema__unescape_pointer_token(raw_token)
    if (grepl("/", def_name, fixed = TRUE)) {
        schema_json_schema__error(
            path,
            sprintf(
                "`$ref` '%s' decodes to definition name '%s' containing '/', which is forbidden in `SchemaDoc`.",
                ref,
                def_name
            )
        )
    }
    if (!def_name %in% defs) {
        schema_json_schema__error(
            path,
            sprintf("`$ref` target '#/$defs/%s' does not exist in `$defs`.", def_name)
        )
    }

    paste0("#/$defs/", def_name)
}

schema_json_schema__scalar_type <- function(val) {
    if (is.null(val)) {
        return("null")
    }
    if (checkmate::test_string(val)) {
        return("string")
    }
    if (checkmate::test_flag(val)) {
        return("boolean")
    }
    if (checkmate::test_number(val, finite = TRUE)) {
        if (is.integer(val) || schema_json_schema__is_whole_number(val)) {
            return("integer")
        }
        return("number")
    }
    NULL
}

schema_json_schema__scalar_matches_types <- function(val, types) {
    st <- schema_json_schema__scalar_type(val)
    if (is.null(st)) {
        return(FALSE)
    }
    if (st == "integer") {
        return(any(c("integer", "number") %in% types))
    }
    st %in% types
}

schema_json_schema__scalar_to_node <- function(val, preferred_types = NULL, desc = NULL) {
    if (is.null(val)) {
        return(SchemaNodeLeaf(value = SchemaRuleCheck(kind = "null"), desc = desc))
    }
    if (is.character(val)) {
        return(SchemaNodeLeaf(value = SchemaRuleCheck(kind = "choice", args = list(choices = val)), desc = desc))
    }
    if (is.logical(val)) {
        kind <- if (isTRUE(val)) "true" else "false"
        return(SchemaNodeLeaf(value = SchemaRuleCheck(kind = kind), desc = desc))
    }
    if (is.numeric(val)) {
        use_int <- if (!is.null(preferred_types)) {
            ("integer" %in% preferred_types) && !("number" %in% preferred_types)
        } else {
            is.integer(val)
        }
        kind <- if (use_int) "int" else "number"
        bound <- if (use_int) schema_json_schema__to_safe_int(val) else val
        args <- if (use_int) {
            list(lower = bound, upper = bound)
        } else {
            list(lower = bound, upper = bound, finite = TRUE)
        }
        return(SchemaNodeLeaf(
            value = SchemaRuleCheck(kind = kind, args = args),
            desc = desc
        ))
    }
    stop("Internal error: expected JSON scalar value.", call. = FALSE)
}

schema_json_schema__import_const <- function(x, types, path, desc) {
    val <- x[["const"]]
    st <- schema_json_schema__scalar_type(val)
    if (is.null(st)) {
        schema_json_schema__error(
            path,
            "Keyword `const` only supports scalar values (string, number, integer, boolean, null); non-scalar values are not supported."
        )
    }
    if (!is.null(types) && !schema_json_schema__scalar_matches_types(val, types)) {
        schema_json_schema__error(
            path,
            sprintf("Keyword `const` value of type '%s' contradicts `type`.", st)
        )
    }
    schema_json_schema__scalar_to_node(val, preferred_types = types, desc = desc)
}

schema_json_schema__import_enum <- function(x, types, path, desc) {
    vals <- schema_json_schema__extract_array(x[["enum"]], "enum", path)
    if (!length(vals)) {
        schema_json_schema__error(path, "Keyword `enum` must not be empty.")
    }

    val_types <- character(length(vals))
    for (i in seq_along(vals)) {
        st <- schema_json_schema__scalar_type(vals[[i]])
        if (is.null(st)) {
            schema_json_schema__error(
                path,
                sprintf(
                    "Keyword `enum` item %d must be a scalar value (string, number, integer, boolean, null); non-scalar values are not supported.",
                    i
                )
            )
        }
        if (!is.null(types) && !schema_json_schema__scalar_matches_types(vals[[i]], types)) {
            schema_json_schema__error(
                path,
                sprintf("Keyword `enum` item %d of type '%s' contradicts `type`.", i, st)
            )
        }
        val_types[[i]] <- st
    }

    if (length(vals) == 1L) {
        return(schema_json_schema__scalar_to_node(vals[[1L]], preferred_types = types, desc = desc))
    }

    if (all(val_types == "string")) {
        choices <- unique(vapply(vals, identity, character(1L)))
        return(SchemaNodeLeaf(
            value = SchemaRuleCheck(kind = "choice", args = list(choices = choices)),
            desc = desc
        ))
    }

    if (all(val_types %in% c("string", "null")) && any(val_types == "string")) {
        str_vals <- vals[val_types == "string"]
        choices <- unique(vapply(str_vals, identity, character(1L)))
        return(SchemaNodeLeaf(
            value = SchemaRuleCheck(kind = "choice", args = list(choices = choices, null.ok = TRUE)),
            desc = desc
        ))
    }

    if (all(val_types == "null")) {
        return(SchemaNodeLeaf(value = SchemaRuleCheck(kind = "null"), desc = desc))
    }

    branches <- list()
    str_seen <- FALSE
    all_strings <- unique(vapply(vals[val_types == "string"], identity, character(1L)))

    for (i in seq_along(vals)) {
        if (val_types[[i]] == "string") {
            if (!str_seen) {
                branches[[length(branches) + 1L]] <- SchemaNodeLeaf(
                    value = SchemaRuleCheck(kind = "choice", args = list(choices = all_strings))
                )
                str_seen <- TRUE
            }
        } else {
            branches[[length(branches) + 1L]] <- schema_json_schema__scalar_to_node(
                vals[[i]],
                preferred_types = types
            )
        }
    }

    if (length(branches) == 1L) {
        out <- branches[[1L]]
        if (!is.null(desc)) {
            out <- S7::set_props(out, desc = desc)
        }
        return(out)
    }

    SchemaNodeAnyCmpt(branches = branches, desc = desc)
}

schema_json_schema__parse_types <- function(x, path) {
    if (!"type" %in% names(x)) {
        return(NULL)
    }
    raw_type <- x[["type"]]
    types <- if (checkmate::test_string(raw_type)) {
        raw_type
    } else {
        schema_json_schema__extract_string_array(raw_type, "type", path, unique = TRUE, min_len = 1L)
    }

    bad <- setdiff(types, SCHEMA_JSON_SCHEMA_TYPES)
    if (length(bad)) {
        schema_json_schema__error(
            path,
            sprintf(
                "Invalid `type` value(s): %s. Allowed types are: %s.",
                paste0("'", bad, "'", collapse = ", "),
                paste0("'", SCHEMA_JSON_SCHEMA_TYPES, "'", collapse = ", ")
            )
        )
    }
    types
}

schema_json_schema__import_string_args <- function(x, kind, path) {
    args <- list()
    if ("minLength" %in% names(x)) {
        args$min.chars <- schema_json_schema__assert_nonneg_int(x[["minLength"]], "minLength", path)
    }
    if ("maxLength" %in% names(x)) {
        schema_json_schema__check_max_chars(kind, path)
        args$max.chars <- schema_json_schema__assert_nonneg_int(x[["maxLength"]], "maxLength", path)
    }
    if ("pattern" %in% names(x)) {
        args$pattern <- schema_json_schema__assert_string(x[["pattern"]], "pattern", path)
    }
    args
}

schema_json_schema__import_number_args <- function(x, is_int, path) {
    args <- list()
    if ("minimum" %in% names(x)) {
        val <- schema_json_schema__assert_number(x[["minimum"]], "minimum", path)
        args$lower <- if (is_int) schema_json_schema__to_safe_int(val) else val
    }
    if ("maximum" %in% names(x)) {
        val <- schema_json_schema__assert_number(x[["maximum"]], "maximum", path)
        args$upper <- if (is_int) schema_json_schema__to_safe_int(val) else val
    }
    if (!is_int) {
        args$finite <- TRUE
    }
    args
}

schema_json_schema__import_string <- function(x, path, null_ok = FALSE, desc = NULL) {
    args <- schema_json_schema__import_string_args(x, "string", path)
    if (isTRUE(null_ok)) {
        args$null.ok <- TRUE
    }
    SchemaNodeLeaf(value = SchemaRuleCheck(kind = "string", args = args), desc = desc)
}

schema_json_schema__import_number <- function(x, kind, path, null_ok = FALSE, desc = NULL) {
    args <- schema_json_schema__import_number_args(x, identical(kind, "int"), path)
    if (isTRUE(null_ok)) {
        args$null.ok <- TRUE
    }
    SchemaNodeLeaf(value = SchemaRuleCheck(kind = kind, args = args), desc = desc)
}

schema_json_schema__import_boolean <- function(null_ok = FALSE, desc = NULL) {
    args <- if (isTRUE(null_ok)) list(null.ok = TRUE) else list()
    SchemaNodeLeaf(value = SchemaRuleCheck(kind = "flag", args = args), desc = desc)
}

schema_json_schema__import_null <- function(desc = NULL) {
    SchemaNodeLeaf(value = SchemaRuleCheck(kind = "null"), desc = desc)
}

schema_json_schema__apply_ext_groups <- function(exact, groups_raw, path) {
    if (is.null(groups_raw)) {
        return(exact)
    }
    groups_list <- schema_json_schema__extract_array(groups_raw, "x-schemate$groups", path)
    if (!length(groups_list)) {
        return(exact)
    }

    exact_map <- stats::setNames(
        lapply(exact, function(b) b@target),
        vapply(exact, function(b) b@keys[[1L]], character(1L))
    )
    prop_names <- names(exact_map)

    parsed_groups <- vector("list", length(groups_list))
    seen <- character()
    for (i in seq_along(groups_list)) {
        g_keys <- schema_json_schema__extract_string_array(
            groups_list[[i]],
            sprintf("x-schemate$groups[%d]", i),
            path,
            unique = TRUE,
            min_len = 2L
        )
        missing_keys <- setdiff(g_keys, prop_names)
        if (length(missing_keys)) {
            schema_json_schema__error(
                path,
                sprintf(
                    "`x-schemate$groups[%d]` references unknown property key(s): %s.",
                    i,
                    paste0("'", missing_keys, "'", collapse = ", ")
                )
            )
        }
        overlap <- intersect(g_keys, seen)
        if (length(overlap)) {
            schema_json_schema__error(
                path,
                sprintf(
                    "`x-schemate$groups[%d]` duplicates key(s) already in another group: %s.",
                    i,
                    paste0("'", overlap, "'", collapse = ", ")
                )
            )
        }
        seen <- c(seen, g_keys)
        parsed_groups[[i]] <- g_keys
    }

    key_to_group <- stats::setNames(integer(length(seen)), seen)
    for (i in seq_along(parsed_groups)) {
        key_to_group[parsed_groups[[i]]] <- i
    }

    emitted_groups <- logical(length(parsed_groups))
    out <- list()
    for (nm in prop_names) {
        if (nm %in% names(key_to_group)) {
            gi <- key_to_group[[nm]]
            if (!emitted_groups[[gi]]) {
                g_keys <- parsed_groups[[gi]]
                out[[length(out) + 1L]] <- SchemaBindingExactCmpt(
                    keys = g_keys,
                    target = exact_map[[g_keys[[1L]]]]
                )
                emitted_groups[[gi]] <- TRUE
            }
        } else {
            out[[length(out) + 1L]] <- SchemaBindingExactCmpt(
                keys = nm,
                target = exact_map[[nm]]
            )
        }
    }

    out
}

schema_json_schema__decode_ext_check <- function(check_ext, path) {
    if (!is.list(check_ext) || !"kind" %in% names(check_ext)) {
        schema_json_schema__error(path, "`x-schemate$check` must be an object with a `kind` string.")
    }
    kind <- schema_json_schema__assert_string(check_ext[["kind"]], "x-schemate$check$kind", path)
    args <- schema_json_schema__decode_check_args(kind, check_ext[["args"]], path)
    SchemaRuleCheck(kind = kind, args = args)
}

schema_json_schema__decode_ext_keys <- function(keys_ext, path) {
    if (is.null(keys_ext) || isFALSE(keys_ext)) {
        return(NULL)
    }
    if (is.logical(keys_ext)) {
        schema_json_schema__error(path, "`x-schemate$keys` must be `false`, `null`, or a named object.")
    }
    SchemaRuleNames(args = schema_json_schema__decode_names_args(keys_ext, path))
}

schema_json_schema__import_object <- function(x, path, ctx, desc = NULL, ext = NULL) {
    value_args <- list()
    if ("minProperties" %in% names(x)) {
        value_args$min.len <- schema_json_schema__assert_nonneg_int(x[["minProperties"]], "minProperties", path)
    }
    if ("maxProperties" %in% names(x)) {
        value_args$max.len <- schema_json_schema__assert_nonneg_int(x[["maxProperties"]], "maxProperties", path)
    }

    exact <- list()
    prop_names <- character()
    if ("properties" %in% names(x)) {
        props <- x[["properties"]]
        if (!is.list(props) || (length(props) && !isTRUE(checkmate::check_names(names(props), type = "unique")))) {
            schema_json_schema__error(path, "Keyword `properties` must be a uniquely named object.")
        }
        prop_names <- schema_utils__coalesce(names(props), character())
        exact <- lapply(prop_names, function(nm) {
            SchemaBindingExactCmpt(
                keys = nm,
                target = schema_json_schema__import_node(
                    props[[nm]],
                    path = paste0(path, "$properties$", nm),
                    ctx = ctx,
                    root = FALSE
                )
            )
        })
    }

    patterns <- list()
    if ("patternProperties" %in% names(x)) {
        pprops <- x[["patternProperties"]]
        if (!is.list(pprops) || (length(pprops) && !isTRUE(checkmate::check_names(names(pprops), type = "unique")))) {
            schema_json_schema__error(path, "Keyword `patternProperties` must be a uniquely named object.")
        }
        pat_names <- names(pprops)
        if (!is.null(pat_names) && length(pat_names)) {
            patterns <- lapply(pat_names, function(pat) {
                SchemaBindingPatternCmpt(
                    pattern = pat,
                    target = schema_json_schema__import_node(
                        pprops[[pat]],
                        path = paste0(path, "$patternProperties$", pat),
                        ctx = ctx,
                        root = FALSE
                    )
                )
            })
        }
    }

    keys_args <- list(type = "named")
    if ("required" %in% names(x)) {
        req <- schema_json_schema__extract_string_array(x[["required"]], "required", path, unique = TRUE, min_len = 0L)
        if (length(req)) {
            keys_args$must.include <- req
        }
    }

    rest <- NULL
    if ("additionalProperties" %in% names(x)) {
        add_props <- x[["additionalProperties"]]
        if (checkmate::test_flag(add_props)) {
            if (isFALSE(add_props)) {
                if (length(patterns)) {
                    schema_json_schema__error(
                        path,
                        "`additionalProperties: false` cannot be combined with `patternProperties` in `schemate`."
                    )
                }
                keys_args$subset.of <- prop_names
            }
        } else if (is.list(add_props)) {
            rest <- schema_json_schema__import_node(
                add_props,
                path = paste0(path, "$additionalProperties"),
                ctx = ctx,
                root = FALSE
            )
        } else {
            schema_json_schema__error(
                path,
                "Keyword `additionalProperties` must be a boolean or a schema object."
            )
        }
    }

    if (ctx$extensions && !is.null(ext) && "groups" %in% names(ext)) {
        exact <- schema_json_schema__apply_ext_groups(exact, ext[["groups"]], path)
    }

    value <- SchemaRuleCheck(kind = "list", args = value_args)
    name_rule <- SchemaRuleNames(args = keys_args)

    if (ctx$extensions && !is.null(ext)) {
        if ("check" %in% names(ext)) {
            value <- schema_json_schema__decode_ext_check(ext[["check"]], path)
        }
        if ("keys" %in% names(ext)) {
            name_rule <- schema_json_schema__decode_ext_keys(ext[["keys"]], path)
        }
    }

    SchemaNodeContainerCmpt(
        value = value,
        name = name_rule,
        exact = exact,
        patterns = patterns,
        positions = list(),
        rest = rest,
        desc = desc
    )
}

schema_json_schema__try_atomic_array <- function(x, path, null_ok, desc, min_items, max_items, unique_items, extensions) {
    if ("prefixItems" %in% names(x) || !"items" %in% names(x)) {
        return(NULL)
    }
    items <- x[["items"]]
    if (!is.list(items)) {
        return(NULL)
    }

    items_path <- paste0(path, "$items")
    schema_json_schema__assert_schema_object(items, items_path)
    schema_json_schema__validate_keywords(items, items_path, root = FALSE)

    if (extensions && "x-schemate" %in% names(items)) {
        return(NULL)
    }

    item_nms <- setdiff(names(items), c(SCHEMA_JSON_SCHEMA_ANNOTATIONS, "description", "x-schemate"))
    if (!length(item_nms)) {
        return(NULL)
    }
    if (any(c("$ref", "const", SCHEMA_JSON_SCHEMA_COMBINATOR_KEYWORDS) %in% item_nms)) {
        return(NULL)
    }

    item_types <- schema_json_schema__parse_types(items, items_path)

    # Case 1: items is homogeneous string enum -> `subset` (or `all(character, subset)`)
    if ("enum" %in% item_nms) {
        if (!is.null(item_types) && !identical(item_types, "string")) {
            return(NULL)
        }
        if (any(setdiff(item_nms, c("type", "enum", SCHEMA_JSON_SCHEMA_STRING_KEYWORDS)) != "")) {
            return(NULL)
        }
        vals <- schema_json_schema__extract_array(items[["enum"]], "enum", items_path)
        if (!length(vals)) {
            schema_json_schema__error(items_path, "Keyword `enum` must not be empty.")
        }
        if (!all(vapply(vals, checkmate::test_string, logical(1L)))) {
            return(NULL)
        }
        choices <- unique(vapply(vals, identity, character(1L)))
        has_str_constraints <- any(SCHEMA_JSON_SCHEMA_STRING_KEYWORDS %in% item_nms)

        if (
            !has_str_constraints &&
                is.null(max_items) &&
                !isTRUE(unique_items) &&
                (is.null(min_items) || min_items %in% c(0L, 1L))
        ) {
            sub_args <- list(choices = choices)
            if (identical(min_items, 1L)) {
                sub_args$empty.ok <- FALSE
            }
            sub_node <- SchemaNodeLeaf(
                value = SchemaRuleCheck(kind = "subset", args = sub_args),
                desc = if (isTRUE(null_ok)) NULL else desc
            )
            if (isTRUE(null_ok)) {
                return(SchemaNodeAnyCmpt(
                    branches = list(sub_node, schema_json_schema__import_null()),
                    desc = desc
                ))
            }
            return(sub_node)
        }

        char_args <- c(
            list(any.missing = FALSE),
            schema_json_schema__import_string_args(items, "character", items_path)
        )
        if (!is.null(min_items)) char_args$min.len <- min_items
        if (!is.null(max_items)) char_args$max.len <- max_items
        if (isTRUE(unique_items)) char_args$unique <- TRUE

        core <- SchemaNodeAllCmpt(
            branches = list(
                SchemaNodeLeaf(value = SchemaRuleCheck(kind = "character", args = char_args)),
                SchemaNodeLeaf(value = SchemaRuleCheck(kind = "subset", args = list(choices = choices)))
            ),
            desc = if (isTRUE(null_ok)) NULL else desc
        )
        if (isTRUE(null_ok)) {
            return(SchemaNodeAnyCmpt(
                branches = list(core, schema_json_schema__import_null()),
                desc = desc
            ))
        }
        return(core)
    }

    if (is.null(item_types) || length(item_types) != 1L) {
        return(NULL)
    }
    scalar_t <- item_types[[1L]]
    if (!scalar_t %in% c("string", "number", "integer", "boolean")) {
        return(NULL)
    }

    args <- list(any.missing = FALSE)
    if (scalar_t == "string") {
        extra_kw <- setdiff(item_nms, c("type", SCHEMA_JSON_SCHEMA_STRING_KEYWORDS))
        if (length(extra_kw)) {
            schema_json_schema__error(
                items_path,
                sprintf("Keyword(s) %s are not valid for `type: \"string\"`.", paste0("`", extra_kw, "`", collapse = ", "))
            )
        }
        args <- c(args, schema_json_schema__import_string_args(items, "character", items_path))
        kind <- "character"
    } else if (scalar_t %in% c("number", "integer")) {
        extra_kw <- setdiff(item_nms, c("type", SCHEMA_JSON_SCHEMA_NUMBER_KEYWORDS))
        if (length(extra_kw)) {
            schema_json_schema__error(
                items_path,
                sprintf("Keyword(s) %s are not valid for `type: \"%s\"`.", paste0("`", extra_kw, "`", collapse = ", "), scalar_t)
            )
        }
        is_int <- identical(scalar_t, "integer")
        args <- c(args, schema_json_schema__import_number_args(items, is_int, items_path))
        kind <- if (is_int) "integerish" else "numeric"
    } else {
        extra_kw <- setdiff(item_nms, "type")
        if (length(extra_kw)) {
            schema_json_schema__error(
                items_path,
                sprintf("Keyword(s) %s are not valid for `type: \"boolean\"`.", paste0("`", extra_kw, "`", collapse = ", "))
            )
        }
        kind <- "logical"
    }

    if (!is.null(min_items)) args$min.len <- min_items
    if (!is.null(max_items)) args$max.len <- max_items
    if (isTRUE(unique_items)) args$unique <- TRUE
    if (isTRUE(null_ok)) args$null.ok <- TRUE

    SchemaNodeLeaf(value = SchemaRuleCheck(kind = kind, args = args), desc = desc)
}

schema_json_schema__import_array <- function(x, path, ctx, null_ok = FALSE, desc = NULL, ext = NULL) {
    min_items <- if ("minItems" %in% names(x)) {
        schema_json_schema__assert_nonneg_int(x[["minItems"]], "minItems", path)
    } else {
        NULL
    }
    max_items <- if ("maxItems" %in% names(x)) {
        schema_json_schema__assert_nonneg_int(x[["maxItems"]], "maxItems", path)
    } else {
        NULL
    }
    unique_items <- if ("uniqueItems" %in% names(x)) {
        schema_json_schema__assert_flag(x[["uniqueItems"]], "uniqueItems", path)
    } else {
        FALSE
    }

    if (identical(ctx$representation, "r") && (is.null(ext) || !"check" %in% names(ext))) {
        atomic_node <- schema_json_schema__try_atomic_array(
            x = x,
            path = path,
            null_ok = null_ok,
            desc = desc,
            min_items = min_items,
            max_items = max_items,
            unique_items = unique_items,
            extensions = ctx$extensions
        )
        if (!is.null(atomic_node)) {
            return(atomic_node)
        }
    }

    if (isTRUE(unique_items)) {
        schema_json_schema__error(
            path,
            "`uniqueItems: true` is not supported on non-atomic list arrays."
        )
    }

    positions <- list()
    if ("prefixItems" %in% names(x)) {
        raw_prefix <- schema_json_schema__extract_array(x[["prefixItems"]], "prefixItems", path)
        if (!length(raw_prefix)) {
            schema_json_schema__error(path, "Keyword `prefixItems` must be a non-empty array.")
        }
        positions <- lapply(seq_along(raw_prefix), function(i) {
            schema_json_schema__import_node(
                raw_prefix[[i]],
                path = sprintf("%s$prefixItems[%d]", path, i),
                ctx = ctx,
                root = FALSE
            )
        })
    }

    rest <- NULL
    if ("items" %in% names(x)) {
        raw_items <- x[["items"]]
        if (checkmate::test_flag(raw_items)) {
            if (isTRUE(raw_items)) {
                schema_json_schema__error(path, "Boolean schema `items: true` is not supported.")
            }
            if (!length(positions)) {
                schema_json_schema__error(
                    path,
                    "Boolean schema `items: false` is only supported together with `prefixItems`."
                )
            }
            n_pos <- length(positions)
            max_items <- if (is.null(max_items)) n_pos else min(max_items, n_pos)
        } else if (is.list(raw_items)) {
            rest <- schema_json_schema__import_node(
                raw_items,
                path = paste0(path, "$items"),
                ctx = ctx,
                root = FALSE
            )
        } else {
            schema_json_schema__error(
                path,
                "Keyword `items` must be a schema object (or `false` when combined with `prefixItems`)."
            )
        }
    }

    value_args <- list()
    if (!is.null(min_items)) value_args$min.len <- min_items
    if (!is.null(max_items)) value_args$max.len <- max_items

    value <- SchemaRuleCheck(kind = "list", args = value_args)
    name_rule <- SchemaRuleNames(args = list(type = "unnamed"))

    if (ctx$extensions && !is.null(ext)) {
        if ("check" %in% names(ext)) {
            value <- schema_json_schema__decode_ext_check(ext[["check"]], path)
        }
        if ("keys" %in% names(ext)) {
            name_rule <- schema_json_schema__decode_ext_keys(ext[["keys"]], path)
        }
    }

    container <- SchemaNodeContainerCmpt(
        value = value,
        name = name_rule,
        exact = list(),
        patterns = list(),
        positions = positions,
        rest = rest,
        desc = if (isTRUE(null_ok)) NULL else desc
    )

    if (isTRUE(null_ok)) {
        return(SchemaNodeAnyCmpt(
            branches = list(container, schema_json_schema__import_null()),
            desc = desc
        ))
    }

    container
}

schema_json_schema__import_with_ext_check <- function(x, ext, path, ctx, desc) {
    value <- schema_json_schema__decode_ext_check(ext[["check"]], path)
    kind <- value@kind

    if (!schema_spec__kind_is_container(kind)) {
        name_rule <- if ("keys" %in% names(ext)) {
            schema_json_schema__decode_ext_keys(ext[["keys"]], path)
        } else {
            NULL
        }
        return(SchemaNodeLeaf(value = value, name = name_rule, desc = desc))
    }

    source_node <- x
    if (
        "anyOf" %in% names(x) &&
            !any(c(SCHEMA_JSON_SCHEMA_OBJECT_KEYWORDS, SCHEMA_JSON_SCHEMA_ARRAY_KEYWORDS) %in% names(x))
    ) {
        branches <- schema_json_schema__extract_array(x[["anyOf"]], "anyOf", path)
        if (length(branches) == 2L && is.list(branches[[1L]]) && is.list(branches[[2L]]) && identical(branches[[2L]][["type"]], "null")) {
            source_node <- branches[[1L]]
            schema_json_schema__assert_schema_object(source_node, paste0(path, "$anyOf[1]"))
            schema_json_schema__validate_keywords(source_node, paste0(path, "$anyOf[1]"), root = FALSE)
        }
    }

    src_types <- schema_json_schema__parse_types(source_node, path)
    is_unnamed <- ("keys" %in% names(ext) && is.list(ext[["keys"]]) && identical(ext[["keys"]][["type"]], "unnamed")) ||
        identical(src_types, "array") ||
        any(SCHEMA_JSON_SCHEMA_ARRAY_KEYWORDS %in% names(source_node))

    if (is_unnamed) {
        arr_ctx <- schema_json_schema__import_ctx(ctx$defs, representation = "json", extensions = ctx$extensions)
        return(schema_json_schema__import_array(
            x = source_node,
            path = path,
            ctx = arr_ctx,
            null_ok = FALSE,
            desc = desc,
            ext = ext
        ))
    }

    if (
        identical(src_types, c("object", "array")) ||
            identical(src_types, c("object", "array", "null")) ||
            (!length(src_types) && !any(SCHEMA_JSON_SCHEMA_OBJECT_KEYWORDS %in% names(source_node)))
    ) {
        name_rule <- if ("keys" %in% names(ext)) {
            schema_json_schema__decode_ext_keys(ext[["keys"]], path)
        } else {
            NULL
        }
        return(SchemaNodeContainerCmpt(
            value = value,
            name = name_rule,
            exact = list(),
            patterns = list(),
            positions = list(),
            rest = NULL,
            desc = desc
        ))
    }

    schema_json_schema__import_object(x = source_node, path = path, ctx = ctx, desc = desc, ext = ext)
}

schema_json_schema__filter_for_type <- function(x, single_type) {
    keep <- switch(
        single_type,
        string = c("type", SCHEMA_JSON_SCHEMA_STRING_KEYWORDS),
        number = c("type", SCHEMA_JSON_SCHEMA_NUMBER_KEYWORDS),
        integer = c("type", SCHEMA_JSON_SCHEMA_NUMBER_KEYWORDS),
        boolean = "type",
        null = "type",
        object = c("type", SCHEMA_JSON_SCHEMA_OBJECT_KEYWORDS),
        array = c("type", SCHEMA_JSON_SCHEMA_ARRAY_KEYWORDS),
        "type"
    )
    out <- x[intersect(names(x), keep)]
    out[["type"]] <- single_type
    out
}

schema_json_schema__check_type_keyword_compat <- function(nms, types, path) {
    checks <- list(
        list(kw = SCHEMA_JSON_SCHEMA_STRING_KEYWORDS, req = "string", label = "String", msg = "\"string\""),
        list(kw = SCHEMA_JSON_SCHEMA_NUMBER_KEYWORDS, req = c("number", "integer"), label = "Numeric", msg = "\"number\" or \"integer\""),
        list(kw = SCHEMA_JSON_SCHEMA_OBJECT_KEYWORDS, req = "object", label = "Object", msg = "\"object\""),
        list(kw = SCHEMA_JSON_SCHEMA_ARRAY_KEYWORDS, req = "array", label = "Array", msg = "\"array\"")
    )
    for (chk in checks) {
        hits <- intersect(nms, chk$kw)
        if (length(hits) && !any(chk$req %in% types)) {
            schema_json_schema__error(
                path,
                sprintf("%s keyword(s) %s require `type` to include %s.", chk$label, paste0("`", hits, "`", collapse = ", "), chk$msg)
            )
        }
    }
    invisible(TRUE)
}

schema_json_schema__import_typed <- function(x, types, path, ctx, desc = NULL, ext = NULL) {
    nms <- names(x)
    schema_json_schema__check_type_keyword_compat(nms, types, path)

    null_ok <- length(types) == 2L && "null" %in% types
    if (length(types) == 1L || null_ok) {
        primary <- if (null_ok) setdiff(types, "null")[[1L]] else types[[1L]]
        if (identical(primary, "object") && null_ok) {
            return(SchemaNodeAnyCmpt(
                branches = list(
                    schema_json_schema__import_object(x, path = path, ctx = ctx, desc = NULL, ext = ext),
                    schema_json_schema__import_null()
                ),
                desc = desc
            ))
        }
        return(switch(
            primary,
            string = schema_json_schema__import_string(x, path, null_ok = null_ok, desc = desc),
            number = schema_json_schema__import_number(x, "number", path, null_ok = null_ok, desc = desc),
            integer = schema_json_schema__import_number(x, "int", path, null_ok = null_ok, desc = desc),
            boolean = schema_json_schema__import_boolean(null_ok = null_ok, desc = desc),
            null = schema_json_schema__import_null(desc = desc),
            object = schema_json_schema__import_object(x, path = path, ctx = ctx, desc = desc, ext = ext),
            array = schema_json_schema__import_array(x, path = path, ctx = ctx, null_ok = null_ok, desc = desc, ext = ext)
        ))
    }

    branches <- lapply(types, function(single_t) {
        sub_x <- schema_json_schema__filter_for_type(x, single_t)
        schema_json_schema__import_typed(
            x = sub_x,
            types = single_t,
            path = path,
            ctx = ctx,
            desc = NULL,
            ext = NULL
        )
    })

    SchemaNodeAnyCmpt(branches = branches, desc = desc)
}

schema_json_schema__import_combinator_branches <- function(x, keyword, path, ctx, enclosing_type) {
    raw_branches <- schema_json_schema__extract_array(x[[keyword]], keyword, path)
    if (!length(raw_branches)) {
        schema_json_schema__error(path, sprintf("Keyword `%s` must be a non-empty array.", keyword))
    }
    lapply(seq_along(raw_branches), function(i) {
        schema_json_schema__import_node(
            raw_branches[[i]],
            path = sprintf("%s$%s[%d]", path, keyword, i),
            ctx = ctx,
            root = FALSE,
            enclosing_type = enclosing_type
        )
    })
}

schema_json_schema__import_node <- function(x, path, ctx, root = FALSE, enclosing_type = NULL) {
    schema_json_schema__assert_schema_object(x, path)
    schema_json_schema__validate_keywords(x, path, root = root)

    desc <- schema_json_schema__extract_desc(x, path)
    ext <- if (ctx$extensions && "x-schemate" %in% names(x)) {
        schema_json_schema__validate_ext(x[["x-schemate"]], path, root = root)
    } else {
        NULL
    }

    if (!is.null(ext) && "check" %in% names(ext)) {
        return(schema_json_schema__import_with_ext_check(
            x = x,
            ext = ext,
            path = path,
            ctx = ctx,
            desc = desc
        ))
    }

    nms <- setdiff(names(x), c("$schema", "$defs", "description", "x-schemate", SCHEMA_JSON_SCHEMA_ANNOTATIONS))

    if (!length(nms)) {
        name_rule <- if (ctx$extensions && !is.null(ext) && "keys" %in% names(ext)) {
            schema_json_schema__decode_ext_keys(ext[["keys"]], path)
        } else {
            NULL
        }
        return(SchemaNodeLeaf(
            value = SchemaRuleCheck(kind = "vector", args = list(null.ok = TRUE)),
            name = name_rule,
            desc = desc
        ))
    }

    if ("$ref" %in% nms) {
        sibling_kw <- setdiff(nms, "$ref")
        if (length(sibling_kw)) {
            schema_json_schema__error(
                path,
                sprintf(
                    "`$ref` cannot be combined with sibling validation keyword(s): %s. Wrap in `allOf` instead.",
                    paste0("`", sibling_kw, "`", collapse = ", ")
                )
            )
        }
        ref <- schema_json_schema__parse_ref(x[["$ref"]], path, defs = ctx$defs)
        return(SchemaNodeRef(ref = ref, desc = desc))
    }

    types <- schema_json_schema__parse_types(x, path)

    type_specific_kw <- intersect(
        nms,
        c(
            SCHEMA_JSON_SCHEMA_STRING_KEYWORDS,
            SCHEMA_JSON_SCHEMA_NUMBER_KEYWORDS,
            SCHEMA_JSON_SCHEMA_OBJECT_KEYWORDS,
            SCHEMA_JSON_SCHEMA_ARRAY_KEYWORDS
        )
    )

    if (is.null(types) && length(type_specific_kw)) {
        if (!is.null(enclosing_type)) {
            types <- enclosing_type
        } else {
            schema_json_schema__error(
                path,
                sprintf(
                    "Type-specific keyword(s) %s require an explicit `type`.",
                    paste0("`", type_specific_kw, "`", collapse = ", ")
                )
            )
        }
    }

    has_const <- "const" %in% nms
    has_enum <- "enum" %in% nms
    has_combinators <- any(SCHEMA_JSON_SCHEMA_COMBINATOR_KEYWORDS %in% nms)
    base_only <- !has_combinators

    components <- list()

    if (has_const || has_enum || !is.null(types)) {
        if (has_const) {
            components[[length(components) + 1L]] <- schema_json_schema__import_const(
                x,
                types,
                path,
                desc = if (base_only && !has_enum && !length(type_specific_kw)) desc else NULL
            )
        }
        if (has_enum) {
            components[[length(components) + 1L]] <- schema_json_schema__import_enum(
                x,
                types,
                path,
                desc = if (base_only && !has_const && !length(type_specific_kw)) desc else NULL
            )
        }
        if ((!has_const && !has_enum) || length(type_specific_kw)) {
            components[[length(components) + 1L]] <- schema_json_schema__import_typed(
                x,
                types = types,
                path = path,
                ctx = ctx,
                desc = if (base_only && !has_const && !has_enum) desc else NULL,
                ext = ext
            )
        }
    }

    child_enclosing_type <- if (!is.null(types) && length(types) == 1L) types else enclosing_type

    if ("allOf" %in% nms) {
        branches <- schema_json_schema__import_combinator_branches(x, "allOf", path, ctx, child_enclosing_type)
        if (!length(components) && !any(c("anyOf", "oneOf", "not") %in% nms)) {
            return(SchemaNodeAllCmpt(branches = branches, desc = desc))
        }
        components <- c(components, branches)
    }

    if ("anyOf" %in% nms) {
        branches <- schema_json_schema__import_combinator_branches(x, "anyOf", path, ctx, child_enclosing_type)
        components[[length(components) + 1L]] <- SchemaNodeAnyCmpt(branches = branches)
    }

    if ("oneOf" %in% nms) {
        branches <- schema_json_schema__import_combinator_branches(x, "oneOf", path, ctx, child_enclosing_type)
        components[[length(components) + 1L]] <- SchemaNodeOneCmpt(branches = branches)
    }

    if ("not" %in% nms) {
        branch <- schema_json_schema__import_node(
            x[["not"]],
            path = paste0(path, "$not"),
            ctx = ctx,
            root = FALSE,
            enclosing_type = child_enclosing_type
        )
        components[[length(components) + 1L]] <- SchemaNodeNotCmpt(branch = branch)
    }

    if (length(components) == 1L) {
        node <- components[[1L]]
        if (!is.null(desc) && is.null(node@desc)) {
            node <- S7::set_props(node, desc = desc)
        }
        if (ctx$extensions && !is.null(ext) && "keys" %in% names(ext) && S7::S7_inherits(node, SchemaNodeLeaf)) {
            node <- S7::set_props(node, name = schema_json_schema__decode_ext_keys(ext[["keys"]], path))
        }
        return(node)
    }

    SchemaNodeAllCmpt(branches = components, desc = desc)
}

#' Import a JSON Schema (Draft 2020-12) document
#'
#' `from_json_schema()` converts a parsed JSON Schema (Draft 2020-12) R list
#' into a `SchemaDoc`. It accepts both lists parsed with
#' `jsonlite::fromJSON(..., simplifyVector = FALSE)` and hand-authored R lists.
#'
#' Unsupported Draft 2020-12 keywords (such as `format`, `if`/`then`/`else`,
#' `dependentRequired`, `unevaluatedProperties`, `contains`, `propertyNames`,
#' `multipleOf`, `exclusiveMinimum`, `exclusiveMaximum`, remote `$ref`, or
#' boolean schemas at node positions) raise an error rather than being silently
#' ignored. Pure documentation annotations (`title`, `$id`, `$comment`,
#' `default`, `examples`, `deprecated`, `readOnly`, `writeOnly`) are accepted
#' and ignored during validation, while `description` maps to node `desc`.
#'
#' @param x A parsed JSON Schema R list.
#' @param representation How JSON arrays are mapped into `schemate` checks:
#'   `"r"` (default) maps homogeneous scalar arrays to R atomic vector checks
#'   (`character`, `numeric`, `integerish`, `logical`, `subset`) and complex or
#'   tuple arrays to unnamed `list` containers; `"json"` maps all JSON arrays
#'   to unnamed `list` containers.
#' @param extensions Whether to honor `x-schemate` extension metadata when
#'   present (`TRUE`, default) for lossless round-tripping, or ignore
#'   `x-schemate` and import pure Draft 2020-12 semantics only (`FALSE`).
#' @param path Optional source path stored as runtime metadata on the returned
#'   `SchemaDoc`.
#'
#' @return A `SchemaDoc`.
#'
#' @examples
#' js <- list(
#'     `$schema` = "https://json-schema.org/draft/2020-12/schema",
#'     type = "object",
#'     required = c("id"),
#'     properties = list(
#'         id = list(type = "integer", minimum = 1L),
#'         tags = list(type = "array", items = list(type = "string"))
#'     ),
#'     additionalProperties = FALSE
#' )
#'
#' doc <- from_json_schema(js)
#' schema_validate(doc, list(id = 1L, tags = c("a", "b")), mode = "test")
#'
#' @export
from_json_schema <- function(x, representation = c("r", "json"), extensions = TRUE, path = NULL) {
    representation <- checkmate::matchArg(representation, c("r", "json"))
    checkmate::assert_flag(extensions)
    checkmate::assert_string(path, min.chars = 1L, null.ok = TRUE)

    schema_json_schema__assert_schema_object(x, "$")
    schema_json_schema__validate_keywords(x, "$", root = TRUE)

    if ("$schema" %in% names(x)) {
        schema_json_schema__assert_draft_2020_12(x[["$schema"]], "$")
    }

    version <- NULL
    if (extensions && "x-schemate" %in% names(x)) {
        root_ext <- schema_json_schema__validate_ext(x[["x-schemate"]], "$", root = TRUE)
        if ("version" %in% names(root_ext) && !is.null(root_ext[["version"]])) {
            version <- schema_json_schema__assert_string(root_ext[["version"]], "x-schemate$version", "$")
            if (!nzchar(version)) {
                schema_json_schema__error("$", "`x-schemate$version` must be a non-empty string.")
            }
        }
    }

    defs <- stats::setNames(list(), character())
    def_names <- character()
    if ("$defs" %in% names(x)) {
        raw_defs <- x[["$defs"]]
        if (!is.list(raw_defs) || (length(raw_defs) && !isTRUE(checkmate::check_names(names(raw_defs), type = "unique")))) {
            schema_json_schema__error("$`$defs`", "`$defs` must be a uniquely named object.")
        }
        def_names <- schema_utils__coalesce(names(raw_defs), character())
        if (any(grepl("/", def_names, fixed = TRUE))) {
            bad <- def_names[grepl("/", def_names, fixed = TRUE)][[1L]]
            schema_json_schema__error(
                "$`$defs`",
                sprintf("`$defs` name '%s' must not contain '/' because `SchemaDoc` forbids '/' in definition names.", bad)
            )
        }
    }

    ctx <- schema_json_schema__import_ctx(
        defs = def_names,
        representation = representation,
        extensions = extensions
    )

    if (length(def_names)) {
        raw_defs <- x[["$defs"]]
        defs <- stats::setNames(
            lapply(def_names, function(nm) {
                schema_json_schema__import_node(
                    raw_defs[[nm]],
                    path = sprintf("$`$defs`[['%s']]", nm),
                    ctx = ctx,
                    root = FALSE
                )
            }),
            def_names
        )
    }

    root_node <- schema_json_schema__import_node(
        x = x,
        path = "$",
        ctx = ctx,
        root = TRUE
    )

    SchemaDoc(
        version = version,
        path = path,
        root = root_node,
        defs = defs
    )
}
# }}}

# export: to_json_schema {{{
schema_json_schema__export_ctx <- function(representation = "r", extensions = TRUE) {
    ctx <- new.env(parent = emptyenv())
    ctx$representation <- representation
    ctx$extensions <- extensions
    ctx
}

schema_json_schema__export_error <- function(path, message) {
    stop(sprintf("Cannot export schema to pure JSON Schema at '%s':\n- %s", path, message), call. = FALSE)
}

schema_json_schema__values_equivalent <- function(a, b) {
    if (identical(a, b)) {
        return(TRUE)
    }
    if (is.numeric(a) && !is.logical(a) && is.numeric(b) && !is.logical(b)) {
        return(
            length(a) == length(b) &&
                identical(names(a), names(b)) &&
                identical(is.na(a), is.na(b)) &&
                all(a[!is.na(a)] == b[!is.na(b)])
        )
    }
    FALSE
}

schema_json_schema__arg_lists_equivalent <- function(a, b) {
    if (length(a) != length(b)) {
        return(FALSE)
    }
    if (!length(a)) {
        return(TRUE)
    }
    nms_a <- names(a)
    nms_b <- names(b)
    if (!setequal(nms_a, nms_b)) {
        return(FALSE)
    }
    for (nm in nms_a) {
        if (!schema_json_schema__values_equivalent(a[[nm]], b[[nm]])) {
            return(FALSE)
        }
    }
    TRUE
}

schema_json_schema__same_rule_check <- function(x, y) {
    if (!identical(x@kind, y@kind)) {
        return(FALSE)
    }
    ax <- schema_json_schema__normalize_check_args(x@kind, x@args)
    ay <- schema_json_schema__normalize_check_args(y@kind, y@args)
    schema_json_schema__arg_lists_equivalent(ax, ay)
}

schema_json_schema__same_rule_names <- function(x, y) {
    if (is.null(x) || is.null(y)) {
        return(is.null(x) && is.null(y))
    }
    ax <- schema_json_schema__normalize_names_args(x@args)
    ay <- schema_json_schema__normalize_names_args(y@args)
    schema_json_schema__arg_lists_equivalent(ax, ay)
}

schema_json_schema__encode_arg_value <- function(val, name, vector_args) {
    if (inherits(val, "POSIXct") && length(val) == 1L && !is.na(val)) {
        out <- list(
            `$schemate_type` = "POSIXct",
            epoch = sprintf("%a", as.numeric(val))
        )
        tz <- attr(val, "tzone", exact = TRUE)
        if (!is.null(tz)) {
            out$tzone <- tz
        }
        return(out)
    }
    if (inherits(val, "Date")) {
        val <- format(val, "%Y-%m-%d")
    }
    if (is.atomic(val) && !is.null(val) && length(val) > 0L) {
        has_special <- anyNA(val) || (is.numeric(val) && !is.logical(val) && any(!is.finite(val)))
        if (has_special && typeof(val) %in% c("character", "logical", "integer", "double")) {
            vals <- lapply(seq_along(val), function(i) {
                el <- val[[i]]
                if (is.double(el)) {
                    if (is.nan(el)) return("NaN")
                    if (is.na(el)) return("NA")
                    if (is.infinite(el)) return(if (el > 0) "Inf" else "-Inf")
                    return(el)
                }
                if (is.na(el)) return(NULL)
                el
            })
            return(list(`$schemate_type` = typeof(val), values = vals))
        }
    }
    if (name %in% vector_args) {
        return(schema_json_schema__as_json_array(val))
    }
    if (is.atomic(val) && !is.null(val) && length(val) != 1L) {
        return(schema_json_schema__as_json_array(val))
    }
    val
}

schema_json_schema__encode_ext_check <- function(rule) {
    out <- list(kind = rule@kind)
    args <- rule@args
    if (length(args)) {
        encoded <- stats::setNames(vector("list", length(args)), names(args))
        for (nm in names(args)) {
            encoded[[nm]] <- schema_json_schema__encode_arg_value(
                args[[nm]],
                nm,
                SCHEMA_JSON_SCHEMA_VECTOR_CHECK_ARGS
            )
        }
        out$args <- encoded
    }
    out
}

schema_json_schema__encode_ext_keys <- function(rule) {
    if (is.null(rule)) {
        return(FALSE)
    }
    args <- rule@args
    if (!length(args)) {
        return(schema_json_schema__empty_object())
    }
    encoded <- stats::setNames(vector("list", length(args)), names(args))
    for (nm in names(args)) {
        encoded[[nm]] <- schema_json_schema__encode_arg_value(
            args[[nm]],
            nm,
            SCHEMA_JSON_SCHEMA_VECTOR_NAMES_ARGS
        )
    }
    encoded
}

schema_json_schema__is_bounded_number <- function(args) {
    !is.null(args$lower) && is.finite(args$lower) && !is.null(args$upper) && is.finite(args$upper)
}

schema_json_schema__apply_length_bounds <- function(out, args, min_kw, max_kw, skip_max = FALSE) {
    if (!is.null(args$len)) {
        n <- schema_json_schema__to_safe_int(args$len)
        out[[min_kw]] <- n
        if (!skip_max) {
            out[[max_kw]] <- n
        }
    } else {
        if (!is.null(args$min.len)) {
            out[[min_kw]] <- schema_json_schema__to_safe_int(args$min.len)
        }
        if (!is.null(args$max.len) && !skip_max) {
            out[[max_kw]] <- schema_json_schema__to_safe_int(args$max.len)
        }
    }
    out
}

schema_json_schema__apply_string_args <- function(out, args) {
    if (!is.null(args$n.chars)) {
        n <- schema_json_schema__to_safe_int(args$n.chars)
        out$minLength <- n
        out$maxLength <- n
    } else {
        if (!is.null(args$min.chars)) {
            out$minLength <- schema_json_schema__to_safe_int(args$min.chars)
        }
        if (!is.null(args$max.chars)) {
            out$maxLength <- schema_json_schema__to_safe_int(args$max.chars)
        }
    }
    if (!is.null(args$pattern)) {
        out$pattern <- args$pattern
    }
    out
}

schema_json_schema__apply_number_args <- function(out, args, is_int) {
    if (!is.null(args$lower) && is.finite(args$lower)) {
        out$minimum <- if (is_int) schema_json_schema__to_safe_int(args$lower) else args$lower
    }
    if (!is.null(args$upper) && is.finite(args$upper)) {
        out$maximum <- if (is_int) schema_json_schema__to_safe_int(args$upper) else args$upper
    }
    out
}

schema_json_schema__choices_valid_json <- function(choices) {
    if (is.null(choices) || !length(choices) || !is.atomic(choices)) {
        return(FALSE)
    }
    if (!typeof(choices) %in% c("character", "integer", "double", "logical")) {
        return(FALSE)
    }
    if (anyNA(choices)) {
        return(FALSE)
    }
    if (is.numeric(choices) && !is.logical(choices) && any(!is.finite(choices))) {
        return(FALSE)
    }
    TRUE
}

schema_json_schema__choices_to_schema <- function(choices, path, extensions, kind) {
    if (!schema_json_schema__choices_valid_json(choices)) {
        if (!extensions) {
            schema_json_schema__export_error(
                path,
                sprintf(
                    "`%s` has empty, `NA`, non-finite, or unsupported `choices`, which cannot be exported as a valid JSON Schema `enum` when `extensions = FALSE`.",
                    kind
                )
            )
        }
        return(schema_json_schema__empty_object())
    }
    if (is.character(choices)) {
        return(list(type = "string", enum = schema_json_schema__as_json_array(choices)))
    }
    if (is.integer(choices)) {
        return(list(type = "integer", enum = schema_json_schema__as_json_array(choices)))
    }
    if (is.numeric(choices)) {
        return(list(type = "number", enum = schema_json_schema__as_json_array(choices)))
    }
    list(type = "boolean", enum = schema_json_schema__as_json_array(choices))
}

schema_json_schema__check_pure_args <- function(kind, norm_args, allowed_args, path, extensions) {
    if (extensions) {
        return(invisible(TRUE))
    }

    if (kind %in% SCHEMA_JSON_SCHEMA_NA_VECTOR_KINDS) {
        if (!("any.missing" %in% names(norm_args) && isFALSE(norm_args[["any.missing"]]))) {
            schema_json_schema__export_error(
                path,
                sprintf(
                    "Atomic vector check kind `%s` allows missing (`NA`) values (`any.missing = TRUE` by default); set `any.missing = FALSE` or use `extensions = TRUE`.",
                    kind
                )
            )
        }
    }

    if (kind %in% c("number", "numeric")) {
        if (!isTRUE(norm_args$finite) && !schema_json_schema__is_bounded_number(norm_args)) {
            schema_json_schema__export_error(
                path,
                sprintf(
                    "Check kind `%s` allows non-finite values (`Inf`/`-Inf`); set `finite = TRUE`, provide both finite `lower` and `upper`, or use `extensions = TRUE`.",
                    kind
                )
            )
        }
    }

    bad <- setdiff(names(norm_args), allowed_args)
    if (length(bad)) {
        schema_json_schema__export_error(
            path,
            sprintf(
                "Check kind `%s` has non-JSON-Schema argument(s) %s (forbidden when `extensions = FALSE`).",
                kind,
                paste0("`", bad, "`", collapse = ", ")
            )
        )
    }

    invisible(TRUE)
}

schema_json_schema__export_leaf_std <- function(node, path, ctx) {
    kind <- node@value@kind
    args <- schema_json_schema__normalize_check_args(kind, node@value@args)
    null_ok <- isTRUE(args$null.ok)
    extensions <- ctx$extensions
    representation <- ctx$representation

    if (!extensions && !is.null(node@name)) {
        schema_json_schema__export_error(
            path,
            sprintf("Non-container check kind `%s` cannot export `keys` in pure JSON Schema (`extensions = FALSE`).", kind)
        )
    }

    if (kind == "string") {
        schema_json_schema__check_pure_args(
            kind,
            args,
            c("min.chars", "max.chars", "n.chars", "pattern", "null.ok"),
            path,
            extensions
        )
        out <- list(type = if (null_ok) list("string", "null") else "string")
        return(schema_json_schema__apply_string_args(out, args))
    }

    if (kind %in% c("number", "int")) {
        allowed <- if (kind == "number") c("lower", "upper", "finite", "null.ok") else c("lower", "upper", "null.ok")
        schema_json_schema__check_pure_args(kind, args, allowed, path, extensions)
        js_type <- if (kind == "int") "integer" else "number"
        out <- list(type = if (null_ok) list(js_type, "null") else js_type)
        return(schema_json_schema__apply_number_args(out, args, is_int = identical(kind, "int")))
    }

    if (kind == "count") {
        schema_json_schema__check_pure_args(kind, args, c("positive", "null.ok"), path, extensions)
        return(list(
            type = if (null_ok) list("integer", "null") else "integer",
            minimum = if (isTRUE(args$positive)) 1L else 0L
        ))
    }

    if (kind == "flag") {
        schema_json_schema__check_pure_args(kind, args, c("null.ok"), path, extensions)
        return(list(type = if (null_ok) list("boolean", "null") else "boolean"))
    }

    if (kind == "true") {
        schema_json_schema__check_pure_args(kind, args, character(), path, extensions)
        return(list(type = "boolean", const = TRUE))
    }

    if (kind == "false") {
        schema_json_schema__check_pure_args(kind, args, character(), path, extensions)
        return(list(type = "boolean", const = FALSE))
    }

    if (kind == "null") {
        schema_json_schema__check_pure_args(kind, args, character(), path, extensions)
        return(list(type = "null"))
    }

    if (kind == "choice") {
        schema_json_schema__check_pure_args(kind, args, c("choices", "null.ok", "fmatch"), path, extensions)
        choices <- args$choices
        if (is.character(choices) && null_ok && schema_json_schema__choices_valid_json(choices)) {
            return(list(
                type = list("string", "null"),
                enum = c(schema_json_schema__as_json_array(choices), list(NULL))
            ))
        }
        base <- schema_json_schema__choices_to_schema(choices, path, extensions, "choice")
        if (null_ok) {
            return(list(anyOf = list(base, list(type = "null"))))
        }
        return(base)
    }

    if (kind == "vector" && isTRUE(null_ok) && setequal(names(args), "null.ok")) {
        return(schema_json_schema__empty_object())
    }

    if (kind %in% SCHEMA_JSON_SCHEMA_ATOMIC_VECTOR_KINDS) {
        if (kind %in% c("integer", "double") && !extensions) {
            schema_json_schema__export_error(
                path,
                sprintf(
                    "Check kind `%s` enforces strict R storage mode and cannot be faithfully exported when `extensions = FALSE`; use `%s` or `extensions = TRUE`.",
                    kind,
                    if (kind == "integer") "integerish" else "numeric"
                )
            )
        }
        if (identical(representation, "json") && !extensions) {
            schema_json_schema__export_error(
                path,
                sprintf(
                    "Atomic vector check kind `%s` cannot be exported in `representation = \"json\"` with `extensions = FALSE`.",
                    kind
                )
            )
        }

        if (kind == "subset") {
            schema_json_schema__check_pure_args(kind, args, c("choices", "empty.ok", "fmatch"), path, extensions)
            if (!is.character(args$choices) && !extensions) {
                schema_json_schema__export_error(
                    path,
                    "`subset` with non-character `choices` cannot be faithfully exported when `extensions = FALSE` (it would re-import as an unnamed list rather than an atomic vector); use `extensions = TRUE`."
                )
            }
            item_schema <- schema_json_schema__choices_to_schema(args$choices, path, extensions, "subset")
            out <- list(type = "array", items = item_schema)
            if ("empty.ok" %in% names(args) && isFALSE(args$empty.ok)) {
                out$minItems <- 1L
            }
            return(out)
        }

        allowed_vec <- c("any.missing", "len", "min.len", "max.len", "unique", "null.ok")
        if (kind == "character") {
            allowed_vec <- c(allowed_vec, "min.chars", "max.chars", "n.chars", "pattern")
        } else if (kind %in% c("numeric", "double")) {
            allowed_vec <- c(allowed_vec, "lower", "upper", "finite")
        } else if (kind %in% c("integerish", "integer")) {
            allowed_vec <- c(allowed_vec, "lower", "upper")
        }

        schema_json_schema__check_pure_args(kind, args, allowed_vec, path, extensions)

        item_type <- switch(
            kind,
            character = "string",
            numeric = "number",
            double = "number",
            integerish = "integer",
            integer = "integer",
            logical = "boolean"
        )
        items <- list(type = item_type)

        if (kind == "character") {
            items <- schema_json_schema__apply_string_args(items, args)
        } else if (kind %in% c("numeric", "double", "integerish", "integer")) {
            items <- schema_json_schema__apply_number_args(items, args, is_int = kind %in% c("integerish", "integer"))
        }

        out <- list(type = if (null_ok) list("array", "null") else "array")
        out <- schema_json_schema__apply_length_bounds(out, args, "minItems", "maxItems")
        if (isTRUE(args$unique)) {
            out$uniqueItems <- TRUE
        }
        out$items <- items
        return(out)
    }

    if (!extensions) {
        schema_json_schema__export_error(
            path,
            sprintf("Check kind `%s` is R-specific and cannot be exported when `extensions = FALSE`.", kind)
        )
    }

    if (kind == "factor") {
        items <- list(type = "string")
        if (!is.null(args$levels) && is.character(args$levels)) {
            items$enum <- schema_json_schema__as_json_array(args$levels)
        }
        base <- list(type = "array", items = items)
        base <- schema_json_schema__apply_length_bounds(base, args, "minItems", "maxItems")
        if (null_ok) {
            return(list(anyOf = list(base, list(type = "null"))))
        }
        return(base)
    }

    if (kind %in% c("date", "posixct")) {
        base <- list(type = "array", items = list(type = "string"))
        if (null_ok) {
            return(list(anyOf = list(base, list(type = "null"))))
        }
        return(base)
    }

    if (kind %in% c("complex", "raw", "matrix", "array", "atomic", "atomic_vector", "vector")) {
        return(list(type = if (null_ok) list("array", "null") else "array"))
    }

    if (kind %in% c("r6", "environment")) {
        return(list(type = if (null_ok) list("object", "null") else "object"))
    }

    schema_json_schema__empty_object()
}

schema_json_schema__export_leaf <- function(node, path, ctx) {
    std <- schema_json_schema__export_leaf_std(node, path, ctx)

    if (ctx$extensions) {
        probe_ctx <- schema_json_schema__import_ctx(
            defs = character(),
            representation = ctx$representation,
            extensions = FALSE
        )
        re <- tryCatch(
            schema_json_schema__import_node(x = std, path = "$", ctx = probe_ctx, root = FALSE),
            error = function(e) NULL
        )

        ext <- list()
        same_check <- !is.null(re) &&
            S7::S7_inherits(re, SchemaNodeLeaf) &&
            schema_json_schema__same_rule_check(re@value, node@value)
        same_keys <- !is.null(re) &&
            S7::S7_inherits(re, SchemaNodeLeaf) &&
            schema_json_schema__same_rule_names(re@name, node@name)

        if (!same_check) {
            ext$check <- schema_json_schema__encode_ext_check(node@value)
        }
        if (!same_keys) {
            ext$keys <- schema_json_schema__encode_ext_keys(node@name)
        }
        if (length(ext)) {
            std[["x-schemate"]] <- ext
        }
    }

    schema_utils__as_list_add_desc(std, node)
}

schema_json_schema__export_container <- function(node, path, ctx) {
    kind <- node@value@kind
    args <- schema_json_schema__normalize_check_args(kind, node@value@args)
    null_ok <- isTRUE(args$null.ok)
    extensions <- ctx$extensions
    representation <- ctx$representation

    if (!identical(kind, "list") && !extensions) {
        schema_json_schema__export_error(
            path,
            sprintf("Container check kind `%s` is R-specific and cannot be exported when `extensions = FALSE`.", kind)
        )
    }

    name_args <- if (is.null(node@name)) list() else schema_json_schema__normalize_names_args(node@name@args)
    raw_name_args <- if (is.null(node@name)) list() else node@name@args
    name_type <- if (is.null(node@name)) NULL else node@name@args$type

    has_children <- length(node@exact) || length(node@patterns) || length(node@positions) || !is.null(node@rest)
    is_unnamed <- identical(name_type, "unnamed")
    is_bare_list <- identical(kind, "list") && is.null(node@name) && !has_children

    # 1. Bare `list` (no keys, no children)
    if (is_bare_list) {
        if (!extensions) {
            schema_json_schema__export_error(
                path,
                "Bare `list` without `keys` or child constraints cannot be faithfully exported when `extensions = FALSE` (partially named R lists differ from `type: [\"object\", \"array\"]`)."
            )
        }
        std <- list(type = if (null_ok) list("object", "array", "null") else list("object", "array"))
        std <- schema_json_schema__apply_length_bounds(std, args, "minProperties", "maxProperties")
        std <- schema_json_schema__apply_length_bounds(std, args, "minItems", "maxItems")
        std[["x-schemate"]] <- list(
            check = schema_json_schema__encode_ext_check(node@value),
            keys = FALSE
        )
        return(schema_utils__as_list_add_desc(std, node))
    }

    # 2. Unnamed array container
    if (is_unnamed) {
        schema_json_schema__check_pure_args(kind, args, c("len", "min.len", "max.len", "null.ok"), path, extensions)
        bad_key_args <- setdiff(names(raw_name_args), "type")
        if (!extensions && length(bad_key_args)) {
            schema_json_schema__export_error(
                path,
                sprintf(
                    "Unnamed array container cannot export `keys` argument(s) %s when `extensions = FALSE`.",
                    paste0("`", bad_key_args, "`", collapse = ", ")
                )
            )
        }

        core <- list(type = "array")
        n_pos <- length(node@positions)
        use_items_false <- n_pos > 0L &&
            is.null(node@rest) &&
            is.null(args$len) &&
            !is.null(args$max.len) &&
            schema_json_schema__is_whole_number(args$max.len) &&
            round(args$max.len) == n_pos

        core <- schema_json_schema__apply_length_bounds(core, args, "minItems", "maxItems", skip_max = use_items_false)
        if (n_pos > 0L) {
            core$prefixItems <- lapply(seq_len(n_pos), function(i) {
                schema_json_schema__export_node(
                    node@positions[[i]],
                    path = sprintf("%s$positions[%d]", path, i),
                    ctx = ctx
                )
            })
        }
        if (use_items_false) {
            core$items <- FALSE
        } else if (!is.null(node@rest)) {
            core$items <- schema_json_schema__export_node(
                node@rest,
                path = paste0(path, "$rest"),
                ctx = ctx
            )
        }

        would_become_atomic <- FALSE
        if (identical(representation, "r") && !n_pos && !is.null(core$items) && is.list(core$items)) {
            probe <- list(type = "array", items = core$items)
            probe_res <- tryCatch(
                schema_json_schema__try_atomic_array(
                    x = probe,
                    path = "$",
                    null_ok = FALSE,
                    desc = NULL,
                    min_items = NULL,
                    max_items = NULL,
                    unique_items = FALSE,
                    extensions = extensions
                ),
                error = function(e) NULL
            )
            would_become_atomic <- !is.null(probe_res)
        }

        if (!extensions && would_become_atomic) {
            schema_json_schema__export_error(
                path,
                "Unnamed `list` with homogeneous scalar `rest` cannot be exported in `representation = \"r\"` with `extensions = FALSE` because it would re-import as an atomic vector; use `representation = \"json\"` or `extensions = TRUE`."
            )
        }

        std <- if (null_ok) {
            list(anyOf = list(core, list(type = "null")))
        } else {
            core
        }

        if (extensions) {
            expected_val_args <- list()
            if (!is.null(core$minItems)) expected_val_args$min.len <- core$minItems
            if (use_items_false) {
                expected_val_args$max.len <- n_pos
            } else if (!is.null(core$maxItems)) {
                expected_val_args$max.len <- core$maxItems
            }
            expected_val <- SchemaRuleCheck(kind = "list", args = expected_val_args)
            expected_name <- SchemaRuleNames(args = list(type = "unnamed"))

            ext <- list()
            if (null_ok || would_become_atomic || !schema_json_schema__same_rule_check(expected_val, node@value)) {
                ext$check <- schema_json_schema__encode_ext_check(node@value)
            }
            if (!schema_json_schema__same_rule_names(expected_name, node@name)) {
                ext$keys <- schema_json_schema__encode_ext_keys(node@name)
            }
            if (length(ext)) {
                std[["x-schemate"]] <- ext
            }
        }

        return(schema_utils__as_list_add_desc(std, node))
    }

    # 3. Named object container (list / data_frame / data_table / tibble)
    if (identical(kind, "list")) {
        schema_json_schema__check_pure_args(kind, args, c("len", "min.len", "max.len", "null.ok"), path, extensions)
    }

    prop_list <- list()
    groups_ext <- list()
    for (binding in node@exact) {
        keys <- binding@keys
        if (length(keys) > 1L) {
            groups_ext[[length(groups_ext) + 1L]] <- schema_json_schema__as_json_array(keys)
        }
        for (k in keys) {
            prop_list[[k]] <- schema_json_schema__export_node(
                binding@target,
                path = paste0(path, "$", k),
                ctx = ctx
            )
        }
    }
    declared_fields <- schema_utils__coalesce(names(prop_list), character())

    if (!extensions && is.null(node@name)) {
        schema_json_schema__export_error(
            path,
            "Keyed container with `keys = NULL` cannot be faithfully exported when `extensions = FALSE` (re-importing `type: \"object\"` adds `keys$type = \"named\"`, which rejects unnamed `list()`); set `keys = list(type = \"named\")` or use `extensions = TRUE`."
        )
    }

    if (!extensions && null_ok && !is.null(node@name)) {
        schema_json_schema__export_error(
            path,
            "Named container with `null.ok = TRUE` and non-NULL `keys` cannot be faithfully exported when `extensions = FALSE` (`check_names()` rejects `NULL`, whereas `anyOf: [object, null]` accepts `NULL`); use `any(object, null)` or `extensions = TRUE`."
        )
    }

    if (!extensions && !is.null(node@name)) {
        bad_key_args <- setdiff(names(name_args), c("type", "must.include", "subset.of"))
        if (length(bad_key_args)) {
            schema_json_schema__export_error(
                path,
                sprintf(
                    "Non-JSON-Schema `keys` argument(s) %s cannot be exported when `extensions = FALSE`.",
                    paste0("`", bad_key_args, "`", collapse = ", ")
                )
            )
        }
        if (!is.null(raw_name_args$type) && !identical(raw_name_args$type, "named")) {
            schema_json_schema__export_error(
                path,
                sprintf("`keys$type = '%s'` cannot be exported when `extensions = FALSE`.", raw_name_args$type)
            )
        }
        if ("subset.of" %in% names(raw_name_args)) {
            if (length(node@patterns) || !is.null(node@rest)) {
                schema_json_schema__export_error(
                    path,
                    "`keys$subset.of` combined with `patterns` or `rest` cannot be exported when `extensions = FALSE`."
                )
            }
            if (!setequal(raw_name_args$subset.of, declared_fields)) {
                schema_json_schema__export_error(
                    path,
                    "`keys$subset.of` does not match declared properties and cannot be exported as `additionalProperties: false` when `extensions = FALSE`."
                )
            }
        }
    }

    core <- list(type = "object")
    if (identical(kind, "list")) {
        core <- schema_json_schema__apply_length_bounds(core, args, "minProperties", "maxProperties")
    }

    req <- NULL
    if ("must.include" %in% names(raw_name_args) && length(raw_name_args$must.include)) {
        req <- raw_name_args$must.include
    } else if ("identical.to" %in% names(raw_name_args) && length(raw_name_args$identical.to)) {
        req <- raw_name_args$identical.to
    } else if ("permutation.of" %in% names(raw_name_args) && length(raw_name_args$permutation.of)) {
        req <- raw_name_args$permutation.of
    }
    if (!is.null(req) && length(req)) {
        core$required <- schema_json_schema__as_json_array(req)
    }

    if (length(prop_list)) {
        core$properties <- prop_list
    }

    if (length(node@patterns)) {
        core$patternProperties <- stats::setNames(
            lapply(node@patterns, function(binding) {
                schema_json_schema__export_node(
                    binding@target,
                    path = paste0(path, "$patterns$", binding@pattern),
                    ctx = ctx
                )
            }),
            vapply(node@patterns, function(binding) binding@pattern, character(1L))
        )
    }

    add_props_false <- FALSE
    if (!is.null(node@rest)) {
        core$additionalProperties <- schema_json_schema__export_node(
            node@rest,
            path = paste0(path, "$rest"),
            ctx = ctx
        )
    } else if (!length(node@patterns)) {
        exact_set <- if ("subset.of" %in% names(raw_name_args)) {
            raw_name_args$subset.of
        } else if ("identical.to" %in% names(raw_name_args)) {
            raw_name_args$identical.to
        } else if ("permutation.of" %in% names(raw_name_args)) {
            raw_name_args$permutation.of
        } else {
            NULL
        }
        if (!is.null(exact_set) && setequal(exact_set, declared_fields)) {
            core$additionalProperties <- FALSE
            add_props_false <- TRUE
        }
    }

    std <- if (null_ok) {
        list(anyOf = list(core, list(type = "null")))
    } else {
        core
    }

    if (extensions) {
        expected_val_args <- list()
        if (!is.null(core$minProperties)) expected_val_args$min.len <- core$minProperties
        if (!is.null(core$maxProperties)) expected_val_args$max.len <- core$maxProperties
        expected_val <- SchemaRuleCheck(kind = "list", args = expected_val_args)

        expected_keys_args <- list(type = "named")
        if (!is.null(req) && length(req)) {
            expected_keys_args$must.include <- req
        }
        if (add_props_false) {
            expected_keys_args$subset.of <- declared_fields
        }
        expected_name <- SchemaRuleNames(args = expected_keys_args)

        ext <- list()
        if (null_ok || !schema_json_schema__same_rule_check(expected_val, node@value)) {
            ext$check <- schema_json_schema__encode_ext_check(node@value)
        }
        if (!schema_json_schema__same_rule_names(expected_name, node@name)) {
            ext$keys <- schema_json_schema__encode_ext_keys(node@name)
        }
        if (length(groups_ext)) {
            ext$groups <- groups_ext
        }
        if (length(ext)) {
            std[["x-schemate"]] <- ext
        }
    }

    schema_utils__as_list_add_desc(std, node)
}

schema_json_schema__export_nary <- function(node, keyword, path_seg, path, ctx) {
    branches <- lapply(seq_along(node@branches), function(i) {
        schema_json_schema__export_node(
            node@branches[[i]],
            path = sprintf("%s$%s[%d]", path, path_seg, i),
            ctx = ctx
        )
    })
    out <- stats::setNames(list(branches), keyword)
    schema_utils__as_list_add_desc(out, node)
}

schema_json_schema__export_node <- S7::new_generic(
    "schema_json_schema__export_node",
    "node",
    function(node, path, ctx) S7::S7_dispatch()
)

S7::method(schema_json_schema__export_node, SchemaNodeLeaf) <- function(node, path, ctx) {
    schema_json_schema__export_leaf(node, path, ctx)
}

S7::method(schema_json_schema__export_node, SchemaNodeContainer) <- function(node, path, ctx) {
    schema_json_schema__export_container(node, path, ctx)
}

S7::method(schema_json_schema__export_node, SchemaNodeRef) <- function(node, path, ctx) {
    def_name <- schema_flat__ref_name(node@ref)
    ref_uri <- paste0("#/$defs/", schema_json_schema__escape_pointer_token(def_name))
    schema_utils__as_list_add_desc(list(`$ref` = ref_uri), node)
}

S7::method(schema_json_schema__export_node, SchemaNodeAllCmpt) <- function(node, path, ctx) {
    schema_json_schema__export_nary(node, "allOf", "all", path, ctx)
}

S7::method(schema_json_schema__export_node, SchemaNodeAllFlat) <- function(node, path, ctx) {
    schema_json_schema__export_nary(node, "allOf", "all", path, ctx)
}

S7::method(schema_json_schema__export_node, SchemaNodeAnyCmpt) <- function(node, path, ctx) {
    schema_json_schema__export_nary(node, "anyOf", "any", path, ctx)
}

S7::method(schema_json_schema__export_node, SchemaNodeAnyFlat) <- function(node, path, ctx) {
    schema_json_schema__export_nary(node, "anyOf", "any", path, ctx)
}

S7::method(schema_json_schema__export_node, SchemaNodeOneCmpt) <- function(node, path, ctx) {
    schema_json_schema__export_nary(node, "oneOf", "one", path, ctx)
}

S7::method(schema_json_schema__export_node, SchemaNodeOneFlat) <- function(node, path, ctx) {
    schema_json_schema__export_nary(node, "oneOf", "one", path, ctx)
}

S7::method(schema_json_schema__export_node, SchemaNodeNot) <- function(node, path, ctx) {
    branch <- schema_json_schema__export_node(node@branch, path = paste0(path, "$not"), ctx = ctx)
    schema_utils__as_list_add_desc(list(not = branch), node)
}

S7::method(schema_json_schema__export_node, S7::class_any) <- function(node, path, ctx) {
    schema_json_schema__export_error(path, "Unsupported schema node class.")
}

schema_json_schema__export_root <- S7::new_generic(
    "schema_json_schema__export_root",
    "x",
    function(x) S7::S7_dispatch()
)

S7::method(schema_json_schema__export_root, SchemaDoc) <- function(x) {
    list(version = x@version, defs = x@defs, root = x@root)
}

S7::method(schema_json_schema__export_root, SchemaFlat) <- function(x) {
    list(version = x@version, defs = list(), root = x@root)
}

S7::method(schema_json_schema__export_root, SchemaNode) <- function(x) {
    list(version = NULL, defs = list(), root = x)
}

S7::method(schema_json_schema__export_root, S7::class_any) <- function(x) {
    stop("`x` must be a `SchemaDoc`, `SchemaFlat`, or `SchemaNode`.", call. = FALSE)
}

#' Export a schemate schema to JSON Schema (Draft 2020-12)
#'
#' `to_json_schema()` converts a `SchemaDoc`, `SchemaFlat`, or `SchemaNode` into
#' a JSON Schema (Draft 2020-12) R list ready for serialization with
#' `jsonlite::toJSON(..., auto_unbox = TRUE, null = "null")` or
#' [schema_write()].
#'
#' All JSON-array fields (`required`, `enum`, multi-type `type`, `allOf`,
#' `anyOf`, `oneOf`, `prefixItems`, and `x-schemate` arrays) are returned as
#' unnamed lists so that `jsonlite::toJSON(..., auto_unbox = TRUE)` never
#' unboxes single-element arrays.
#'
#' When `extensions = TRUE` (default), `x-schemate` extension metadata is
#' emitted only on nodes where pure Draft 2020-12 alone cannot losslessly
#' round-trip the `schemate` schema (zero-noise policy). When
#' `extensions = FALSE`, no `x-schemate` keys are emitted and any R-specific
#' check kind or non-JSON-Schema validation argument raises an error.
#'
#' @param x A `SchemaDoc`, `SchemaFlat`, or `SchemaNode`.
#' @param representation How R atomic vector checks are exported: `"r"`
#'   (default) exports them as standard JSON Schema arrays (`type: "array"`
#'   with scalar `items`); `"json"` treats arrays as unnamed lists and either
#'   attaches `x-schemate` (`extensions = TRUE`) or errors
#'   (`extensions = FALSE`) on atomic vector checks.
#' @param extensions Whether to emit on-demand `x-schemate` metadata for
#'   lossless round-tripping (`TRUE`, default), or require strict pure
#'   Draft 2020-12 output (`FALSE`).
#' @param id Optional `$id` URI string for the root JSON Schema document.
#' @param title Optional `title` string for the root JSON Schema document.
#' @param schema Optional `$schema` URI string. Defaults to
#'   `"https://json-schema.org/draft/2020-12/schema"`; pass `NULL` to omit
#'   `$schema`.
#'
#' @return A named R list representing a Draft 2020-12 JSON Schema document.
#'
#' @examples
#' doc <- schema_doc(list(
#'     check = list(kind = "list"),
#'     keys = list(type = "named", must.include = "id", subset.of = c("id", "tags")),
#'     fields = list(
#'         id = list(check = list(kind = "int", lower = 1L)),
#'         tags = list(check = list(kind = "character", any.missing = FALSE))
#'     )
#' ))
#'
#' to_json_schema(doc)
#'
#' @export
to_json_schema <- function(
    x,
    representation = c("r", "json"),
    extensions = TRUE,
    id = NULL,
    title = NULL,
    schema = "https://json-schema.org/draft/2020-12/schema"
) {
    representation <- checkmate::matchArg(representation, c("r", "json"))
    checkmate::assert_flag(extensions)
    checkmate::assert_string(id, min.chars = 1L, null.ok = TRUE)
    checkmate::assert_string(title, min.chars = 1L, null.ok = TRUE)
    checkmate::assert_string(schema, min.chars = 1L, null.ok = TRUE)

    parts <- schema_json_schema__export_root(x)
    version <- parts$version
    defs <- parts$defs
    root <- parts$root

    ctx <- schema_json_schema__export_ctx(
        representation = representation,
        extensions = extensions
    )

    root_body <- schema_json_schema__export_node(node = root, path = "$", ctx = ctx)

    root_desc <- NULL
    if ("description" %in% names(root_body)) {
        root_desc <- root_body[["description"]]
        root_body[["description"]] <- NULL
    }

    root_ext <- NULL
    if ("x-schemate" %in% names(root_body)) {
        root_ext <- root_body[["x-schemate"]]
        root_body[["x-schemate"]] <- NULL
    }

    if (extensions && !is.null(version)) {
        if (is.null(root_ext)) {
            root_ext <- list(version = version)
        } else {
            root_ext <- c(list(version = version), root_ext)
        }
    }

    out <- list()
    if (!is.null(schema)) {
        out[["$schema"]] <- schema
    }
    if (!is.null(id)) {
        out[["$id"]] <- id
    }
    if (!is.null(title)) {
        out[["title"]] <- title
    }
    if (!is.null(root_desc)) {
        out[["description"]] <- root_desc
    }
    if (length(defs)) {
        out[["$defs"]] <- stats::setNames(
            lapply(names(defs), function(nm) {
                schema_json_schema__export_node(
                    node = defs[[nm]],
                    path = sprintf("$`$defs`[['%s']]", nm),
                    ctx = ctx
                )
            }),
            names(defs)
        )
    }

    out <- c(out, root_body)
    if (!is.null(root_ext) && length(root_ext)) {
        out[["x-schemate"]] <- root_ext
    }

    if (!length(out)) {
        return(schema_json_schema__empty_object())
    }

    out
}
# }}}

# vim: fdm=marker :
