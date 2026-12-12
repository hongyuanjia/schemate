test_that("schema_validate()", {
    flat <- schema_flat__compile(schema_doc(list(check = list(kind = "string", pattern = "^[0-9]+$"))))

    expect_equal(schema_validate(flat, "123", mode = "check", name = "payload"), TRUE)
    expect_match(schema_validate(flat, "abc", mode = "check", name = "payload"), "payload")
    expect_true(schema_validate(flat, "123", mode = "test", name = "payload"))
    expect_false(schema_validate(flat, "abc", mode = "test", name = "payload"))

    ok_expectation <- schema_validate(flat, "123", mode = "expect", name = "payload")
    bad_expectation <- schema_validate(flat, "abc", mode = "expect", name = "payload")
    expect_s3_class(ok_expectation, "expectation")
    expect_s3_class(bad_expectation, "expectation")
    expect_true(ok_expectation$passed)
    expect_false(bad_expectation$passed)

    ok_assert <- withVisible(schema_validate(flat, "123", name = "payload"))
    expect_equal(ok_assert$value, "123")
    expect_false(ok_assert$visible)
    expect_error(schema_validate(flat, "abc", name = "payload"), "payload")

    open_doc <- schema_doc(list(
        check = list(kind = "data_frame"),
        keys = list(type = "unique", must.include = "id"),
        fields = list(
            id = list(check = list(kind = "int"))
        ),
        rest = list(check = list(kind = "string"))
    ))
    closed_doc <- schema_doc(list(
        check = list(kind = "data_frame"),
        fields = list(id = list(check = list(kind = "int")))
    ))
    required_keys_only_doc <- schema_doc(list(
        check = list(kind = "list"),
        keys = list(type = "named", must.include = "id")
    ))
    named_leaf_schema <- schema_flat__compile(schema_doc(list(
        check = list(kind = "character"),
        keys = list(must.include = "id")
    )))
    keyed_list_schema <- schema_flat__compile(schema_doc(list(
        check = list(kind = "list"),
        fields = list(id = list(check = list(kind = "int")))
    )))

    open_schema <- schema_flat__compile(open_doc)
    closed_schema <- schema_flat__compile(closed_doc)

    expect_true(isTRUE(schema_validate(open_schema, data.frame(id = 1L, extra = "ok"), mode = "check", name = "payload")))
    expect_match(schema_validate(open_schema, data.frame(extra = "ok"), mode = "check", name = "payload"), "payload")
    expect_match(
        schema_validate(open_schema, data.frame(id = 1L, extra = 2L), mode = "check", name = "payload"),
        "payload\\$extra"
    )
    expect_true(isTRUE(schema_validate(closed_schema, data.frame(id = 1L, extra = "boom"), mode = "check", name = "payload")))
    expect_true(isTRUE(schema_validate(required_keys_only_doc, list(id = 1L), mode = "check", name = "payload")))
    expect_match(schema_validate(required_keys_only_doc, list(name = 1L), mode = "check", name = "payload"), "must include")
    expect_true(isTRUE(schema_validate(named_leaf_schema, c(id = "ok"), mode = "check", name = "payload")))
    expect_match(schema_validate(named_leaf_schema, "ok", mode = "check", name = "payload"), "payload")
    expect_match(schema_validate(keyed_list_schema, list(1L), mode = "check", name = "payload"), "named object")

    all_schema <- schema_flat__compile(schema_doc(list(
        all = list(
            list(kind = "string"),
            list(kind = "choice", choices = c("a", "b"))
        )
    )))
    any_schema <- schema_flat__compile(schema_doc(list(
        any = list(
            list(kind = "int"),
            list(kind = "string", pattern = "^[0-9]+$")
        )
    )))
    one_schema <- schema_flat__compile(schema_doc(list(
        one = list(
            list(kind = "string"),
            list(kind = "string", pattern = "^[0-9]+$")
        )
    )))
    not_schema <- schema_flat__compile(schema_doc(list(not = list(kind = "null"))))
    nested_schema <- schema_flat__compile(schema_doc(list(
        any = list(
            list(any = list(
                list(kind = "string"),
                list(kind = "int")
            )),
            list(kind = "null")
        )
    )))

    expect_true(isTRUE(schema_validate(all_schema, "a", mode = "check", name = "payload")))
    expect_match(
        schema_validate(all_schema, "z", mode = "check", name = "payload"),
        "payload failed branch \\[2:choice\\] of `all`"
    )
    expect_true(isTRUE(schema_validate(any_schema, 1L, mode = "check", name = "payload")))
    expect_true(isTRUE(schema_validate(any_schema, "123", mode = "check", name = "payload")))
    expect_match(schema_validate(any_schema, TRUE, mode = "check", name = "payload"), "failed `any` \\(0/2 branches matched\\)")
    expect_match(schema_validate(any_schema, TRUE, mode = "check", name = "payload"), "\\[1:int\\].*\\[2:string\\]")
    expect_match(schema_validate(one_schema, TRUE, mode = "check", name = "payload"), "failed `one` \\(0/2 branches matched; expected exactly 1\\)")
    expect_match(schema_validate(one_schema, TRUE, mode = "check", name = "payload"), "\\[1:string\\].*\\[2:string\\]")
    expect_match(schema_validate(one_schema, "123", mode = "check", name = "payload"), "failed `one` \\(2/2 branches matched; expected exactly 1\\): matched \\[1:string\\], \\[2:string\\]")
    expect_true(isTRUE(schema_validate(not_schema, "x", mode = "check", name = "payload")))
    expect_match(schema_validate(not_schema, NULL, mode = "check", name = "payload"), "matched forbidden branch \\[1:null\\] of `not`")
    expect_match(schema_validate(nested_schema, TRUE, mode = "check", name = "payload"), "\\[1:any\\].*\\[2:null\\]")

    doc <- schema_doc(list(
        `$defs` = list(
            child = list(
                check = list(kind = "list"),
                fields = list(leaf = list(check = list(kind = "string")))
            )
        ),
        check = list(kind = "list"),
        fields = list(child = list(`$ref` = "#/$defs/child"))
    ))

    flat <- schema_flat__compile(doc)
    expect_true(isTRUE(schema_validate(doc, list(child = list(leaf = "x")), mode = "test", name = "payload")))
    expect_match(
        schema_validate(flat, list(child = list(leaf = 1L)), mode = "check", name = "payload"),
        "payload\\$child\\$leaf"
    )
})

