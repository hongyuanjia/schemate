#' @include schema-doc.R
#' @include schema-flat.R
#' @include schema-json-schema.R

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
    ax <- schema_utils__normalize_check_args(x@kind, x@args)
    ay <- schema_utils__normalize_check_args(y@kind, y@args)
    schema_json_schema__arg_lists_equivalent(ax, ay)
}

SCHEMA_JSON_SCHEMA_SET_NAMES_ARGS <- c("subset.of", "must.include", "disjunct.from", "permutation.of")

schema_json_schema__same_rule_names <- function(x, y) {
    if (is.null(x) || is.null(y)) {
        return(is.null(x) && is.null(y))
    }
    ax <- schema_utils__normalize_names_args(x@args)
    ay <- schema_utils__normalize_names_args(y@args)
    if (length(ax) != length(ay)) {
        return(FALSE)
    }
    if (!length(ax)) {
        return(TRUE)
    }
    nms_x <- names(ax)
    nms_y <- names(ay)
    if (!setequal(nms_x, nms_y)) {
        return(FALSE)
    }
    for (nm in nms_x) {
        vx <- ax[[nm]]
        vy <- ay[[nm]]
        if (nm %in% SCHEMA_JSON_SCHEMA_SET_NAMES_ARGS && is.character(vx) && is.character(vy)) {
            if (anyNA(vx) || anyNA(vy) || length(vx) != length(vy) || !setequal(vx, vy)) {
                return(FALSE)
            }
        } else if (!schema_json_schema__values_equivalent(vx, vy)) {
            return(FALSE)
        }
    }
    TRUE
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

schema_json_schema__resolve_bounds <- function(exact, min_val, max_val, names_label, path, extensions) {
    mins <- c(exact, min_val)
    maxs <- c(exact, max_val)
    eff_min <- if (length(mins)) max(mins) else NULL
    eff_max <- if (length(maxs)) min(maxs) else NULL

    if (!is.null(eff_min) && !is.null(eff_max) && eff_min > eff_max) {
        if (!extensions) {
            schema_json_schema__export_error(
                path,
                sprintf(
                    "Contradictory %s bounds (effective minimum %s > maximum %s) cannot be faithfully exported when `extensions = FALSE`.",
                    names_label,
                    eff_min,
                    eff_max
                )
            )
        }
        return(list(min = NULL, max = NULL))
    }

    list(
        min = if (!is.null(eff_min)) schema_json_schema__to_safe_int(eff_min) else NULL,
        max = if (!is.null(eff_max)) schema_json_schema__to_safe_int(eff_max) else NULL
    )
}

schema_json_schema__apply_length_bounds <- function(out, args, min_kw, max_kw, path, extensions, skip_max = FALSE) {
    bounds <- schema_json_schema__resolve_bounds(
        exact = args$len,
        min_val = args$min.len,
        max_val = args$max.len,
        names_label = "`len`/`min.len`/`max.len`",
        path = path,
        extensions = extensions
    )
    if (!is.null(bounds$min)) {
        out[[min_kw]] <- bounds$min
    }
    if (!is.null(bounds$max) && !skip_max) {
        out[[max_kw]] <- bounds$max
    }
    out
}

schema_json_schema__apply_string_args <- function(out, args, path, extensions) {
    bounds <- schema_json_schema__resolve_bounds(
        exact = args$n.chars,
        min_val = args$min.chars,
        max_val = args$max.chars,
        names_label = "`n.chars`/`min.chars`/`max.chars`",
        path = path,
        extensions = extensions
    )
    if (!is.null(bounds$min)) {
        out$minLength <- bounds$min
    }
    if (!is.null(bounds$max)) {
        out$maxLength <- bounds$max
    }
    if (!is.null(args$pattern)) {
        out$pattern <- args$pattern
    }
    out
}

schema_json_schema__apply_number_args <- function(out, args, is_int, path = "$", extensions = TRUE) {
    for (pair in list(c("lower", "minimum"), c("upper", "maximum"))) {
        arg_nm <- pair[[1L]]
        kw_nm <- pair[[2L]]
        val <- args[[arg_nm]]
        if (is.null(val)) {
            next
        }
        # Infinite numeric bounds represent unbounded sides in checkmate and map
        # to omitted JSON Schema `minimum`/`maximum`.
        if (schema_utils__is_allowed_numeric_class(val) && checkmate::test_number(val) && !is.finite(val)) {
            next
        }
        # Reject non-finite/non-numeric bounds (e.g. `integer64`, `Date`) in pure
        # export; under `extensions = TRUE`, omit the invalid standard keyword so
        # `x-schemate` preserves the original rule without emitting invalid JSON.
        if (!schema_utils__is_finite_number(val)) {
            if (!extensions) {
                schema_json_schema__export_error(
                    path,
                    sprintf(
                        "Bound `%s` of class `%s` cannot be exported as a JSON number.",
                        arg_nm,
                        paste(class(val), collapse = "/")
                    )
                )
            }
            next
        }
        # Strip attributes (e.g. `AsIs` from `I()`) so jsonlite never boxes the bound as a JSON array.
        plain_val <- as.double(if (is.object(val)) unclass(val) else val)
        out[[kw_nm]] <- if (is_int) schema_json_schema__to_safe_int(plain_val) else plain_val
    }
    out
}

schema_json_schema__first_key_set <- function(raw_name_args, fields, non_empty = FALSE) {
    for (field in fields) {
        if (field %in% names(raw_name_args)) {
            val <- raw_name_args[[field]]
            if (!non_empty || length(val)) {
                return(val)
            }
        }
    }
    NULL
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
    args <- schema_utils__normalize_check_args(kind, node@value@args)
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
        return(schema_json_schema__apply_string_args(out, args, path, extensions))
    }

    if (kind %in% c("number", "int")) {
        allowed <- if (kind == "number") c("lower", "upper", "finite", "null.ok") else c("lower", "upper", "null.ok")
        schema_json_schema__check_pure_args(kind, args, allowed, path, extensions)
        js_type <- if (kind == "int") "integer" else "number"
        out <- list(type = if (null_ok) list(js_type, "null") else js_type)
        return(schema_json_schema__apply_number_args(
            out,
            args,
            is_int = identical(kind, "int"),
            path = path,
            extensions = extensions
        ))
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
            items <- schema_json_schema__apply_string_args(items, args, path, extensions)
        } else if (kind %in% c("numeric", "double", "integerish", "integer")) {
            items <- schema_json_schema__apply_number_args(
                items,
                args,
                is_int = kind %in% c("integerish", "integer"),
                path = path,
                extensions = extensions
            )
        }

        out <- list(type = if (null_ok) list("array", "null") else "array")
        out <- schema_json_schema__apply_length_bounds(out, args, "minItems", "maxItems", path, extensions)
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
        base <- schema_json_schema__apply_length_bounds(base, args, "minItems", "maxItems", path, extensions)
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
    args <- schema_utils__normalize_check_args(kind, node@value@args)
    null_ok <- isTRUE(args$null.ok)
    extensions <- ctx$extensions
    representation <- ctx$representation

    if (!identical(kind, "list") && !extensions) {
        schema_json_schema__export_error(
            path,
            sprintf("Container check kind `%s` is R-specific and cannot be exported when `extensions = FALSE`.", kind)
        )
    }

    name_args <- if (is.null(node@name)) list() else schema_utils__normalize_names_args(node@name@args)
    raw_name_args <- if (is.null(node@name)) list() else node@name@args
    name_type <- schema_spec__name_type(node@name)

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
        std <- schema_json_schema__apply_length_bounds(std, args, "minProperties", "maxProperties", path, extensions)
        std <- schema_json_schema__apply_length_bounds(std, args, "minItems", "maxItems", path, extensions)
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
            (is.null(args$min.len) || args$min.len <= args$max.len) &&
            schema_json_schema__is_whole_number(args$max.len) &&
            round(args$max.len) == n_pos

        core <- schema_json_schema__apply_length_bounds(
            core,
            args,
            "minItems",
            "maxItems",
            path,
            extensions,
            skip_max = use_items_false
        )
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
            probe_ctx <- schema_json_schema__import_ctx(
                defs = character(),
                representation = "r",
                extensions = extensions
            )
            probe_res <- tryCatch(
                schema_json_schema__try_atomic_array(
                    x = list(type = "array", items = core$items),
                    path = "$",
                    ctx = probe_ctx,
                    bounds = list(min = NULL, max = NULL, unique = FALSE)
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

    pat_names <- if (length(node@patterns)) {
        vapply(node@patterns, function(binding) binding@pattern, character(1L))
    } else {
        character()
    }
    overlap <- schema_json_schema__find_pattern_overlap(declared_fields, pat_names)
    if (!extensions && !is.null(overlap)) {
        schema_json_schema__export_error(
            path,
            sprintf(
                "Declared field '%s' matches pattern '%s'. In pure Draft 2020-12 both `properties` and `patternProperties` would apply, changing `schemate` semantics; make patterns disjoint or use `extensions = TRUE`.",
                overlap$property,
                overlap$pattern
            )
        )
    }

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
        if (!is.null(name_type) && !identical(name_type, "named")) {
            schema_json_schema__export_error(
                path,
                sprintf("`keys$type = '%s'` cannot be exported when `extensions = FALSE`.", name_type)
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
        core <- schema_json_schema__apply_length_bounds(core, args, "minProperties", "maxProperties", path, extensions)
    }

    req <- schema_json_schema__first_key_set(
        raw_name_args,
        c("must.include", "identical.to", "permutation.of"),
        non_empty = TRUE
    )
    if (!is.null(req)) {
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
            pat_names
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
        exact_set <- schema_json_schema__first_key_set(
            raw_name_args,
            c("subset.of", "identical.to", "permutation.of"),
            non_empty = FALSE
        )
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
        if (!is.null(req)) {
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
        if (!is.null(overlap)) {
            ext$pattern_overlap <- TRUE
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
