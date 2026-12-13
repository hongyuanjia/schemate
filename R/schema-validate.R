# schema_validate {{{
#' Validate input against a schema
#'
#' `schema_validate()` validates an R object against a `SchemaDoc`,
#' `SchemaFlat`, or flattened schema node. When validating many inputs against
#' the same schema, flatten it once with [schema_flatten()] and reuse the
#' flattened schema.
#'
#' `int` and `integerish` check rules validate finite real mathematical integers
#' (`is.numeric(x)`) without R's 32-bit `integer` range cap, evaluating the
#' stored IEEE-754 `double` value (`x == trunc(x)` by default, i.e. `tol = 0`).
#' Exact consecutive integers are representable up to `+/-(2^53 - 1)`; finite
#' doubles beyond that range have zero fractional part and are accepted under
#' unbounded rules, though binary64 no longer distinguishes adjacent integers.
#' Supply a positive `tol` explicitly when floating-point tolerance is desired.
#' Non-numeric S3 objects (such as `Date`, `POSIXt`, `difftime`, `factor`),
#' bit-packed `integer64` objects, and complex numbers (including
#' zero-imaginary complex values such as `3+0i`) are rejected. Use
#' `kind = "integer"` when strict 32-bit R `integer` storage mode is required.
#'
#' @param schema A `SchemaDoc`, `SchemaFlat`, or flattened schema node.
#' @param x Input object to validate.
#' @param mode One of `"assert"`, `"check"`, `"test"`, or `"expect"`.
#' @param name Optional display name used in validation messages.
#' @param ... Reserved for future extension.
#'
#' @return In `"assert"` mode, invisibly returns `x` or throws an error. In
#'   `"check"` mode, returns `TRUE` or a diagnostic string. In `"test"` mode,
#'   returns `TRUE` or `FALSE`. In `"expect"` mode, returns a testthat-style
#'   expectation object.
#'
#' @examples
#' schema <- schema_doc(list(
#'     check = list(kind = "list"),
#'     fields = list(id = list(check = list(kind = "int", lower = 1)))
#' ))
#' schema
#'
#' schema_validate(schema, list(id = 1L), mode = "test")
#' schema_validate(schema, list(id = 0L), mode = "check", name = "payload")
#'
#' flat <- schema_flatten(schema)
#' schema_validate(flat, list(id = 2L), mode = "test")
#'
#' @export
schema_validate <- S7::new_generic(
    "schema_validate",
    "schema",
    function(schema, x, mode = "assert", name = NULL, ...) S7::S7_dispatch()
)

schema_validate__or <- function(x, y) {
    if (is.null(x)) y else x
}

schema_validate__make_expectation <- function(ok, message = NULL) {
    structure(
        list(
            message = schema_validate__or(message, if (ok) "Validation passed." else "Validation failed."),
            srcref = NULL,
            trace = NULL,
            passed = ok
        ),
        class = if (ok) {
            c("expectation_success", "expectation", "condition")
        } else {
            c("expectation_failure", "expectation", "error", "condition")
        }
    )
}

schema_validate__prefix_message <- function(result, path) {
    if (isTRUE(result)) {
        return(TRUE)
    }

    sprintf("%s: %s", path, result)
}

schema_validate__call_check <- function(fun, x, args = list()) {
    do.call(fun, c(list(x), args))
}

schema_validate__field_path <- function(path, key) {
    paste0(path, "$", key)
}

schema_validate__item_path <- function(path, i) {
    sprintf("%s[[%d]]", path, i)
}

schema_validate__keys_type <- function(schema) {
    if (is.null(schema@name)) {
        return(NULL)
    }

    schema@name@args$type
}

schema_validate__container_has_keyed_children <- function(schema) {
    length(schema@exact) ||
        length(schema@patterns) ||
        !is.null(schema@rest)
}