test_that("schema_validate applies rest to unnamed list elements", {
    doc <- schema_doc(list(
        check = list(kind = "list"),
        keys = list(type = "unnamed"),
        rest = list(
            check = list(kind = "list"),
            keys = list(type = "named", must.include = "family"),
            fields = list(
                family = list(check = list(kind = "string")),
                given = list(check = list(kind = "string"))
            )
        )
    ))

    x <- list(
        list(given = "Douglas", family = "Bates"),
        list(given = "Ben", family = "Bolker")
    )
    bad <- x
    bad[[2L]]$family <- 1L

    expect_true(isTRUE(schema_validate(doc, x, mode = "check", name = "payload")))
    expect_match(
        schema_validate(doc, bad, mode = "check", name = "payload"),
        "payload\\[\\[2\\]\\]\\$family"
    )
    expect_match(
        schema_validate(doc, stats::setNames(x, c("a", "b")), mode = "check", name = "payload"),
        "May not have names"
    )
    expect_error(
        schema_doc(list(
            check = list(kind = "list"),
            keys = list(type = "unnamed"),
            fields = list(id = list(check = list(kind = "int")))
        )),
        "only allows `positions` and `rest`"
    )
})

test_that("schema_validate applies positions before rest", {
    doc <- schema_doc(list(
        check = list(kind = "list", min.len = 2L),
        keys = list(type = "unnamed"),
        positions = list(
            list(check = list(kind = "string")),
            list(check = list(kind = "int"))
        ),
        rest = list(check = list(kind = "number"))
    ))
    closed_doc <- schema_doc(list(
        check = list(kind = "list"),
        keys = list(type = "unnamed"),
        positions = list(
            list(check = list(kind = "string")),
            list(check = list(kind = "int"))
        )
    ))
    exact_len_doc <- schema_doc(list(
        check = list(kind = "list", len = 3L),
        keys = list(type = "unnamed"),
        positions = list(
            list(check = list(kind = "string")),
            list(check = list(kind = "int")),
            list(check = list(kind = "number"))
        )
    ))

    expect_true(isTRUE(schema_validate(doc, list("x", 1L, 2.5), mode = "check", name = "payload")))
    expect_match(schema_validate(doc, list("x", "bad"), mode = "check", name = "payload"), "payload\\[\\[2\\]\\]")
    expect_match(schema_validate(doc, list("x", 1L, "bad"), mode = "check", name = "payload"), "payload\\[\\[3\\]\\]")
    expect_match(schema_validate(doc, list("x"), mode = "check", name = "payload"), "length >= 2")
    expect_true(isTRUE(schema_validate(closed_doc, list("x"), mode = "check", name = "payload")))
    expect_true(isTRUE(schema_validate(closed_doc, list("x", 1L, 2), mode = "check", name = "payload")))
    expect_match(schema_validate(exact_len_doc, list("x", 1L), mode = "check", name = "payload"), "length 3")
    expect_match(
        schema_validate(doc, stats::setNames(list("x", 1L), c("a", "b")), mode = "check", name = "payload"),
        "May not have names"
    )
})