schema_validate__branch_kind <- function(branch) {
    if (
        S7::S7_inherits(branch, SchemaNodeLeaf) ||
            S7::S7_inherits(branch, SchemaNodeContainerFlat)
    ) {
        return(branch@value@kind)
    }
    if (S7::S7_inherits(branch, SchemaNodeAllFlat)) {
        return("all")
    }
    if (S7::S7_inherits(branch, SchemaNodeAnyFlat)) {
        return("any")
    }
    if (S7::S7_inherits(branch, SchemaNodeOneFlat)) {
        return("one")
    }
    if (S7::S7_inherits(branch, SchemaNodeNotFlat)) {
        return("not")
    }

    "schema"
}

schema_validate__branch_label <- function(branch, i) {
    sprintf("[%d:%s]", i, schema_validate__branch_kind(branch))
}

schema_validate__branch_result <- function(branch, i, result) {
    sprintf("%s %s", schema_validate__branch_label(branch, i), result)
}

# Format checkmate-compatible type mismatch messages for custom whole-number checks.
schema_validate__type_error <- function(expected, x, null_ok = FALSE) {
    actual <- if (is.object(x)) paste(class(x), collapse = "/") else typeof(x)
    sprintf(
        "Must be of type '%s'%s, not '%s'",
        expected,
        if (isTRUE(null_ok)) " (or 'NULL')" else "",
        actual
    )
}

# Resolve `tol` using the shared default override and include schema path on invalid args.
schema_validate__extract_tol <- function(kind, args, path) {
    tol <- if ("tol" %in% names(args)) args$tol else schema_utils__check_default_overrides(kind)$tol
    if (!schema_utils__is_allowed_numeric_class(tol)) {
        stop(
            sprintf("%s: invalid `tol` argument: %s", path, schema_validate__type_error("number", tol)),
            call. = FALSE
        )
    }
    res <- checkmate::check_number(tol, lower = 0)
    if (!isTRUE(res)) {
        stop(sprintf("%s: invalid `tol` argument: %s", path, res), call. = FALSE)
    }
    # Unclass numeric S3 objects (e.g. `units`) so `tol == 0` and tolerance
    # comparisons operate on the underlying double value just like checkmate.
    as.double(if (is.object(tol)) unclass(tol) else tol)
}

# Reject bit-packed `integer64` numeric bounds (`lower`/`upper`) whose raw
# double bit patterns cannot be compared directly by checkmate.
schema_validate__assert_bounds <- function(args, path) {
    for (bound in c("lower", "upper")) {
        if (bound %in% names(args) && inherits(args[[bound]], "integer64")) {
            stop(
                sprintf(
                    "%s: invalid `%s` argument: %s",
                    path,
                    bound,
                    schema_validate__type_error("number", args[[bound]])
                ),
                call. = FALSE
            )
        }
    }
    invisible(TRUE)
}

# Shared base check for `int` and `integerish`: reject `integer64` bounds and
# inputs (whose bit-packed double storage cannot be compared directly as
# IEEE-754 numbers) as well as non-numeric S3 objects (e.g. Date, POSIXt,
# difftime) that check_number/check_numeric accept via double storage, delegate
# finite bounds/length/missingness checks to checkmate, and rewrite checkmate's
# 'number'/'numeric' label to match integerish diagnostics.
schema_validate__check_whole_base <- function(x, args, check_fun, from_type, expected_type, path) {
    schema_validate__assert_bounds(args, path)
    if (!schema_utils__is_allowed_numeric_class(x)) {
        return(schema_validate__type_error(expected_type, x, null_ok = isTRUE(args$null.ok)))
    }

    num_args <- if (length(args)) args[names(args) != "tol"] else list()
    num_args$finite <- TRUE

    res <- schema_validate__call_check(check_fun, x, args = num_args)
    if (!isTRUE(res)) {
        return(sub(
            sprintf("^Must be of type '%s'", from_type),
            sprintf("Must be of type '%s'", expected_type),
            res
        ))
    }

    TRUE
}

# Scalar whole-number validator (exact by default, >32-bit safe, honors explicit `tol`).
schema_validate__check_int <- function(x, args, path) {
    tol <- schema_validate__extract_tol("int", args, path)
    res <- schema_validate__check_whole_base(
        x,
        args,
        checkmate::check_number,
        from_type = "number",
        expected_type = "single integerish value",
        path = path
    )
    if (!isTRUE(res)) {
        return(res)
    }

    if (is.null(x)) {
        return(TRUE)
    }
    # Unclass before `is.na()` and whole-number checks so S3 `is.na()` methods
    # (e.g. haven::labelled_spss) cannot skip fractional checks on raw doubles.
    raw_x <- if (is.object(x)) unclass(x) else x
    if (is.na(raw_x) || schema_utils__is_whole_number(raw_x, tol = tol)) {
        return(TRUE)
    }

    schema_validate__type_error("single integerish value", x, null_ok = isTRUE(args$null.ok))
}

# Vector whole-number validator (exact by default, >32-bit safe, honors explicit `tol`).
schema_validate__check_integerish <- function(x, args, path) {
    tol <- schema_validate__extract_tol("integerish", args, path)
    res <- schema_validate__check_whole_base(
        x,
        args,
        checkmate::check_numeric,
        from_type = "numeric",
        expected_type = "integerish",
        path = path
    )
    if (!isTRUE(res)) {
        return(res)
    }

    if (is.null(x)) {
        return(TRUE)
    }
    # Unclass before `length()` / `is.na()` so S3 methods (e.g. custom `length`
    # or `is.na`) cannot bypass whole-number checks on non-empty raw doubles.
    raw_x <- if (is.object(x)) unclass(x) else x
    if (!length(raw_x) || is.integer(raw_x)) {
        return(TRUE)
    }

    non_na <- !is.na(raw_x)
    if (!any(non_na)) {
        return(TRUE)
    }

    ok <- schema_utils__is_whole_number(raw_x[non_na], tol = tol)
    if (all(ok)) {
        return(TRUE)
    }

    bad_idx <- which(non_na)[which(!ok)[[1L]]]
    sprintf("Must be of type 'integerish', but element %d is not close to an integer", bad_idx)
}

schema_validate__rule <- function(value, x, path) {
    res <- switch(
        value@kind,
        int = schema_validate__check_int(x, value@args, path),
        integerish = schema_validate__check_integerish(x, value@args, path),
        schema_validate__call_check(
            schema_utils__checkmate_fun(value@kind),
            x,
            args = value@args
        )
    )
    schema_validate__prefix_message(res, path)
}

schema_validate__names_rule <- function(value, x, path) {
    schema_validate__prefix_message(
        schema_validate__call_check(checkmate::check_names, names(x), args = value@args),
        path
    )
}

schema_validate__impl <- S7::new_generic(
    "schema_validate__impl",
    "schema",
    function(schema, x, path) S7::S7_dispatch()
)

S7::method(schema_validate__impl, SchemaNodeLeaf) <- function(schema, x, path) {
    res <- schema_validate__rule(schema@value, x, path)
    if (!isTRUE(res)) {
        return(res)
    }

    if (!is.null(schema@name)) {
        return(schema_validate__names_rule(schema@name, x, path))
    }

    TRUE
}