test_that("schema_validate applies patterns before rest", {
    doc <- schema_doc(list(
        check = list(kind = "list"),
        fields = list(
            id = list(check = list(kind = "int")),
            meta_exact = list(check = list(kind = "int"))
        ),
        patterns = list(
            "^meta_" = list(check = list(kind = "string")),
            "_flag$" = list(check = list(kind = "flag"))
        ),
        rest = list(check = list(kind = "number"))
    ))

    ok <- list(id = 1L, meta_exact = 2L, meta_name = "x", valid_flag = TRUE, score = 1)
    bad_pattern <- ok
    bad_pattern$meta_name <- 1L
    bad_multi <- ok
    bad_multi$meta_flag <- "yes"
    bad_rest <- ok
    bad_rest$score <- "high"

    expect_true(isTRUE(schema_validate(doc, ok, mode = "check", name = "payload")))
    expect_match(schema_validate(doc, bad_pattern, mode = "check", name = "payload"), "payload\\$meta_name")
    expect_match(schema_validate(doc, bad_multi, mode = "check", name = "payload"), "payload\\$meta_flag")
    expect_match(schema_validate(doc, bad_rest, mode = "check", name = "payload"), "payload\\$score")
})

test_that("schema_validate treats keyed child constraints as optional without explicit keys", {
    fields_doc <- schema_doc(list(
        check = list(kind = "list"),
        fields = list(id = list(check = list(kind = "int")))
    ))
    patterns_doc <- schema_doc(list(
        check = list(kind = "list"),
        patterns = list("^meta_" = list(check = list(kind = "string")))
    ))
    rest_doc <- schema_doc(list(
        check = list(kind = "list"),
        rest = list(check = list(kind = "string"))
    ))

    expect_true(isTRUE(schema_validate(fields_doc, list(id = 1L, extra = "ok"), mode = "check", name = "payload")))
    expect_true(isTRUE(schema_validate(fields_doc, list(extra = "ok"), mode = "check", name = "payload")))
    expect_match(schema_validate(fields_doc, list(id = "bad"), mode = "check", name = "payload"), "payload\\$id")
    expect_match(schema_validate(fields_doc, list(1L), mode = "check", name = "payload"), "named object")

    expect_true(isTRUE(schema_validate(patterns_doc, list(meta_name = "ok", other = 1L), mode = "check", name = "payload")))
    expect_match(schema_validate(patterns_doc, list(meta_name = 1L), mode = "check", name = "payload"), "payload\\$meta_name")
    expect_match(schema_validate(patterns_doc, list(1L), mode = "check", name = "payload"), "named object")

    expect_true(isTRUE(schema_validate(rest_doc, list(extra = "ok"), mode = "check", name = "payload")))
    expect_match(schema_validate(rest_doc, list(extra = 1L), mode = "check", name = "payload"), "payload\\$extra")
    expect_match(schema_validate(rest_doc, list(1L), mode = "check", name = "payload"), "named object")
})

test_that("schema_validate handles wide exact field schemas", {
    wide <- as.list(stats::setNames(seq_len(200L), paste0("f", seq_len(200L))))
    schema <- schema_flatten(schema_infer(wide, keys = "named"))

    expect_true(schema_validate(schema, wide, mode = "test", name = "payload"))

    bad <- wide
    bad$f150 <- "bad"
    expect_match(
        schema_validate(schema, bad, mode = "check", name = "payload"),
        "payload\\$f150"
    )
})