S7::method(schema_validate__impl, SchemaNodeContainerFlat) <- function(schema, x, path) {
    res <- schema_validate__rule(schema@value, x, path)
    if (!isTRUE(res)) {
        return(res)
    }

    if (!is.null(schema@name)) {
        res <- schema_validate__names_rule(schema@name, x, path)
        if (!isTRUE(res)) {
            return(res)
        }
    }

    if (identical(schema_validate__keys_type(schema), "unnamed")) {
        if (length(schema@exact) || length(schema@patterns)) {
            return(sprintf("%s cannot use named field constraints with `keys$type = 'unnamed'`.", path))
        }

        n_positions <- length(schema@positions)
        n_present <- min(length(x), n_positions)

        if (n_present) {
            for (i in seq_len(n_present)) {
                res <- schema_validate__impl(schema@positions[[i]], x[[i]], schema_validate__item_path(path, i))
                if (!isTRUE(res)) {
                    return(res)
                }
            }
        }

        if (length(x) <= n_positions) {
            return(TRUE)
        }

        extra <- seq.int(n_positions + 1L, length(x))
        if (is.null(schema@rest)) {
            return(TRUE)
        }

        for (i in extra) {
            res <- schema_validate__impl(schema@rest, x[[i]], schema_validate__item_path(path, i))
            if (!isTRUE(res)) {
                return(res)
            }
        }

        return(TRUE)
    }

    raw_names <- names(x)
    if (length(x) && is.null(schema@name) && schema_validate__container_has_keyed_children(schema)) {
        if (!checkmate::test_character(raw_names, null.ok = FALSE, any.missing = FALSE, min.chars = 1L)) {
            return(sprintf(
                "%s must be a named object because this schema declares keyed child constraints.",
                path
            ))
        }
    }

    present <- schema_validate__or(raw_names, character())
    declared <- schema_flat__binding_names(schema@exact)
    present_pos <- match(declared, present, nomatch = 0L)

    for (i in seq_along(schema@exact)) {
        pos <- present_pos[[i]]
        if (!pos) {
            next
        }

        binding <- schema@exact[[i]]
        nm <- declared[[i]]
        res <- schema_validate__impl(binding@target, x[[pos]], schema_validate__field_path(path, nm))
        if (!isTRUE(res)) {
            return(res)
        }
    }

    extra <- setdiff(present, declared)
    pattern_matched <- character()
    for (nm in extra) {
        matched <- Filter(function(binding) grepl(binding@pattern, nm), schema@patterns)
        if (!length(matched)) {
            next
        }

        pattern_matched <- c(pattern_matched, nm)
        for (binding in matched) {
            res <- schema_validate__impl(binding@target, x[[nm]], schema_validate__field_path(path, nm))
            if (!isTRUE(res)) {
                return(res)
            }
        }
    }

    extra <- setdiff(extra, pattern_matched)
    if (!length(extra)) {
        return(TRUE)
    }

    if (is.null(schema@rest)) {
        return(TRUE)
    }

    for (nm in extra) {
        res <- schema_validate__impl(schema@rest, x[[nm]], schema_validate__field_path(path, nm))
        if (!isTRUE(res)) {
            return(res)
        }
    }

    TRUE
}

S7::method(schema_validate__impl, SchemaNodeAllFlat) <- function(schema, x, path) {
    for (i in seq_along(schema@branches)) {
        branch <- schema@branches[[i]]
        res <- schema_validate__impl(branch, x, path)
        if (!isTRUE(res)) {
            return(sprintf(
                "%s failed branch %s of `all`: %s",
                path,
                schema_validate__branch_label(branch, i),
                res
            ))
        }
    }

    TRUE
}

S7::method(schema_validate__impl, SchemaNodeAnyFlat) <- function(schema, x, path) {
    msgs <- character()
    for (i in seq_along(schema@branches)) {
        branch <- schema@branches[[i]]
        res <- schema_validate__impl(branch, x, path)
        if (isTRUE(res)) {
            return(TRUE)
        }
        msgs <- c(msgs, schema_validate__branch_result(branch, i, res))
    }

    sprintf(
        "%s failed `any` (0/%d branches matched): %s",
        path,
        length(schema@branches),
        paste(msgs, collapse = " | ")
    )
}

S7::method(schema_validate__impl, SchemaNodeOneFlat) <- function(schema, x, path) {
    ok <- 0L
    matched <- character()
    msgs <- character()
    for (i in seq_along(schema@branches)) {
        branch <- schema@branches[[i]]
        res <- schema_validate__impl(branch, x, path)
        if (isTRUE(res)) {
            ok <- ok + 1L
            matched <- c(matched, schema_validate__branch_label(branch, i))
        } else {
            msgs <- c(msgs, schema_validate__branch_result(branch, i, res))
        }
    }

    if (ok == 1L) {
        return(TRUE)
    }
    if (ok == 0L) {
        return(sprintf(
            "%s failed `one` (0/%d branches matched; expected exactly 1): %s",
            path,
            length(schema@branches),
            paste(msgs, collapse = " | ")
        ))
    }

    sprintf(
        "%s failed `one` (%d/%d branches matched; expected exactly 1): matched %s",
        path,
        ok,
        length(schema@branches),
        paste(matched, collapse = ", ")
    )
}

S7::method(schema_validate__impl, SchemaNodeNotFlat) <- function(schema, x, path) {
    res <- schema_validate__impl(schema@branch, x, path)
    if (isTRUE(res)) {
        return(sprintf(
            "%s matched forbidden branch %s of `not`.",
            path,
            schema_validate__branch_label(schema@branch, 1L)
        ))
    }

    TRUE
}

S7::method(schema_validate__impl, SchemaNode) <- function(schema, x, path) {
    stop("unsupported flattened schema node.", call. = FALSE)
}

S7::method(schema_validate__impl, S7::class_any) <- function(schema, x, path) {
    stop("unsupported flattened schema node.", call. = FALSE)
}

schema_validate__dispatch <- function(result, x, mode) {
    checkmate::assert_choice(mode, c("assert", "check", "test", "expect"))

    if (identical(mode, "check")) {
        return(result)
    }
    if (identical(mode, "test")) {
        return(isTRUE(result))
    }
    if (identical(mode, "expect")) {
        return(schema_validate__make_expectation(isTRUE(result), if (isTRUE(result)) NULL else result))
    }

    if (isTRUE(result)) {
        return(invisible(x))
    }
    stop(result, call. = FALSE)
}

S7::method(schema_validate, SchemaFlat) <- function(schema, x, mode = "assert", name = NULL, ...) {
    if (is.null(name)) {
        name <- deparse(substitute(x))
    }
    schema_validate__dispatch(schema_validate__impl(schema@root, x, name), x, mode)
}

S7::method(schema_validate, SchemaNodeLeaf) <- function(schema, x, mode = "assert", name = NULL, ...) {
    if (is.null(name)) {
        name <- deparse(substitute(x))
    }
    schema_validate__dispatch(schema_validate__impl(schema, x, name), x, mode)
}

S7::method(schema_validate, SchemaNodeContainerFlat) <- function(schema, x, mode = "assert", name = NULL, ...) {
    if (is.null(name)) {
        name <- deparse(substitute(x))
    }
    schema_validate__dispatch(schema_validate__impl(schema, x, name), x, mode)
}

S7::method(schema_validate, SchemaNodeAllFlat) <- function(schema, x, mode = "assert", name = NULL, ...) {
    if (is.null(name)) {
        name <- deparse(substitute(x))
    }
    schema_validate__dispatch(schema_validate__impl(schema, x, name), x, mode)
}

S7::method(schema_validate, SchemaNodeAnyFlat) <- function(schema, x, mode = "assert", name = NULL, ...) {
    if (is.null(name)) {
        name <- deparse(substitute(x))
    }
    schema_validate__dispatch(schema_validate__impl(schema, x, name), x, mode)
}

S7::method(schema_validate, SchemaNodeOneFlat) <- function(schema, x, mode = "assert", name = NULL, ...) {
    if (is.null(name)) {
        name <- deparse(substitute(x))
    }
    schema_validate__dispatch(schema_validate__impl(schema, x, name), x, mode)
}

S7::method(schema_validate, SchemaNodeNotFlat) <- function(schema, x, mode = "assert", name = NULL, ...) {
    if (is.null(name)) {
        name <- deparse(substitute(x))
    }
    schema_validate__dispatch(schema_validate__impl(schema, x, name), x, mode)
}

S7::method(schema_validate, SchemaDoc) <- function(schema, x, mode = "assert", name = NULL, ...) {
    schema_validate(schema_flat__compile(schema), x, mode = mode, name = name, ...)
}
# }}}

# vim: fdm=marker :