test_that("schema_validate handles >32-bit exact integers and explicit tol for int and integerish", {
    int_doc <- schema_doc(list(check = list(kind = "int", lower = -3221225472, upper = 9007199254740991)))
    int_flat <- schema_flatten(int_doc)
    for (s in list(int_doc, int_flat)) {
        expect_true(schema_validate(s, 0L, mode = "test"))
        expect_true(schema_validate(s, 3221225472, mode = "test"))
        expect_true(schema_validate(s, 9007199254740991, mode = "test"))
        expect_true(schema_validate(s, -3221225472, mode = "test"))
        expect_false(schema_validate(s, 1e-9, mode = "test"))
        expect_false(schema_validate(s, 3221225472.5, mode = "test"))
        expect_false(schema_validate(s, Inf, mode = "test"))
        expect_false(schema_validate(s, as.Date("2025-01-01"), mode = "test"))
        expect_false(schema_validate(s, as.POSIXct("2025-01-01", tz = "UTC"), mode = "test"))
        expect_false(schema_validate(s, as.difftime(1, units = "hours"), mode = "test"))
        expect_false(schema_validate(s, 3 + 0i, mode = "test"))
        expect_false(schema_validate(s, structure(1e-314, class = "integer64"), mode = "test"))
        expect_match(schema_validate(s, 3221225472.5, mode = "check", name = "size"), "single integerish value")
        expect_match(schema_validate(s, as.Date("2025-01-01"), mode = "check", name = "size"), "Date")
        expect_match(schema_validate(s, as.difftime(1, units = "hours"), mode = "check", name = "size"), "difftime")
        expect_match(schema_validate(s, structure(1e-314, class = "integer64"), mode = "check", name = "size"), "integer64")
    }

    # integer64 must be rejected regardless of upper/lower bounds (never compare bit-packed double)
    int64_upper <- schema_doc(list(check = list(kind = "int", upper = 1)))
    int64_lower <- schema_doc(list(check = list(kind = "int", lower = 2147483648)))
    int64_vec <- schema_doc(list(check = list(kind = "integerish", upper = 1)))
    for (fake_int64 in list(structure(0, class = "integer64"), structure(1.591496843223e-314, class = "integer64"))) {
        expect_false(schema_validate(int64_upper, fake_int64, mode = "test"))
        expect_false(schema_validate(schema_flatten(int64_upper), fake_int64, mode = "test"))
        expect_false(schema_validate(int64_lower, fake_int64, mode = "test"))
        expect_false(schema_validate(schema_flatten(int64_lower), fake_int64, mode = "test"))
        expect_false(schema_validate(int64_vec, fake_int64, mode = "test"))
    }

    # integer64 parameters in int/integerish rules are rejected at schema construction
    expect_error(
        schema_doc(list(check = list(kind = "int", lower = structure(1.591496843223e-314, class = "integer64")))),
        "lower.*integer64"
    )
    expect_error(
        schema_doc(list(check = list(kind = "integerish", upper = structure(1.591496843223e-314, class = "integer64")))),
        "upper.*integer64"
    )
    expect_error(
        schema_doc(list(check = list(kind = "int", tol = structure(1.591496843223e-314, class = "integer64")))),
        "tol.*integer64"
    )

    # Numeric S3 objects with strict Ops + subsetting, custom is.na(), and custom length() behave safely
    strict_unit_val <- structure(3.0, class = "test_strict_unit")
    strict_unit_vec <- structure(c(3.0, 4.0), class = "test_strict_unit")
    strict_unit_tol <- structure(0.125, class = "test_strict_unit")
    custom_na_frac <- structure(3.5, class = "test_custom_na")
    custom_len_frac <- structure(3221225472.5, class = "test_custom_len")
    local({
        # Enforce strict unit matching on arithmetic/comparisons (mimics units::units)
        ops_fn <- function(e1, e2) {
            if (!inherits(e1, "test_strict_unit") || !inherits(e2, "test_strict_unit")) {
                stop("unit mismatch", call. = FALSE)
            }
            NextMethod(.Generic)
        }
        # Preserve the mock unit class across `[` subsetting
        sub_fn <- function(x, ...) structure(NextMethod("["), class = "test_strict_unit")
        # Mimic S3 labelled missingness (e.g. haven::labelled_spss) reporting TRUE for raw doubles
        isna_fn <- function(x) rep(TRUE, length(x))
        # Mimic an S3 class whose length() reports 0L despite non-empty underlying storage
        len_fn <- function(x) 0L
        registerS3method("Ops", "test_strict_unit", ops_fn, envir = asNamespace("base"))
        registerS3method("[", "test_strict_unit", sub_fn, envir = asNamespace("base"))
        registerS3method("is.na", "test_custom_na", isna_fn, envir = asNamespace("base"))
        registerS3method("length", "test_custom_len", len_fn, envir = asNamespace("base"))

        expect_true(schema_validate(schema_doc(list(check = list(kind = "int", tol = 1e-8))), strict_unit_val, mode = "test"))
        expect_true(schema_validate(schema_doc(list(check = list(kind = "integerish", tol = 1e-8))), strict_unit_vec, mode = "test"))
        expect_true(schema_validate(schema_doc(list(check = list(kind = "int", tol = strict_unit_tol))), 3.1, mode = "test"))
        expect_false(schema_validate(schema_doc(list(check = list(kind = "int", tol = strict_unit_tol))), 3.5, mode = "test"))
        expect_false(schema_validate(schema_doc(list(check = list(kind = "int"))), custom_na_frac, mode = "test"))
        expect_false(schema_validate(schema_doc(list(check = list(kind = "integerish"))), custom_na_frac, mode = "test"))
        expect_false(schema_validate(schema_doc(list(check = list(kind = "integerish"))), custom_len_frac, mode = "test"))
        expect_false(
            schema_validate(schema_flatten(schema_doc(list(check = list(kind = "integerish")))), custom_len_frac, mode = "test")
        )
    })

    na_ok_int <- schema_doc(list(check = list(kind = "int", na.ok = TRUE, null.ok = TRUE)))
    expect_true(schema_validate(na_ok_int, NA_real_, mode = "test"))
    expect_true(schema_validate(na_ok_int, NULL, mode = "test"))
    expect_true(schema_validate(na_ok_int, 3221225472, mode = "test"))
    expect_false(schema_validate(na_ok_int, 1e-9, mode = "test"))

    tol_int <- schema_doc(list(check = list(kind = "int", tol = 1e-6)))
    expect_true(schema_validate(tol_int, 12 + 1e-9, mode = "test"))
    expect_true(schema_validate(tol_int, 3221225472, mode = "test"))
    expect_false(schema_validate(tol_int, 12.01, mode = "test"))

    bad_tol_doc <- schema_doc(list(
        check = list(kind = "list"),
        fields = list(size = list(check = list(kind = "int", tol = -1)))
    ))
    expect_error(
        schema_validate(bad_tol_doc, list(size = 1L), name = "payload"),
        "payload\\$size.*invalid `tol` argument"
    )

    vec_doc <- schema_doc(list(
        check = list(kind = "integerish", lower = 0, any.missing = FALSE, unique = TRUE, sorted = TRUE)
    ))
    vec_flat <- schema_flatten(vec_doc)
    for (s in list(vec_doc, vec_flat)) {
        expect_true(schema_validate(s, c(0, 2147483648, 3221225472, 9007199254740991), mode = "test"))
        expect_false(schema_validate(s, c(3221225472, 3221225472), mode = "test"))
        expect_false(schema_validate(s, c(3221225472, 2147483648), mode = "test"))
        expect_false(schema_validate(s, c(0, 1e-9), mode = "test"))
        expect_false(schema_validate(s, c(0, 3221225472.5), mode = "test"))
        expect_false(schema_validate(s, as.Date("2025-01-01"), mode = "test"))
        expect_false(schema_validate(s, as.difftime(c(1, 2), units = "hours"), mode = "test"))
        expect_false(schema_validate(s, c(1 + 0i, 2 + 0i), mode = "test"))
        expect_match(
            schema_validate(s, c(0, 3221225472.5), mode = "check", name = "sizes"),
            "element 2 is not close to an integer"
        )
    }

    vec_na_ok <- schema_doc(list(check = list(kind = "integerish", any.missing = TRUE, null.ok = TRUE)))
    expect_true(schema_validate(vec_na_ok, c(3221225472, NA_real_), mode = "test"))
    expect_true(schema_validate(vec_na_ok, NA, mode = "test"))
    expect_true(schema_validate(vec_na_ok, NULL, mode = "test"))
    expect_false(schema_validate(vec_na_ok, c(NA_real_, 3221225472.5), mode = "test"))

    # Compacting distinguishes exact tol = 0 from non-zero tol, invalid Date tol, and explicit NULL tol
    cmp_doc <- schema_doc(list(
        check = list(kind = "list"),
        fields = list(
            a = list(check = list(kind = "int")),
            b = list(check = list(kind = "int", tol = 0)),
            c = list(check = list(kind = "int", tol = sqrt(.Machine$double.eps))),
            d = list(check = list(kind = "int", tol = as.Date("1970-01-01"))),
            e = list(check = list(kind = "int", tol = NULL))
        )
    ))
    compacted <- schema_compact(cmp_doc)
    expect_equal(length(compacted@root@exact), 4L)
    expect_equal(compacted@root@exact[[1L]]@keys, c("a", "b"))
    expect_equal(compacted@root@exact[[2L]]@keys, "c")
    expect_equal(compacted@root@exact[[3L]]@keys, "d")
    expect_equal(compacted@root@exact[[4L]]@keys, "e")
    expect_error(schema_validate(compacted, list(d = 1L), name = "payload"), "payload\\$d.*invalid `tol` argument")
    expect_error(schema_validate(compacted, list(e = 1L), name = "payload"), "payload\\$e.*invalid `tol` argument")
})
