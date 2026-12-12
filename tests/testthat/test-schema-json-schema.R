has_x_schemate <- function(x) {
    if (!is.list(x)) {
        return(FALSE)
    }
    if ("x-schemate" %in% names(x)) {
        return(TRUE)
    }
    any(vapply(x, has_x_schemate, logical(1L)))
}

parse_json_schema_text <- function(txt) {
    jsonlite::fromJSON(
        txt,
        simplifyVector = FALSE,
        simplifyDataFrame = FALSE,
        simplifyMatrix = FALSE
    )
}

test_that("from_json_schema() imports and validates scalar types and annotations", {
    str_schema <- list(
        `$schema` = "https://json-schema.org/draft/2020-12/schema",
        `$id` = "https://example.com/schemas/code.json",
        title = "Code String",
        description = "An uppercase alphanumeric code",
        `$comment` = "pure annotation",
        default = "AB1",
        examples = list("AB1", "XYZ9"),
        deprecated = FALSE,
        readOnly = TRUE,
        writeOnly = FALSE,
        type = "string",
        minLength = 2L,
        pattern = "^[A-Z0-9]+$"
    )
    if ("max.chars" %in% names(formals(checkmate::check_string))) {
        str_schema$maxLength <- 5L
    }

    doc <- from_json_schema(str_schema, path = "code.json")
    expect_true(S7::S7_inherits(doc, SchemaDoc))
    expect_equal(doc@path, "code.json")
    expect_equal(doc@root@desc, "An uppercase alphanumeric code")

    flat <- schema_flatten(doc)
    expect_true(schema_validate(doc, "AB1", mode = "test"))
    expect_true(schema_validate(flat, "AB12", mode = "test"))
    expect_false(schema_validate(flat, "A", mode = "test"))
    expect_false(schema_validate(flat, "ab1", mode = "test"))
    expect_false(schema_validate(flat, NA_character_, mode = "test"))
    expect_false(schema_validate(flat, c("AB1", "CD2"), mode = "test"))
    expect_false(schema_validate(flat, 123L, mode = "test"))
    expect_false(schema_validate(flat, NULL, mode = "test"))
    if ("max.chars" %in% names(formals(checkmate::check_string))) {
        expect_false(schema_validate(flat, "ABCDEF", mode = "test"))
    }

    num_doc <- from_json_schema(list(type = "number", minimum = -1.5, maximum = 10.5))
    expect_true(schema_validate(num_doc, 0, mode = "test"))
    expect_true(schema_validate(num_doc, 3L, mode = "test"))
    expect_true(schema_validate(num_doc, -1.5, mode = "test"))
    expect_true(schema_validate(num_doc, 10.5, mode = "test"))
    expect_false(schema_validate(num_doc, -2, mode = "test"))
    expect_false(schema_validate(num_doc, 11, mode = "test"))
    expect_false(schema_validate(num_doc, NA_real_, mode = "test"))
    expect_false(schema_validate(num_doc, Inf, mode = "test"))
    expect_false(schema_validate(num_doc, "1", mode = "test"))
    expect_false(schema_validate(num_doc, TRUE, mode = "test"))

    int_doc <- from_json_schema(list(type = "integer", minimum = 0L, maximum = 5L))
    expect_true(schema_validate(int_doc, 0L, mode = "test"))
    expect_true(schema_validate(int_doc, 5, mode = "test"))
    expect_false(schema_validate(int_doc, 1.5, mode = "test"))
    expect_false(schema_validate(int_doc, -1L, mode = "test"))
    expect_false(schema_validate(int_doc, 6L, mode = "test"))
    expect_false(schema_validate(int_doc, NA_integer_, mode = "test"))
    expect_false(schema_validate(int_doc, TRUE, mode = "test"))

    bool_doc <- from_json_schema(list(type = "boolean"))
    expect_true(schema_validate(bool_doc, TRUE, mode = "test"))
    expect_true(schema_validate(bool_doc, FALSE, mode = "test"))
    expect_false(schema_validate(bool_doc, NA, mode = "test"))
    expect_false(schema_validate(bool_doc, c(TRUE, FALSE), mode = "test"))
    expect_false(schema_validate(bool_doc, 1L, mode = "test"))
    expect_false(schema_validate(bool_doc, "true", mode = "test"))

    null_doc <- from_json_schema(list(type = "null"))
    expect_true(schema_validate(null_doc, NULL, mode = "test"))
    expect_false(schema_validate(null_doc, NA, mode = "test"))
    expect_false(schema_validate(null_doc, "", mode = "test"))
    expect_false(schema_validate(null_doc, 0L, mode = "test"))
    expect_false(schema_validate(null_doc, list(), mode = "test"))
})

test_that("from_json_schema() handles nullable and multi-type schemas", {
    nullable_str <- from_json_schema(list(
        type = list("string", "null"),
        minLength = 2L
    ))
    expect_true(schema_validate(nullable_str, "ok", mode = "test"))
    expect_true(schema_validate(nullable_str, NULL, mode = "test"))
    expect_false(schema_validate(nullable_str, "x", mode = "test"))
    expect_false(schema_validate(nullable_str, 1L, mode = "test"))

    int_or_str <- from_json_schema(list(type = c("integer", "string")))
    expect_true(schema_validate(int_or_str, 42L, mode = "test"))
    expect_true(schema_validate(int_or_str, "abc", mode = "test"))
    expect_false(schema_validate(int_or_str, 1.5, mode = "test"))
    expect_false(schema_validate(int_or_str, TRUE, mode = "test"))
    expect_false(schema_validate(int_or_str, NULL, mode = "test"))

    nullable_obj <- from_json_schema(list(
        type = list("object", "null"),
        properties = list(id = list(type = "integer")),
        required = list("id"),
        additionalProperties = FALSE
    ))
    expect_true(schema_validate(nullable_obj, NULL, mode = "test"))
    expect_true(schema_validate(nullable_obj, list(id = 1L), mode = "test"))
    expect_false(schema_validate(nullable_obj, list(id = "bad"), mode = "test"))
    expect_false(schema_validate(nullable_obj, list(id = 1L, extra = 2L), mode = "test"))
    expect_false(schema_validate(nullable_obj, "bad", mode = "test"))
})

test_that("from_json_schema() handles scalar const and enum", {
    const_str <- from_json_schema(list(const = "fixed"))
    expect_true(schema_validate(const_str, "fixed", mode = "test"))
    expect_false(schema_validate(const_str, "other", mode = "test"))
    expect_false(schema_validate(const_str, c("fixed", "fixed"), mode = "test"))
    expect_false(schema_validate(const_str, NULL, mode = "test"))

    const_int <- from_json_schema(list(const = 7L))
    expect_true(schema_validate(const_int, 7L, mode = "test"))
    expect_true(schema_validate(const_int, 7, mode = "test"))
    expect_false(schema_validate(const_int, 8L, mode = "test"))
    expect_false(schema_validate(const_int, TRUE, mode = "test"))
    expect_false(schema_validate(const_int, "7", mode = "test"))

    const_num <- from_json_schema(list(const = 3.5))
    expect_true(schema_validate(const_num, 3.5, mode = "test"))
    expect_false(schema_validate(const_num, 3.6, mode = "test"))
    expect_false(schema_validate(const_num, "3.5", mode = "test"))

    const_true <- from_json_schema(list(const = TRUE))
    expect_true(schema_validate(const_true, TRUE, mode = "test"))
    expect_false(schema_validate(const_true, FALSE, mode = "test"))
    expect_false(schema_validate(const_true, 1L, mode = "test"))
    expect_false(schema_validate(const_true, NA, mode = "test"))

    const_false <- from_json_schema(list(const = FALSE))
    expect_true(schema_validate(const_false, FALSE, mode = "test"))
    expect_false(schema_validate(const_false, TRUE, mode = "test"))
    expect_false(schema_validate(const_false, 0L, mode = "test"))

    const_null <- from_json_schema(list(const = NULL))
    expect_true(schema_validate(const_null, NULL, mode = "test"))
    expect_false(schema_validate(const_null, NA, mode = "test"))
    expect_false(schema_validate(const_null, "", mode = "test"))

    str_enum <- from_json_schema(list(enum = list("alpha", "beta")))
    expect_true(schema_validate(str_enum, "alpha", mode = "test"))
    expect_true(schema_validate(str_enum, "beta", mode = "test"))
    expect_false(schema_validate(str_enum, "gamma", mode = "test"))
    expect_false(schema_validate(str_enum, 1L, mode = "test"))

    vec_enum <- from_json_schema(list(enum = c("one", "two")))
    expect_true(schema_validate(vec_enum, "one", mode = "test"))
    expect_false(schema_validate(vec_enum, "three", mode = "test"))

    mixed_enum <- from_json_schema(list(enum = list("auto", 1L, TRUE, NULL)))
    expect_true(schema_validate(mixed_enum, "auto", mode = "test"))
    expect_true(schema_validate(mixed_enum, 1L, mode = "test"))
    expect_true(schema_validate(mixed_enum, 1, mode = "test"))
    expect_true(schema_validate(mixed_enum, TRUE, mode = "test"))
    expect_true(schema_validate(mixed_enum, NULL, mode = "test"))
    expect_false(schema_validate(mixed_enum, "1", mode = "test"))
    expect_false(schema_validate(mixed_enum, "TRUE", mode = "test"))
    expect_false(schema_validate(mixed_enum, FALSE, mode = "test"))
    expect_false(schema_validate(mixed_enum, 2L, mode = "test"))
    expect_false(schema_validate(mixed_enum, NA, mode = "test"))
})

test_that("from_json_schema() imports and validates object constraints", {
    open_obj <- from_json_schema(list(
        type = "object",
        properties = list(
            id = list(type = "integer", minimum = 1L),
            label = list(type = "string")
        ),
        required = list("id"),
        additionalProperties = TRUE,
        minProperties = 1L,
        maxProperties = 3L
    ))
    expect_true(schema_validate(open_obj, list(id = 1L), mode = "test"))
    expect_true(schema_validate(open_obj, list(id = 1L, label = "a", extra = TRUE), mode = "test"))
    expect_false(schema_validate(open_obj, list(label = "a"), mode = "test"))
    expect_false(schema_validate(open_obj, list(id = 0L), mode = "test"))
    expect_false(schema_validate(open_obj, list(id = 1L, a = 1, b = 2, c = 3), mode = "test"))
    expect_false(schema_validate(open_obj, list(1L), mode = "test"))

    closed_obj <- from_json_schema(list(
        type = "object",
        properties = list(
            id = list(type = "integer"),
            name = list(type = "string")
        ),
        required = "id",
        additionalProperties = FALSE
    ))
    expect_true(schema_validate(closed_obj, list(id = 1L), mode = "test"))
    expect_true(schema_validate(closed_obj, list(id = 1L, name = "ok"), mode = "test"))
    expect_false(schema_validate(closed_obj, list(id = 1L, extra = "no"), mode = "test"))
    expect_false(schema_validate(closed_obj, list(name = "ok"), mode = "test"))

    pattern_and_rest_obj <- from_json_schema(list(
        type = "object",
        properties = list(
            id = list(type = "integer")
        ),
        patternProperties = list(
            "^meta_" = list(type = "string"),
            "_flag$" = list(type = "boolean")
        ),
        additionalProperties = list(type = "number")
    ))
    expect_true(schema_validate(
        pattern_and_rest_obj,
        list(id = 1L, meta_tag = "v1", active_flag = TRUE, score = 2.5),
        mode = "test"
    ))
    expect_false(schema_validate(
        pattern_and_rest_obj,
        list(id = 1L, meta_tag = 99L),
        mode = "test"
    ))
    expect_false(schema_validate(
        pattern_and_rest_obj,
        list(id = 1L, active_flag = "yes"),
        mode = "test"
    ))
    expect_false(schema_validate(
        pattern_and_rest_obj,
        list(id = 1L, score = "not-num"),
        mode = "test"
    ))
})

test_that("from_json_schema() handles arrays in 'r' and 'json' representations", {
    str_arr_schema <- list(
        type = "array",
        minItems = 1L,
        maxItems = 3L,
        uniqueItems = TRUE,
        items = list(type = "string", minLength = 2L, pattern = "^[a-z]+$")
    )

    r_str_arr <- from_json_schema(str_arr_schema, representation = "r")
    expect_true(schema_validate(r_str_arr, c("ab", "cd"), mode = "test"))
    expect_false(schema_validate(r_str_arr, character(), mode = "test"))
    expect_false(schema_validate(r_str_arr, c("ab", "cd", "ef", "gh"), mode = "test"))
    expect_false(schema_validate(r_str_arr, c("ab", "ab"), mode = "test"))
    expect_false(schema_validate(r_str_arr, c("a"), mode = "test"))
    expect_false(schema_validate(r_str_arr, c("AB"), mode = "test"))
    expect_false(schema_validate(r_str_arr, c("ab", NA_character_), mode = "test"))

    r_num_arr <- from_json_schema(
        list(type = "array", items = list(type = "number", minimum = 0, maximum = 1)),
        representation = "r"
    )
    expect_true(schema_validate(r_num_arr, c(0, 0.5, 1), mode = "test"))
    expect_false(schema_validate(r_num_arr, c(0, 1.5), mode = "test"))
    expect_false(schema_validate(r_num_arr, c(0, NA_real_), mode = "test"))

    r_int_arr <- from_json_schema(
        list(type = "array", items = list(type = "integer", minimum = 1L, maximum = 10L)),
        representation = "r"
    )
    expect_true(schema_validate(r_int_arr, c(1L, 5L, 10L), mode = "test"))
    expect_false(schema_validate(r_int_arr, c(1, 2.5), mode = "test"))
    expect_false(schema_validate(r_int_arr, c(0L, 5L), mode = "test"))

    r_bool_arr <- from_json_schema(
        list(type = "array", items = list(type = "boolean"), minItems = 1L),
        representation = "r"
    )
    expect_true(schema_validate(r_bool_arr, c(TRUE, FALSE), mode = "test"))
    expect_false(schema_validate(r_bool_arr, c(TRUE, NA), mode = "test"))
    expect_false(schema_validate(r_bool_arr, logical(), mode = "test"))

    obj_arr_schema <- list(
        type = "array",
        minItems = 1L,
        items = list(
            type = "object",
            properties = list(id = list(type = "integer")),
            required = list("id")
        )
    )
    r_obj_arr <- from_json_schema(obj_arr_schema, representation = "r")
    expect_true(schema_validate(r_obj_arr, list(list(id = 1L), list(id = 2L)), mode = "test"))
    expect_false(schema_validate(r_obj_arr, list(), mode = "test"))
    expect_false(schema_validate(r_obj_arr, list(a = list(id = 1L)), mode = "test"))
    expect_false(schema_validate(r_obj_arr, list(list(id = "bad")), mode = "test"))

    tuple_open <- from_json_schema(
        list(
            type = "array",
            prefixItems = list(
                list(type = "string"),
                list(type = "integer")
            )
        ),
        representation = "r"
    )
    expect_true(schema_validate(tuple_open, list("x", 1L), mode = "test"))
    expect_true(schema_validate(tuple_open, list("x", 1L, TRUE), mode = "test"))
    expect_false(schema_validate(tuple_open, list("x", "bad"), mode = "test"))

    tuple_closed <- from_json_schema(
        list(
            type = "array",
            prefixItems = list(
                list(type = "string"),
                list(type = "integer")
            ),
            items = FALSE
        ),
        representation = "r"
    )
    expect_true(schema_validate(tuple_closed, list("x", 1L), mode = "test"))
    expect_true(schema_validate(tuple_closed, list("x"), mode = "test"))
    expect_false(schema_validate(tuple_closed, list("x", 1L, "extra"), mode = "test"))

    tuple_with_rest <- from_json_schema(
        list(
            type = "array",
            prefixItems = list(list(type = "string")),
            items = list(type = "integer")
        ),
        representation = "r"
    )
    expect_true(schema_validate(tuple_with_rest, list("x", 1L, 2L), mode = "test"))
    expect_false(schema_validate(tuple_with_rest, list("x", 1L, "bad"), mode = "test"))

    json_str_arr <- from_json_schema(
        list(type = "array", items = list(type = "string")),
        representation = "json"
    )
    expect_true(schema_validate(json_str_arr, list("a"), mode = "test"))
    expect_true(schema_validate(json_str_arr, list("a", "b"), mode = "test"))
    expect_true(schema_validate(json_str_arr, list(), mode = "test"))
    expect_false(schema_validate(json_str_arr, "a", mode = "test"))
    expect_false(schema_validate(json_str_arr, c("a", "b"), mode = "test"))
    expect_false(schema_validate(json_str_arr, list(a = "a"), mode = "test"))
    expect_false(schema_validate(json_str_arr, list("a", 1L), mode = "test"))

    json_nested <- from_json_schema(
        list(
            type = "array",
            items = list(
                anyOf = list(
                    list(type = "string"),
                    list(type = "array", items = list(type = "integer"))
                )
            )
        ),
        representation = "json"
    )
    expect_true(schema_validate(json_nested, list("x", list(1L, 2L)), mode = "test"))
    expect_false(schema_validate(json_nested, list("x", c(1L, 2L)), mode = "test"))
    expect_false(schema_validate(json_nested, list("x", list("bad")), mode = "test"))
})

test_that("from_json_schema() handles $defs, $ref, JSON Pointer escaping, and cycles", {
    schema <- list(
        `$defs` = list(
            `foo~bar` = list(type = "string", minLength = 1L),
            item = list(
                type = "object",
                properties = list(
                    name = list(`$ref` = "#/$defs/foo~0bar")
                ),
                required = list("name")
            )
        ),
        type = "object",
        properties = list(
            entry = list(`$ref` = "#/$defs/item")
        ),
        required = list("entry")
    )

    doc <- from_json_schema(schema)
    expect_named(doc@defs, c("foo~bar", "item"))
    expect_true(schema_validate(doc, list(entry = list(name = "ok")), mode = "test"))
    expect_false(schema_validate(doc, list(entry = list(name = "")), mode = "test"))

    cyclic <- from_json_schema(list(
        `$defs` = list(
            node = list(
                type = "object",
                properties = list(
                    next_node = list(`$ref` = "#/$defs/node")
                )
            )
        ),
        `$ref` = "#/$defs/node"
    ))
    expect_error(schema_flatten(cyclic), "cycle|circular|recursive", ignore.case = TRUE)

    expect_error(
        from_json_schema(list(
            `$defs` = list(a = list(type = "string")),
            `$ref` = "#/$defs/missing"
        ))
    )
})

test_that("from_json_schema() handles allOf, anyOf, oneOf, and not combinators", {
    all_doc <- from_json_schema(list(
        allOf = list(
            list(type = "string", minLength = 2L),
            list(type = "string", pattern = "^[a-z]+$")
        )
    ))
    expect_true(schema_validate(all_doc, "abc", mode = "test"))
    expect_false(schema_validate(all_doc, "a", mode = "test"))
    expect_false(schema_validate(all_doc, "ABC", mode = "test"))

    any_doc <- from_json_schema(list(
        anyOf = list(
            list(type = "integer"),
            list(type = "string", pattern = "^[0-9]+$")
        )
    ))
    expect_true(schema_validate(any_doc, 10L, mode = "test"))
    expect_true(schema_validate(any_doc, "10", mode = "test"))
    expect_false(schema_validate(any_doc, "ten", mode = "test"))
    expect_false(schema_validate(any_doc, TRUE, mode = "test"))

    one_doc <- from_json_schema(list(
        oneOf = list(
            list(type = "integer", minimum = 0L, maximum = 10L),
            list(type = "integer", minimum = 5L, maximum = 15L)
        )
    ))
    expect_true(schema_validate(one_doc, 2L, mode = "test"))
    expect_true(schema_validate(one_doc, 12L, mode = "test"))
    expect_false(schema_validate(one_doc, 7L, mode = "test"))
    expect_false(schema_validate(one_doc, 20L, mode = "test"))

    not_doc <- from_json_schema(list(
        allOf = list(
            list(type = "string"),
            list(not = list(const = "forbidden"))
        )
    ))
    expect_true(schema_validate(not_doc, "allowed", mode = "test"))
    expect_false(schema_validate(not_doc, "forbidden", mode = "test"))
    expect_false(schema_validate(not_doc, 1L, mode = "test"))
})

test_that("from_json_schema() errors loudly on unsupported keywords and invalid inputs", {
    unsupported_cases <- list(
        format = list(type = "string", format = "date-time"),
        if_then_else = list(
            type = "object",
            `if` = list(properties = list(kind = list(const = "a"))),
            `then` = list(required = list("x")),
            `else` = list(required = list("y"))
        ),
        unevaluatedProperties = list(type = "object", unevaluatedProperties = FALSE),
        unevaluatedItems = list(type = "array", unevaluatedItems = FALSE),
        contains = list(type = "array", contains = list(type = "string")),
        dependentRequired = list(type = "object", dependentRequired = list(a = list("b"))),
        dependentSchemas = list(type = "object", dependentSchemas = list(a = list(required = list("b")))),
        propertyNames = list(type = "object", propertyNames = list(pattern = "^[a-z]+$")),
        multipleOf = list(type = "number", multipleOf = 2),
        exclusiveMinimum = list(type = "number", exclusiveMinimum = 0),
        exclusiveMaximum = list(type = "number", exclusiveMaximum = 10),
        addl_false_with_pattern = list(
            type = "object",
            patternProperties = list("^x_" = list(type = "string")),
            additionalProperties = FALSE
        ),
        remote_ref = list(`$ref` = "https://example.com/other.json"),
        non_defs_ref = list(`$ref` = "#/properties/a"),
        defs_key_with_slash = list(
            `$defs` = list("a/b" = list(type = "string")),
            `$ref` = "#/$defs/a~1b"
        ),
        ref_with_escaped_slash = list(
            `$defs` = list(a = list(type = "string")),
            `$ref` = "#/$defs/a~1b"
        ),
        draft_07_schema = list(
            `$schema` = "http://json-schema.org/draft-07/schema#",
            type = "string"
        ),
        non_scalar_const = list(const = list(a = 1L)),
        non_scalar_enum = list(enum = list("ok", list(a = 1L))),
        unique_items_object_array = list(
            type = "array",
            uniqueItems = TRUE,
            items = list(type = "object", properties = list(id = list(type = "integer")))
        ),
        unknown_keyword = list(type = "string", unknownKeyword = TRUE)
    )

    for (nm in names(unsupported_cases)) {
        expect_error(
            from_json_schema(unsupported_cases[[nm]]),
            info = sprintf("Expected error for unsupported case: %s", nm)
        )
    }

    expect_error(from_json_schema("not a list"))
})

test_that("to_json_schema() emits Draft 2020-12 metadata, protects length-1 arrays, and has zero-noise x-schemate", {
    skip_if_not_installed("jsonlite")

    doc <- schema_doc(list(
        `$defs` = list(
            tag = list(
                description = "A single tag",
                check = list(kind = "string", min.chars = 1L)
            )
        ),
        description = "Clean JSON-equivalent payload",
        check = list(kind = "list"),
        keys = list(
            type = "named",
            must.include = "id",
            subset.of = c("id", "status", "tag", "pair", "mixed", "choice_one", "only_all")
        ),
        fields = list(
            id = list(check = list(kind = "int", lower = 1)),
            status = list(check = list(kind = "choice", choices = c("open", "closed"))),
            tag = list(`$ref` = "#/$defs/tag"),
            pair = list(
                check = list(kind = "list", min.len = 1L, max.len = 1L),
                keys = list(type = "unnamed"),
                positions = list(list(check = list(kind = "string")))
            ),
            mixed = list(any = list(
                list(kind = "string"),
                list(kind = "null")
            )),
            choice_one = list(check = list(kind = "choice", choices = "only")),
            only_all = list(all = list(list(kind = "string")))
        )
    ))

    js <- to_json_schema(
        doc,
        id = "https://example.com/clean.schema.json",
        title = "Clean Payload"
    )

    expect_equal(js$`$schema`, "https://json-schema.org/draft/2020-12/schema")
    expect_equal(js$`$id`, "https://example.com/clean.schema.json")
    expect_equal(js$title, "Clean Payload")
    expect_equal(js$description, "Clean JSON-equivalent payload")
    expect_named(js$`$defs`, "tag")
    expect_false(has_x_schemate(js))

    json_txt <- as.character(jsonlite::toJSON(js, auto_unbox = TRUE, null = "null", pretty = TRUE))
    parsed <- parse_json_schema_text(json_txt)

    expect_true(is.list(parsed$required) && length(parsed$required) == 1L)
    expect_equal(parsed$required[[1L]], "id")
    expect_true(is.list(parsed$properties$pair$prefixItems) && length(parsed$properties$pair$prefixItems) == 1L)
    expect_true(is.list(parsed$properties$only_all$allOf) && length(parsed$properties$only_all$allOf) == 1L)
    expect_true(is.list(parsed$properties$mixed$type) || is.list(parsed$properties$mixed$anyOf))
    if (!is.null(parsed$properties$choice_one$enum)) {
        expect_true(is.list(parsed$properties$choice_one$enum) && length(parsed$properties$choice_one$enum) == 1L)
    }

    flat_js <- to_json_schema(schema_flatten(doc))
    expect_equal(flat_js$`$schema`, "https://json-schema.org/draft/2020-12/schema")
    expect_false(has_x_schemate(flat_js))

    node_js <- to_json_schema(doc@root@exact[[1L]]@target)
    expect_equal(node_js$`$schema`, "https://json-schema.org/draft/2020-12/schema")
    expect_false(has_x_schemate(node_js))
})

test_that("to_json_schema() and from_json_schema() round-trip losslessly with extensions = TRUE", {
    skip_if_not_installed("jsonlite")

    cases <- list(
        version_and_count = schema_doc(list(
            version = "2.1.0",
            check = list(kind = "count", positive = TRUE)
        )),
        integer_vs_integerish = schema_doc(list(
            check = list(kind = "list"),
            fields = list(
                strict_int = list(check = list(kind = "integer", any.missing = FALSE, lower = 0L)),
                approx_int = list(check = list(kind = "integerish", any.missing = FALSE, lower = 0)),
                strict_dbl = list(check = list(kind = "double", any.missing = FALSE, lower = 0)),
                approx_num = list(check = list(kind = "numeric", any.missing = FALSE, lower = 0))
            )
        )),
        groups_doc = schema_doc(list(
            check = list(kind = "list"),
            groups = list(
                list(names = c("first", "last"), check = list(kind = "string", min.chars = 1L))
            )
        )),
        data_frame_doc = schema_doc(list(
            check = list(kind = "data_frame"),
            keys = list(type = "unique", must.include = "id"),
            fields = list(
                id = list(check = list(kind = "integer", any.missing = FALSE)),
                label = list(check = list(kind = "character", any.missing = FALSE))
            )
        )),
        data_table_doc = schema_doc(list(
            check = list(kind = "data_table"),
            fields = list(
                x = list(check = list(kind = "numeric", any.missing = FALSE))
            )
        )),
        tibble_doc = schema_doc(list(
            check = list(kind = "tibble"),
            fields = list(
                flag = list(check = list(kind = "logical", any.missing = FALSE))
            )
        )),
        factor_doc = schema_doc(list(
            check = list(kind = "factor", levels = c("low", "high"), any.missing = FALSE)
        )),
        date_and_posixct = schema_doc(list(
            check = list(kind = "list"),
            fields = list(
                day = list(check = list(kind = "date", any.missing = FALSE)),
                ts = list(check = list(kind = "posixct", any.missing = FALSE))
            )
        )),
        bare_list_doc = schema_doc(list(
            check = list(kind = "list")
        )),
        ignore_case_doc = schema_doc(list(
            check = list(kind = "string", pattern = "^abc$", ignore.case = TRUE)
        )),
        keys_identical_to = schema_doc(list(
            check = list(kind = "list"),
            keys = list(identical.to = c("a", "b")),
            fields = list(
                a = list(check = list(kind = "string")),
                b = list(check = list(kind = "int"))
            )
        )),
        keys_unique = schema_doc(list(
            check = list(kind = "list"),
            keys = list(type = "unique", must.include = "id"),
            fields = list(
                id = list(check = list(kind = "int"))
            )
        )),
        named_leaf_character = schema_doc(list(
            check = list(kind = "character", any.missing = FALSE),
            keys = list(type = "named")
        )),
        named_leaf_string = schema_doc(list(
            check = list(kind = "string"),
            keys = list(type = "named")
        )),
        fields_without_keys = schema_doc(list(
            check = list(kind = "list"),
            fields = list(
                id = list(check = list(kind = "int"))
            )
        )),
        list_no_missing = schema_doc(list(
            check = list(kind = "list", any.missing = FALSE),
            keys = list(type = "named"),
            fields = list(
                a = list(check = list(kind = "string"))
            )
        )),
        char_default_missing = schema_doc(list(
            check = list(kind = "character")
        )),
        number_nonfinite = schema_doc(list(
            check = list(kind = "number")
        )),
        unnamed_scalar_rest_r = schema_doc(list(
            check = list(kind = "list"),
            keys = list(type = "unnamed"),
            rest = list(check = list(kind = "string"))
        )),
        posixct_with_bounds = schema_doc(list(
            check = list(kind = "list"),
            fields = list(
                utc_ts = list(check = list(
                    kind = "posixct",
                    any.missing = FALSE,
                    lower = as.POSIXct("2025-01-01 00:00:00.123456", tz = "UTC"),
                    upper = as.POSIXct("2025-12-31 23:59:59.987654", tz = "UTC")
                )),
                tz_ts = list(check = list(
                    kind = "posixct",
                    any.missing = FALSE,
                    lower = as.POSIXct("2025-06-01 12:30:45.25", tz = "America/New_York")
                )),
                local_ts = list(check = list(
                    kind = "posixct",
                    lower = as.POSIXct("2025-01-01 00:00:00", tz = "")
                )),
                date_bounds = list(check = list(
                    kind = "date",
                    any.missing = FALSE,
                    lower = as.Date("2025-01-01"),
                    upper = as.Date("2025-12-31")
                ))
            )
        )),
        subset_non_string = schema_doc(list(
            check = list(kind = "list"),
            fields = list(
                int_sub = list(check = list(kind = "subset", choices = c(1L, 2L, 3L))),
                num_sub = list(check = list(kind = "subset", choices = c(1.5, 2.5))),
                lgl_sub = list(check = list(kind = "subset", choices = c(TRUE, FALSE)))
            )
        )),
        named_list_null_ok = schema_doc(list(
            check = list(kind = "list", null.ok = TRUE),
            keys = list(type = "named"),
            fields = list(
                id = list(check = list(kind = "int"))
            )
        )),
        edge_choices = schema_doc(list(
            check = list(kind = "list"),
            fields = list(
                empty_choice = list(check = list(kind = "choice", choices = character())),
                na_choice = list(check = list(kind = "choice", choices = c("a", NA_character_))),
                inf_choice = list(check = list(kind = "choice", choices = c(1, Inf, -Inf))),
                nan_choice = list(check = list(kind = "choice", choices = c(1, NaN))),
                na_nullable_choice = list(check = list(kind = "choice", choices = c("a", NA_character_), null.ok = TRUE)),
                empty_subset = list(check = list(kind = "subset", choices = character()))
            )
        ))
    )

    for (nm in names(cases)) {
        doc <- cases[[nm]]
        js <- to_json_schema(doc, extensions = TRUE)
        rt_mem <- from_json_schema(js, extensions = TRUE)
        expect_equal(as.list(rt_mem), as.list(doc), info = sprintf("In-memory round-trip failed for: %s", nm))

        json_txt <- as.character(jsonlite::toJSON(js, auto_unbox = TRUE, null = "null"))
        rt_json <- from_json_schema(parse_json_schema_text(json_txt), extensions = TRUE)
        expect_equal(as.list(rt_json), as.list(doc), info = sprintf("JSON round-trip failed for: %s", nm))

        json_default_null <- as.character(jsonlite::toJSON(js, auto_unbox = TRUE))
        rt_default_null <- from_json_schema(parse_json_schema_text(json_default_null), extensions = TRUE)
        expect_equal(
            as.list(rt_default_null),
            as.list(doc),
            info = sprintf("JSON (default null) round-trip failed for: %s", nm)
        )
    }
})

test_that("extensions = FALSE enforces strict pure export and ignores x-schemate on import", {
    strict_fail_cases <- list(
        data_frame = schema_doc(list(check = list(kind = "data_frame"))),
        factor = schema_doc(list(check = list(kind = "factor", levels = c("a", "b")))),
        fn = schema_doc(list(check = list(kind = "function"))),
        ignore_case = schema_doc(list(check = list(kind = "string", pattern = "^abc$", ignore.case = TRUE))),
        keys_identical = schema_doc(list(
            check = list(kind = "list"),
            keys = list(identical.to = c("a", "b")),
            fields = list(
                a = list(check = list(kind = "string")),
                b = list(check = list(kind = "int"))
            )
        )),
        keys_unique = schema_doc(list(
            check = list(kind = "list"),
            keys = list(type = "unique", must.include = "a"),
            fields = list(
                a = list(check = list(kind = "string"))
            )
        )),
        list_no_missing = schema_doc(list(
            check = list(kind = "list", any.missing = FALSE),
            keys = list(type = "named"),
            fields = list(
                a = list(check = list(kind = "string"))
            )
        )),
        char_any_missing = schema_doc(list(
            check = list(kind = "character", any.missing = TRUE)
        )),
        char_default_missing = schema_doc(list(
            check = list(kind = "character")
        )),
        numeric_default_missing = schema_doc(list(
            check = list(kind = "numeric", finite = TRUE)
        )),
        integerish_default_missing = schema_doc(list(
            check = list(kind = "integerish")
        )),
        logical_default_missing = schema_doc(list(
            check = list(kind = "logical")
        )),
        strict_integer = schema_doc(list(
            check = list(kind = "integer", any.missing = FALSE)
        )),
        strict_double = schema_doc(list(
            check = list(kind = "double", any.missing = FALSE, finite = TRUE)
        )),
        unbounded_number = schema_doc(list(
            check = list(kind = "number")
        )),
        unbounded_numeric = schema_doc(list(
            check = list(kind = "numeric", any.missing = FALSE)
        )),
        bare_list = schema_doc(list(
            check = list(kind = "list")
        )),
        unnamed_scalar_rest_r = schema_doc(list(
            check = list(kind = "list"),
            keys = list(type = "unnamed"),
            rest = list(check = list(kind = "string"))
        )),
        subset_int = schema_doc(list(
            check = list(kind = "subset", choices = c(1L, 2L, 3L))
        )),
        subset_num = schema_doc(list(
            check = list(kind = "subset", choices = c(1.5, 2.5))
        )),
        subset_lgl = schema_doc(list(
            check = list(kind = "subset", choices = c(TRUE, FALSE))
        )),
        fields_no_keys = schema_doc(list(
            check = list(kind = "list"),
            fields = list(a = list(check = list(kind = "string")))
        )),
        patterns_no_keys = schema_doc(list(
            check = list(kind = "list"),
            patterns = list("^x_" = list(check = list(kind = "string")))
        )),
        rest_no_keys = schema_doc(list(
            check = list(kind = "list"),
            rest = list(check = list(kind = "string"))
        )),
        named_list_null_ok = schema_doc(list(
            check = list(kind = "list", null.ok = TRUE),
            keys = list(type = "named"),
            fields = list(a = list(check = list(kind = "string")))
        )),
        choice_empty = schema_doc(list(
            check = list(kind = "choice", choices = character())
        )),
        choice_na = schema_doc(list(
            check = list(kind = "choice", choices = c("a", NA_character_))
        )),
        choice_inf = schema_doc(list(
            check = list(kind = "choice", choices = c(1, Inf))
        )),
        choice_nan = schema_doc(list(
            check = list(kind = "choice", choices = c(1, NaN))
        )),
        choice_na_nullable = schema_doc(list(
            check = list(kind = "choice", choices = c("a", NA_character_), null.ok = TRUE)
        )),
        subset_empty = schema_doc(list(
            check = list(kind = "subset", choices = character())
        ))
    )

    for (nm in names(strict_fail_cases)) {
        expect_error(
            to_json_schema(strict_fail_cases[[nm]], extensions = FALSE),
            info = sprintf("Expected strict pure export error for: %s", nm)
        )
    }

    # Allowed pure exports under extensions = FALSE (zero x-schemate)
    count_js <- to_json_schema(schema_doc(list(check = list(kind = "count"))), extensions = FALSE)
    expect_false(has_x_schemate(count_js))
    expect_equal(count_js$type, "integer")
    expect_equal(count_js$minimum, 0L)

    pos_count_js <- to_json_schema(schema_doc(list(check = list(kind = "count", positive = TRUE))), extensions = FALSE)
    expect_false(has_x_schemate(pos_count_js))
    expect_equal(pos_count_js$type, "integer")
    expect_equal(pos_count_js$minimum, 1L)

    finite_num_js <- to_json_schema(schema_doc(list(check = list(kind = "number", finite = TRUE))), extensions = FALSE)
    expect_false(has_x_schemate(finite_num_js))
    expect_equal(finite_num_js$type, "number")

    bounded_num_js <- to_json_schema(schema_doc(list(check = list(kind = "number", lower = 0, upper = 10))), extensions = FALSE)
    expect_false(has_x_schemate(bounded_num_js))
    expect_equal(bounded_num_js$minimum, 0)
    expect_equal(bounded_num_js$maximum, 10)

    finite_vec_js <- to_json_schema(
        schema_doc(list(check = list(kind = "numeric", any.missing = FALSE, finite = TRUE))),
        extensions = FALSE
    )
    expect_false(has_x_schemate(finite_vec_js))

    unnamed_scalar_rest_json_js <- to_json_schema(
        strict_fail_cases$unnamed_scalar_rest_r,
        representation = "json",
        extensions = FALSE
    )
    expect_false(has_x_schemate(unnamed_scalar_rest_json_js))
    expect_equal(unnamed_scalar_rest_json_js$type, "array")
    expect_equal(unnamed_scalar_rest_json_js$items$type, "string")

    unnamed_null_ok_doc <- schema_doc(list(
        check = list(kind = "list", null.ok = TRUE),
        keys = list(type = "unnamed"),
        rest = list(
            check = list(kind = "list"),
            keys = list(type = "named"),
            fields = list(id = list(check = list(kind = "int")))
        )
    ))
    unnamed_null_ok_js <- to_json_schema(unnamed_null_ok_doc, extensions = FALSE)
    expect_false(has_x_schemate(unnamed_null_ok_js))

    # Empty / NA / non-finite choices never emit invalid Draft 2020-12 enum under extensions = TRUE
    for (nm in c("choice_empty", "choice_na", "choice_inf", "choice_nan", "choice_na_nullable", "subset_empty")) {
        js <- to_json_schema(strict_fail_cases[[nm]], extensions = TRUE)
        expect_null(js$enum, info = sprintf("Expected no invalid `enum` for: %s", nm))
        expect_true(has_x_schemate(js), info = sprintf("Expected x-schemate for: %s", nm))
    }

    # Imported unbounded JSON number/numeric rejects Inf and -Inf
    unbounded_json_num <- from_json_schema(list(type = "number"))
    expect_true(schema_validate(unbounded_json_num, 1.5, mode = "test"))
    expect_false(schema_validate(unbounded_json_num, Inf, mode = "test"))
    expect_false(schema_validate(unbounded_json_num, -Inf, mode = "test"))

    unbounded_json_num_arr <- from_json_schema(list(type = "array", items = list(type = "number")))
    expect_true(schema_validate(unbounded_json_num_arr, c(1, 2.5), mode = "test"))
    expect_false(schema_validate(unbounded_json_num_arr, c(1, Inf), mode = "test"))
    expect_false(schema_validate(unbounded_json_num_arr, c(-Inf, 2), mode = "test"))

    list_any_missing_ok <- schema_doc(list(
        check = list(kind = "list", any.missing = TRUE),
        keys = list(type = "named"),
        fields = list(
            a = list(check = list(kind = "string"))
        )
    ))
    list_any_missing_js <- to_json_schema(list_any_missing_ok, extensions = FALSE)
    expect_false(has_x_schemate(list_any_missing_js))

    vec_doc <- schema_doc(list(check = list(kind = "character", any.missing = FALSE)))
    expect_error(to_json_schema(vec_doc, representation = "json", extensions = FALSE))
    vec_json_js <- to_json_schema(vec_doc, representation = "json", extensions = TRUE)
    expect_true(has_x_schemate(vec_json_js))
    expect_equal(
        as.list(from_json_schema(vec_json_js, representation = "json", extensions = TRUE)),
        as.list(vec_doc)
    )

    pure_with_groups_and_version <- schema_doc(list(
        version = "1.0.0",
        check = list(kind = "list"),
        keys = list(type = "named", must.include = c("first", "last")),
        groups = list(
            list(names = c("first", "last"), check = list(kind = "string", min.chars = 1L))
        )
    ))

    pure_js <- to_json_schema(pure_with_groups_and_version, extensions = FALSE)
    expect_false(has_x_schemate(pure_js))
    expect_named(pure_js$properties, c("first", "last"))

    ext_js <- to_json_schema(
        schema_doc(list(
            version = "3.0.0",
            check = list(kind = "list"),
            groups = list(
                list(names = c("a", "b"), check = list(kind = "string", min.chars = 1L))
            )
        )),
        extensions = TRUE
    )
    expect_true(has_x_schemate(ext_js))

    ignored <- from_json_schema(ext_js, extensions = FALSE)
    expect_null(ignored@version)
    expect_true(schema_validate(ignored, list(a = "x", b = "y"), mode = "test"))
    expect_false(schema_validate(ignored, list(a = "", b = "y"), mode = "test"))
    expect_null(as.list(ignored)$groups)
    expect_named(as.list(ignored)$fields, c("a", "b"))
})

test_that("realistic shift-workflow-config JSON Schema round-trips and validates payloads", {
    skip_if_not_installed("jsonlite")

    workflow_schema <- list(
        `$schema` = "https://json-schema.org/draft/2020-12/schema",
        `$id` = "https://example.com/schemas/shift-workflow-config.json",
        title = "Shift Workflow Config",
        description = "End-to-end climate morphing workflow configuration",
        `$defs` = list(
            non_empty_string = list(
                type = "string",
                minLength = 1L
            ),
            site = list(
                type = "object",
                properties = list(
                    id = list(`$ref` = "#/$defs/non_empty_string"),
                    epw = list(`$ref` = "#/$defs/non_empty_string"),
                    coords = list(
                        type = "array",
                        prefixItems = list(
                            list(type = "number", minimum = -90, maximum = 90),
                            list(type = "number", minimum = -180, maximum = 180)
                        ),
                        items = FALSE,
                        minItems = 2L
                    )
                ),
                required = list("id", "epw"),
                additionalProperties = FALSE
            ),
            transform_step = list(
                type = "object",
                properties = list(
                    method = list(enum = list("shift", "stretch", "combined")),
                    variable = list(`$ref` = "#/$defs/non_empty_string"),
                    scale = list(type = "number", minimum = 0)
                ),
                required = list("method", "variable"),
                additionalProperties = FALSE
            )
        ),
        type = "object",
        properties = list(
            sites = list(
                type = "array",
                minItems = 1L,
                items = list(`$ref` = "#/$defs/site")
            ),
            climate = list(
                type = "object",
                properties = list(
                    scenario = list(enum = list("ssp126", "ssp245", "ssp585")),
                    model = list(type = list("string", "null"), minLength = 1L),
                    variables = list(
                        type = "array",
                        minItems = 1L,
                        uniqueItems = TRUE,
                        items = list(type = "string", minLength = 1L)
                    ),
                    horizon = list(type = "integer", minimum = 2020L, maximum = 2100L)
                ),
                required = list("scenario", "variables"),
                additionalProperties = FALSE
            ),
            transform = list(
                anyOf = list(
                    list(`$ref` = "#/$defs/transform_step"),
                    list(
                        type = "array",
                        minItems = 1L,
                        items = list(`$ref` = "#/$defs/transform_step")
                    )
                )
            ),
            control = list(
                type = "object",
                properties = list(
                    parallel = list(type = "boolean"),
                    workers = list(type = "integer", minimum = 1L),
                    overwrite = list(type = "boolean")
                ),
                required = list("parallel"),
                additionalProperties = FALSE
            )
        ),
        required = list("sites", "climate", "transform", "control"),
        additionalProperties = FALSE
    )

    doc <- from_json_schema(workflow_schema)
    flat <- schema_flatten(doc)

    valid_single_transform <- list(
        sites = list(
            list(id = "sg", epw = "SGP_Singapore.epw", coords = list(1.35, 103.82))
        ),
        climate = list(
            scenario = "ssp245",
            model = NULL,
            variables = c("tas", "hurs"),
            horizon = 2050L
        ),
        transform = list(method = "shift", variable = "tas", scale = 1.0),
        control = list(parallel = TRUE, workers = 4L, overwrite = FALSE)
    )

    valid_multi_transform <- valid_single_transform
    valid_multi_transform$climate$model <- "ACCESS-CM2"
    valid_multi_transform$transform <- list(
        list(method = "shift", variable = "tas"),
        list(method = "stretch", variable = "hurs", scale = 1.2)
    )

    expect_true(schema_validate(doc, valid_single_transform, mode = "test"))
    expect_true(schema_validate(flat, valid_single_transform, mode = "test"))
    expect_true(schema_validate(flat, valid_multi_transform, mode = "test"))

    bad_site_missing_epw <- valid_single_transform
    bad_site_missing_epw$sites[[1L]]$epw <- NULL
    expect_match(
        schema_validate(flat, bad_site_missing_epw, mode = "check", name = "cfg"),
        "cfg\\$sites\\[\\[1\\]\\]"
    )

    bad_control_extra <- valid_single_transform
    bad_control_extra$control$unknown_flag <- TRUE
    expect_match(
        schema_validate(flat, bad_control_extra, mode = "check", name = "cfg"),
        "cfg\\$control"
    )

    bad_climate_dup_vars <- valid_single_transform
    bad_climate_dup_vars$climate$variables <- c("tas", "tas")
    expect_match(
        schema_validate(flat, bad_climate_dup_vars, mode = "check", name = "cfg"),
        "cfg\\$climate\\$variables"
    )

    bad_transform <- valid_single_transform
    bad_transform$transform <- list(method = "invalid", variable = "tas")
    expect_match(
        schema_validate(flat, bad_transform, mode = "check", name = "cfg"),
        "cfg\\$transform"
    )

    exported <- to_json_schema(doc, extensions = FALSE)
    expect_false(has_x_schemate(exported))

    tmp <- tempfile(fileext = ".json")
    on.exit(unlink(tmp), add = TRUE)
    schema_write(doc, tmp, format = "json_schema")
    reimported <- schema_read(tmp)

    expect_true(schema_validate(reimported, valid_single_transform, mode = "test"))
    expect_true(schema_validate(reimported, valid_multi_transform, mode = "test"))
    expect_false(schema_validate(reimported, bad_site_missing_epw, mode = "test"))
    expect_false(schema_validate(reimported, bad_control_extra, mode = "test"))
    expect_false(schema_validate(reimported, bad_climate_dup_vars, mode = "test"))
    expect_false(schema_validate(reimported, bad_transform, mode = "test"))
})

test_that("nullable string enum round-trips with zero x-schemate", {
    skip_if_not_installed("jsonlite")

    doc <- schema_doc(list(
        check = list(kind = "choice", choices = c("a", "b"), null.ok = TRUE)
    ))

    js <- to_json_schema(doc)
    expect_false(has_x_schemate(js))
    expect_equal(js$type, list("string", "null"))
    expect_equal(js$enum, list("a", "b", NULL))

    rt_typed <- from_json_schema(js)
    expect_equal(as.list(rt_typed), as.list(doc))

    rt_untyped <- from_json_schema(list(enum = list("a", "b", NULL)))
    expect_equal(as.list(rt_untyped), as.list(doc))

    for (d in list(rt_typed, rt_untyped)) {
        expect_true(schema_validate(d, "a", mode = "test"))
        expect_true(schema_validate(d, "b", mode = "test"))
        expect_true(schema_validate(d, NULL, mode = "test"))
        expect_false(schema_validate(d, "c", mode = "test"))
        expect_false(schema_validate(d, 1L, mode = "test"))
        expect_false(schema_validate(d, TRUE, mode = "test"))
        expect_false(schema_validate(d, NA_character_, mode = "test"))
    }

    tmp <- tempfile(fileext = ".json")
    on.exit(unlink(tmp), add = TRUE)
    schema_write(doc, tmp, format = "json_schema")
    raw_txt <- paste(readLines(tmp, warn = FALSE), collapse = "\n")
    expect_false(grepl('"x-schemate"', raw_txt, fixed = TRUE))

    rt_file <- schema_read(tmp)
    expect_equal(as.list(rt_file), as.list(doc))

    single_nullable <- schema_doc(list(
        check = list(kind = "choice", choices = "only", null.ok = TRUE)
    ))
    single_js <- to_json_schema(single_nullable, extensions = FALSE)
    expect_false(has_x_schemate(single_js))
    expect_equal(single_js$type, list("string", "null"))
    expect_equal(single_js$enum, list("only", NULL))
    expect_equal(as.list(from_json_schema(single_js)), as.list(single_nullable))
})

test_that("whole-number bounds outside 32-bit integer range do not overflow", {
    large_int_schema <- list(
        type = "integer",
        minimum = -3e9,
        maximum = 3e9
    )

    doc <- expect_no_warning(from_json_schema(large_int_schema))
    expect_false(is.na(doc@root@value@args$lower))
    expect_false(is.na(doc@root@value@args$upper))
    expect_equal(doc@root@value@args$lower, -3e9)
    expect_equal(doc@root@value@args$upper, 3e9)

    expect_true(schema_validate(doc, 1e9, mode = "test"))
    expect_true(schema_validate(doc, -1e9, mode = "test"))
    expect_true(schema_validate(doc, 0, mode = "test"))
    expect_false(schema_validate(doc, 3e9 + 1, mode = "test"))
    expect_false(schema_validate(doc, -3e9 - 1, mode = "test"))
    expect_false(schema_validate(doc, 1.5, mode = "test"))

    large_num_doc <- expect_no_warning(from_json_schema(list(
        type = "number",
        minimum = -3e9,
        maximum = 3e9
    )))
    expect_equal(large_num_doc@root@value@args$lower, -3e9)
    expect_equal(large_num_doc@root@value@args$upper, 3e9)
    expect_true(schema_validate(large_num_doc, 3e9, mode = "test"))
    expect_true(schema_validate(large_num_doc, -3e9, mode = "test"))
    expect_false(schema_validate(large_num_doc, 3e9 + 1, mode = "test"))
    expect_false(schema_validate(large_num_doc, -3e9 - 1, mode = "test"))

    exported <- expect_no_warning(to_json_schema(doc, extensions = FALSE))
    expect_false(has_x_schemate(exported))
    expect_equal(exported$minimum, -3e9)
    expect_equal(exported$maximum, 3e9)
    expect_equal(as.list(from_json_schema(exported)), as.list(doc))

    large_const <- expect_no_warning(from_json_schema(list(const = 3e9)))
    expect_true(schema_validate(large_const, 3e9, mode = "test"))
    expect_false(schema_validate(large_const, 3e9 + 1, mode = "test"))
    expect_false(schema_validate(large_const, 3e9 + 0.5, mode = "test"))

    large_num_arr <- expect_no_warning(from_json_schema(list(
        type = "array",
        items = list(type = "number", minimum = -5e9, maximum = 5e9)
    )))
    expect_true(schema_validate(large_num_arr, c(-5e9, 0, 5e9), mode = "test"))
    expect_false(schema_validate(large_num_arr, c(5e9 + 1), mode = "test"))
})

test_that("POSIXct bounds preserve exact sub-second timestamps and tzone across schema_write/schema_read", {
    skip_if_not_installed("jsonlite")

    t_low_utc <- as.POSIXct("2025-01-01 00:00:00.123456", tz = "UTC")
    t_high_utc <- as.POSIXct("2025-12-31 23:59:59.987654", tz = "UTC")
    t_low_ny <- as.POSIXct("2025-06-01 12:30:45.25", tz = "America/New_York")
    doc <- schema_doc(list(
        check = list(kind = "list"),
        keys = list(type = "named"),
        fields = list(
            utc = list(check = list(kind = "posixct", any.missing = FALSE, lower = t_low_utc, upper = t_high_utc)),
            ny = list(check = list(kind = "posixct", any.missing = FALSE, lower = t_low_ny))
        )
    ))

    tmp <- tempfile(fileext = ".json")
    on.exit(unlink(tmp), add = TRUE)
    schema_write(doc, tmp, format = "json_schema")
    rt <- schema_read(tmp)

    expect_equal(as.list(rt), as.list(doc))
    utc_args <- rt@root@exact[[1L]]@target@value@args
    ny_args <- rt@root@exact[[2L]]@target@value@args
    expect_identical(as.numeric(utc_args$lower), as.numeric(t_low_utc))
    expect_identical(as.numeric(utc_args$upper), as.numeric(t_high_utc))
    expect_identical(attr(utc_args$lower, "tzone"), "UTC")
    expect_identical(attr(utc_args$upper, "tzone"), "UTC")
    expect_identical(as.numeric(ny_args$lower), as.numeric(t_low_ny))
    expect_identical(attr(ny_args$lower, "tzone"), "America/New_York")

    expect_true(schema_validate(
        rt,
        list(
            utc = as.POSIXct("2025-06-15 12:00:00", tz = "UTC"),
            ny = as.POSIXct("2025-07-01 00:00:00", tz = "America/New_York")
        ),
        mode = "test"
    ))
    expect_false(schema_validate(
        rt,
        list(
            utc = as.POSIXct("2024-12-31 23:59:59", tz = "UTC"),
            ny = as.POSIXct("2025-07-01 00:00:00", tz = "America/New_York")
        ),
        mode = "test"
    ))
    expect_false(schema_validate(
        rt,
        list(
            utc = as.POSIXct("2025-06-15 12:00:00", tz = "America/New_York"),
            ny = as.POSIXct("2025-07-01 00:00:00", tz = "America/New_York")
        ),
        mode = "test"
    ))
})

test_that("overlapping properties and patternProperties are rejected or preserved via x-schemate", {
    skip_if_not_installed("jsonlite")

    expect_error(
        from_json_schema(list(
            type = "object",
            properties = list(
                id = list(type = "integer"),
                meta_exact = list(type = "integer")
            ),
            patternProperties = list(
                "^meta_" = list(type = "string")
            )
        )),
        "meta_exact.*\\^meta_|\\^meta_.*meta_exact"
    )

    disjoint_doc <- schema_doc(list(
        check = list(kind = "list"),
        keys = list(type = "named"),
        fields = list(id = list(check = list(kind = "int"))),
        patterns = list("^meta_" = list(check = list(kind = "string")))
    ))
    disjoint_js <- to_json_schema(disjoint_doc, extensions = FALSE)
    expect_false(has_x_schemate(disjoint_js))
    expect_equal(as.list(from_json_schema(disjoint_js)), as.list(disjoint_doc))

    overlap_doc <- schema_doc(list(
        check = list(kind = "list"),
        keys = list(type = "named"),
        fields = list(
            id = list(check = list(kind = "int")),
            meta_exact = list(check = list(kind = "int"))
        ),
        patterns = list(
            "^meta_" = list(check = list(kind = "string"))
        )
    ))

    expect_error(
        to_json_schema(overlap_doc, extensions = FALSE),
        "meta_exact.*\\^meta_|\\^meta_.*meta_exact"
    )

    overlap_js <- to_json_schema(overlap_doc, extensions = TRUE)
    expect_true(has_x_schemate(overlap_js))
    expect_true(isTRUE(overlap_js[["x-schemate"]]$pattern_overlap))

    rt_overlap <- from_json_schema(overlap_js, extensions = TRUE)
    expect_equal(as.list(rt_overlap), as.list(overlap_doc))
    expect_true(schema_validate(rt_overlap, list(id = 1L, meta_exact = 2L, meta_other = "ok"), mode = "test"))
    expect_false(schema_validate(rt_overlap, list(id = 1L, meta_exact = "bad", meta_other = "ok"), mode = "test"))
    expect_false(schema_validate(rt_overlap, list(id = 1L, meta_exact = 2L, meta_other = 99L), mode = "test"))

    tmp <- tempfile(fileext = ".json")
    on.exit(unlink(tmp), add = TRUE)
    schema_write(overlap_doc, tmp, format = "json_schema")
    expect_equal(as.list(schema_read(tmp)), as.list(overlap_doc))

    expect_error(
        from_json_schema(overlap_js, extensions = FALSE),
        "meta_exact.*\\^meta_|\\^meta_.*meta_exact"
    )
})

test_that("representation = 'r' propagates atomic array items across combinators and rejects conflicts", {
    split_outer <- from_json_schema(
        list(
            type = "array",
            items = list(type = "string"),
            allOf = list(
                list(minItems = 1L),
                list(maxItems = 3L),
                list(uniqueItems = TRUE)
            )
        ),
        representation = "r"
    )
    expect_true(schema_validate(split_outer, c("a", "b"), mode = "test"))
    expect_false(schema_validate(split_outer, character(), mode = "test"))
    expect_false(schema_validate(split_outer, c("a", "b", "c", "d"), mode = "test"))
    expect_false(schema_validate(split_outer, c("a", "a"), mode = "test"))
    expect_false(schema_validate(split_outer, c(1L, 2L), mode = "test"))

    split_siblings <- from_json_schema(
        list(
            type = "array",
            allOf = list(
                list(items = list(type = "integer")),
                list(minItems = 1L, maxItems = 2L)
            )
        ),
        representation = "r"
    )
    expect_true(schema_validate(split_siblings, c(1L, 2L), mode = "test"))
    expect_false(schema_validate(split_siblings, integer(), mode = "test"))
    expect_false(schema_validate(split_siblings, c(1L, 2L, 3L), mode = "test"))
    expect_false(schema_validate(split_siblings, c("a"), mode = "test"))

    split_any <- from_json_schema(
        list(
            type = "array",
            items = list(type = "string"),
            anyOf = list(
                list(minItems = 2L),
                list(maxItems = 0L)
            )
        ),
        representation = "r"
    )
    expect_true(schema_validate(split_any, c("a", "b"), mode = "test"))
    expect_true(schema_validate(split_any, character(), mode = "test"))
    expect_false(schema_validate(split_any, "a", mode = "test"))

    split_not <- from_json_schema(
        list(
            type = "array",
            items = list(type = "string"),
            not = list(maxItems = 0L)
        ),
        representation = "r"
    )
    expect_true(schema_validate(split_not, c("a"), mode = "test"))
    expect_false(schema_validate(split_not, character(), mode = "test"))

    expect_error(from_json_schema(
        list(
            type = "array",
            items = list(type = "string"),
            allOf = list(list(prefixItems = list(list(type = "string"))))
        ),
        representation = "r"
    ))
    expect_error(from_json_schema(
        list(
            type = "array",
            items = list(type = "string"),
            allOf = list(list(items = list(type = "object")))
        ),
        representation = "r"
    ))
    expect_error(from_json_schema(
        list(
            type = "array",
            items = list(type = "string"),
            allOf = list(list(items = list(type = "integer")))
        ),
        representation = "r"
    ))

    # 1-element type array normalizes to scalar type for compatibility checks
    single_type_arr <- from_json_schema(
        list(
            type = "array",
            items = list(type = list("string")),
            allOf = list(list(items = list(type = "string"), minItems = 1L))
        ),
        representation = "r"
    )
    expect_true(schema_validate(single_type_arr, c("a", "b"), mode = "test"))
    expect_false(schema_validate(single_type_arr, character(), mode = "test"))

    # Non-conjunctive combinators (not / anyOf / oneOf) with their own items/prefixItems do not falsely error
    not_other_items <- from_json_schema(
        list(
            type = "array",
            items = list(type = "string"),
            not = list(items = list(type = "integer"))
        ),
        representation = "r"
    )
    expect_true(schema_validate(not_other_items, c("a", "b"), mode = "test"))

    any_mixed_branch <- from_json_schema(
        list(
            type = "array",
            items = list(type = "string"),
            anyOf = list(
                list(minItems = 2L),
                list(items = list(type = "integer"))
            )
        ),
        representation = "r"
    )
    expect_true(schema_validate(any_mixed_branch, c("a", "b"), mode = "test"))
    expect_false(schema_validate(any_mixed_branch, "a", mode = "test"))

    not_prefix_branch <- from_json_schema(
        list(
            type = "array",
            items = list(type = "string"),
            not = list(prefixItems = list(list(const = "bad")))
        ),
        representation = "r"
    )
    expect_true(schema_validate(not_prefix_branch, c("ok", "fine"), mode = "test"))
})

test_that("unnamed container with x-schemate$check preserves representation = 'r' for nested atomic children", {
    skip_if_not_installed("jsonlite")

    len_nested_atomic <- schema_doc(list(
        check = list(kind = "list", len = 2L),
        keys = list(type = "unnamed"),
        rest = list(check = list(kind = "character", any.missing = FALSE))
    ))
    nullable_nested_positions <- schema_doc(list(
        check = list(kind = "list", null.ok = TRUE),
        keys = list(type = "unnamed"),
        positions = list(
            list(check = list(kind = "character", any.missing = FALSE)),
            list(check = list(kind = "integerish", any.missing = FALSE))
        )
    ))

    for (doc in list(len_nested_atomic, nullable_nested_positions)) {
        js <- to_json_schema(doc, representation = "r", extensions = TRUE)
        rt_mem <- from_json_schema(js, representation = "r", extensions = TRUE)
        expect_equal(as.list(rt_mem), as.list(doc))

        tmp <- tempfile(fileext = ".json")
        on.exit(unlink(tmp), add = TRUE)
        schema_write(doc, tmp, format = "json_schema")
        rt_file <- schema_read(tmp)
        expect_equal(as.list(rt_file), as.list(doc))
    }

    rt_len <- from_json_schema(to_json_schema(len_nested_atomic, extensions = TRUE), extensions = TRUE)
    expect_true(schema_validate(rt_len, list(c("a", "b"), c("c")), mode = "test"))
    expect_false(schema_validate(rt_len, list(c("a")), mode = "test"))

    rt_null <- from_json_schema(to_json_schema(nullable_nested_positions, extensions = TRUE), extensions = TRUE)
    expect_true(schema_validate(rt_null, NULL, mode = "test"))
    expect_true(schema_validate(rt_null, list(c("a", "b"), c(1L, 2L)), mode = "test"))
})

test_that("combined len/n.chars and min/max bounds resolve cleanly or error when unsatisfiable", {
    unsat_len_min <- schema_doc(list(
        check = list(kind = "character", any.missing = FALSE, len = 2L, min.len = 3L)
    ))
    unsat_min_max <- schema_doc(list(
        check = list(kind = "character", any.missing = FALSE, min.len = 5L, max.len = 2L)
    ))

    expect_error(to_json_schema(unsat_len_min, extensions = FALSE))
    expect_error(to_json_schema(unsat_min_max, extensions = FALSE))

    for (doc in list(unsat_len_min, unsat_min_max)) {
        js <- to_json_schema(doc, extensions = TRUE)
        expect_null(js$minItems)
        expect_null(js$maxItems)
        expect_true(has_x_schemate(js))
        expect_equal(as.list(from_json_schema(js, extensions = TRUE)), as.list(doc))
    }

    sat_len_min <- schema_doc(list(
        check = list(kind = "character", any.missing = FALSE, len = 2L, min.len = 1L)
    ))
    sat_len_pure <- to_json_schema(sat_len_min, extensions = FALSE)
    expect_false(has_x_schemate(sat_len_pure))
    expect_equal(sat_len_pure$minItems, 2L)
    expect_equal(sat_len_pure$maxItems, 2L)

    sat_len_ext <- to_json_schema(sat_len_min, extensions = TRUE)
    expect_equal(as.list(from_json_schema(sat_len_ext, extensions = TRUE)), as.list(sat_len_min))

    if ("max.chars" %in% names(formals(checkmate::check_string))) {
        unsat_str_exact <- schema_doc(list(
            check = list(kind = "string", n.chars = 2L, max.chars = 1L)
        ))
        unsat_str_range <- schema_doc(list(
            check = list(kind = "string", min.chars = 5L, max.chars = 2L)
        ))

        expect_error(to_json_schema(unsat_str_exact, extensions = FALSE))
        expect_error(to_json_schema(unsat_str_range, extensions = FALSE))

        for (doc in list(unsat_str_exact, unsat_str_range)) {
            js <- to_json_schema(doc, extensions = TRUE)
            expect_null(js$minLength)
            expect_null(js$maxLength)
            expect_true(has_x_schemate(js))
            expect_equal(as.list(from_json_schema(js, extensions = TRUE)), as.list(doc))
        }

        sat_str_exact <- schema_doc(list(
            check = list(kind = "string", n.chars = 2L, min.chars = 1L)
        ))
        sat_str_pure <- to_json_schema(sat_str_exact, extensions = FALSE)
        expect_false(has_x_schemate(sat_str_pure))
        expect_equal(sat_str_pure$minLength, 2L)
        expect_equal(sat_str_pure$maxLength, 2L)

        sat_str_ext <- to_json_schema(sat_str_exact, extensions = TRUE)
        expect_equal(as.list(from_json_schema(sat_str_ext, extensions = TRUE)), as.list(sat_str_exact))
    }
})

test_that("order-independent keys sets and doubly-bounded numbers emit zero x-schemate", {
    reordered_keys_doc <- schema_doc(list(
        check = list(kind = "list"),
        keys = list(
            type = "named",
            must.include = c("b", "a"),
            subset.of = c("c", "b", "a")
        ),
        fields = list(
            a = list(check = list(kind = "string")),
            b = list(check = list(kind = "int")),
            c = list(check = list(kind = "flag"))
        )
    ))

    js_ext <- to_json_schema(reordered_keys_doc, extensions = TRUE)
    expect_false(has_x_schemate(js_ext))
    js_pure <- to_json_schema(reordered_keys_doc, extensions = FALSE)
    expect_false(has_x_schemate(js_pure))

    rt_reordered <- from_json_schema(js_ext)
    expect_true(schema_validate(rt_reordered, list(a = "ok", b = 1L), mode = "test"))
    expect_true(schema_validate(rt_reordered, list(b = 1L, a = "ok", c = TRUE), mode = "test"))
    expect_false(schema_validate(rt_reordered, list(a = "ok"), mode = "test"))
    expect_false(schema_validate(rt_reordered, list(a = "ok", b = 1L, d = 2L), mode = "test"))

    # identical.to remains order-sensitive
    ordered_identical_doc <- schema_doc(list(
        check = list(kind = "list"),
        keys = list(identical.to = c("b", "a")),
        fields = list(
            a = list(check = list(kind = "string")),
            b = list(check = list(kind = "int"))
        )
    ))
    expect_error(to_json_schema(ordered_identical_doc, extensions = FALSE))
    ordered_js <- to_json_schema(ordered_identical_doc, extensions = TRUE)
    expect_true(has_x_schemate(ordered_js))
    rt_ordered <- from_json_schema(ordered_js, extensions = TRUE)
    expect_identical(rt_ordered@root@name@args$identical.to, c("b", "a"))
    expect_true(schema_validate(rt_ordered, list(b = 1L, a = "ok"), mode = "test"))
    expect_false(schema_validate(rt_ordered, list(a = "ok", b = 1L), mode = "test"))

    # Doubly-bounded number / numeric / const omit redundant finite = TRUE and emit zero x-schemate
    lon_doc <- from_json_schema(list(type = "number", minimum = -180, maximum = 360))
    expect_null(lon_doc@root@value@args$finite)
    expect_true(schema_validate(lon_doc, 0, mode = "test"))
    expect_false(schema_validate(lon_doc, Inf, mode = "test"))
    expect_false(schema_validate(lon_doc, -Inf, mode = "test"))
    expect_false(has_x_schemate(to_json_schema(lon_doc, extensions = TRUE)))
    expect_false(has_x_schemate(to_json_schema(lon_doc, extensions = FALSE)))

    vec_bounded_doc <- from_json_schema(list(
        type = "array",
        items = list(type = "number", minimum = 0, maximum = 1)
    ))
    expect_null(vec_bounded_doc@root@value@args$finite)
    expect_true(schema_validate(vec_bounded_doc, c(0, 0.5, 1), mode = "test"))
    expect_false(schema_validate(vec_bounded_doc, c(0.5, Inf), mode = "test"))
    expect_false(schema_validate(vec_bounded_doc, c(-Inf, 0.5), mode = "test"))
    expect_false(has_x_schemate(to_json_schema(vec_bounded_doc, extensions = TRUE)))
    expect_false(has_x_schemate(to_json_schema(vec_bounded_doc, extensions = FALSE)))

    const_num_doc <- from_json_schema(list(const = 3.5))
    expect_null(const_num_doc@root@value@args$finite)
    expect_true(schema_validate(const_num_doc, 3.5, mode = "test"))
    expect_false(schema_validate(const_num_doc, Inf, mode = "test"))
    expect_false(schema_validate(const_num_doc, -Inf, mode = "test"))

    # Hand-authored doubly-bounded number / numeric export with zero x-schemate and round-trip identically
    hand_lon <- schema_doc(list(check = list(kind = "number", lower = -180, upper = 360)))
    hand_lon_js <- to_json_schema(hand_lon, extensions = TRUE)
    expect_false(has_x_schemate(hand_lon_js))
    expect_equal(as.list(from_json_schema(hand_lon_js)), as.list(hand_lon))

    hand_vec <- schema_doc(list(check = list(kind = "numeric", any.missing = FALSE, lower = 0, upper = 1)))
    hand_vec_js <- to_json_schema(hand_vec, extensions = TRUE)
    expect_false(has_x_schemate(hand_vec_js))
    expect_equal(as.list(from_json_schema(hand_vec_js)), as.list(hand_vec))

    # Unbounded and single-bounded numbers still import with finite = TRUE and reject Inf/-Inf
    unbounded_num <- from_json_schema(list(type = "number"))
    expect_true(isTRUE(unbounded_num@root@value@args$finite))
    expect_false(schema_validate(unbounded_num, Inf, mode = "test"))

    lower_only_num <- from_json_schema(list(type = "number", minimum = 0))
    expect_true(isTRUE(lower_only_num@root@value@args$finite))
    expect_false(schema_validate(lower_only_num, Inf, mode = "test"))
    expect_false(schema_validate(lower_only_num, -1, mode = "test"))

    upper_only_arr <- from_json_schema(list(
        type = "array",
        items = list(type = "number", maximum = 10)
    ))
    expect_true(isTRUE(upper_only_arr@root@value@args$finite))
    expect_false(schema_validate(upper_only_arr, c(1, -Inf), mode = "test"))
    expect_false(schema_validate(upper_only_arr, c(1, 11), mode = "test"))
})

test_that("table-driven round-trip matrix holds across representation, extensions, and serialization", {
    skip_if_not_installed("jsonlite")

    t0 <- as.POSIXct("2026-06-01 12:30:45.25", tz = "UTC")
    t1 <- as.POSIXct("2026-12-31 23:59:59.5", tz = "UTC")

    cases <- list(
        pure_bounded_object = list(
            doc = schema_doc(list(
                check = list(kind = "list"),
                keys = list(
                    type = "named",
                    must.include = c("lat", "id"),
                    subset.of = c("lon", "lat", "tags", "id")
                ),
                fields = list(
                    id = list(check = list(kind = "int", lower = 1L)),
                    lat = list(check = list(kind = "number", lower = -90, upper = 90)),
                    lon = list(check = list(kind = "number", lower = -180, upper = 360)),
                    tags = list(check = list(kind = "character", any.missing = FALSE, unique = TRUE))
                )
            )),
            pure_r = TRUE,
            pure_json = FALSE,
            expect_zero_ext_r = TRUE,
            good = list(
                list(id = 1L, lat = 29.56, lon = 106.55, tags = c("a", "b")),
                list(id = 2L, lat = 0)
            ),
            bad = list(
                list(id = 0L, lat = 0),
                list(id = 1L, lat = 95),
                list(id = 1L, lat = Inf),
                list(id = 1L, lat = 10, extra = TRUE)
            )
        ),
        pure_nullable_enum = list(
            doc = schema_doc(list(
                check = list(kind = "choice", choices = c("auto", "manual"), null.ok = TRUE)
            )),
            pure_r = TRUE,
            pure_json = TRUE,
            expect_zero_ext_r = TRUE,
            good = list("auto", "manual", NULL),
            bad = list("other", 1L, TRUE)
        ),
        pure_nested_tuple_and_rest = list(
            doc = schema_doc(list(
                check = list(kind = "list", min.len = 2L, max.len = 2L),
                keys = list(type = "unnamed"),
                positions = list(
                    list(check = list(kind = "string", min.chars = 1L)),
                    list(check = list(kind = "number", finite = TRUE))
                )
            )),
            pure_r = TRUE,
            pure_json = TRUE,
            expect_zero_ext_r = TRUE,
            good = list(list("k", 1.5), list("x", -10)),
            bad = list(list("k"), list("k", Inf), list("k", 1.5, "extra"))
        ),
        r_count_and_groups = list(
            doc = schema_doc(list(
                version = "2.0.0",
                check = list(kind = "list"),
                keys = list(type = "named", must.include = c("n", "a", "b")),
                fields = list(
                    n = list(check = list(kind = "count", positive = TRUE))
                ),
                groups = list(
                    list(names = c("a", "b"), check = list(kind = "string", min.chars = 1L))
                )
            )),
            pure_r = TRUE,
            pure_json = TRUE,
            expect_zero_ext_r = FALSE,
            good = list(list(n = 1L, a = "x", b = "y")),
            bad = list(list(n = 0L, a = "x", b = "y"), list(n = 1L, a = "", b = "y"))
        ),
        r_posixct_and_df = list(
            doc = schema_doc(list(
                check = list(kind = "list"),
                keys = list(type = "named", must.include = c("ts", "df", "bare")),
                fields = list(
                    ts = list(check = list(kind = "posixct", lower = t0, upper = t1)),
                    df = list(
                        check = list(kind = "data_frame", min.rows = 1L),
                        fields = list(v = list(check = list(kind = "double", any.missing = FALSE)))
                    ),
                    bare = list(check = list(kind = "list"))
                )
            )),
            pure_r = FALSE,
            pure_json = FALSE,
            expect_zero_ext_r = FALSE,
            good = list(
                list(ts = t0 + 10, df = data.frame(v = c(1.5, 2.5)), bare = list(a = 1L, 2L))
            ),
            bad = list(
                list(ts = t0 - 1, df = data.frame(v = 1.5), bare = list()),
                list(ts = t0 + 10, df = data.frame(v = numeric(0)), bare = list())
            )
        ),
        r_default_na_vector_and_ordered_keys = list(
            doc = schema_doc(list(
                check = list(kind = "list"),
                keys = list(identical.to = c("first", "second")),
                fields = list(
                    first = list(check = list(kind = "character")),
                    second = list(check = list(kind = "list", len = 1L), keys = list(type = "unnamed"), rest = list(check = list(kind = "character", any.missing = FALSE)))
                )
            )),
            pure_r = FALSE,
            pure_json = FALSE,
            expect_zero_ext_r = FALSE,
            good = list(list(first = c("a", NA_character_), second = list(c("x", "y")))),
            bad = list(list(second = list("x"), first = "a"), list(first = "a", second = list()))
        )
    )

    for (case_name in names(cases)) {
        cs <- cases[[case_name]]
        doc <- cs$doc

        for (rep_mode in c("r", "json")) {
            # 1. extensions = TRUE: in-memory, default jsonlite::toJSON (null = "list"), and schema_write/read
            js <- to_json_schema(doc, representation = rep_mode, extensions = TRUE)
            if (identical(rep_mode, "r") && isTRUE(cs$expect_zero_ext_r)) {
                expect_false(has_x_schemate(js), info = paste(case_name, rep_mode, "zero x-schemate"))
            }

            doc_mem <- from_json_schema(js, representation = rep_mode, extensions = TRUE)
            txt_json <- jsonlite::toJSON(js, auto_unbox = TRUE, null = "null")
            doc_json <- from_json_schema(
                jsonlite::fromJSON(txt_json, simplifyVector = FALSE, simplifyDataFrame = FALSE, simplifyMatrix = FALSE),
                representation = rep_mode,
                extensions = TRUE
            )

            tmp <- tempfile(fileext = ".schema.json")
            on.exit(unlink(tmp), add = TRUE)
            schema_write(doc, tmp, format = "json_schema", representation = rep_mode, extensions = TRUE)
            doc_file <- schema_read(tmp, representation = rep_mode, extensions = TRUE)

            for (restored in list(doc_mem, doc_json, doc_file)) {
                expect_identical(restored@version, doc@version, info = paste(case_name, rep_mode))
                for (g in cs$good) {
                    expect_true(schema_validate(restored, g, mode = "test"), info = paste(case_name, rep_mode, "good"))
                }
                for (b in cs$bad) {
                    expect_false(schema_validate(restored, b, mode = "test"), info = paste(case_name, rep_mode, "bad"))
                }
            }

            # 2. extensions = FALSE: strict pure Draft 2020-12 contract
            expect_pure <- if (identical(rep_mode, "r")) cs$pure_r else cs$pure_json
            if (expect_pure) {
                js_pure <- to_json_schema(doc, representation = rep_mode, extensions = FALSE)
                expect_false(has_x_schemate(js_pure), info = paste(case_name, rep_mode, "pure zero x-schemate"))
                doc_pure <- from_json_schema(js_pure, representation = rep_mode, extensions = FALSE)
                for (g in cs$good) {
                    expect_true(schema_validate(doc_pure, g, mode = "test"), info = paste(case_name, rep_mode, "pure good"))
                }
                for (b in cs$bad) {
                    expect_false(schema_validate(doc_pure, b, mode = "test"), info = paste(case_name, rep_mode, "pure bad"))
                }
            } else {
                expect_error(
                    to_json_schema(doc, representation = rep_mode, extensions = FALSE),
                    info = paste(case_name, rep_mode, "pure should error")
                )
            }
        }
    }
})

test_that("realistic multi-section workflow fixture keeps minimal x-schemate and validates cleanly", {
    skip_if_not_installed("jsonlite")

    count_x_schemate <- function(x) {
        if (!is.list(x)) return(0L)
        nms <- names(x)
        n <- if (!is.null(nms) && "x-schemate" %in% nms) 1L else 0L
        for (i in seq_along(x)) {
            if (!is.null(nms) && identical(nms[[i]], "x-schemate")) next
            n <- n + count_x_schemate(x[[i]])
        }
        n
    }

    workflow_doc <- schema_doc(list(
        `$defs` = list(
            site_entry = list(
                check = list(kind = "list"),
                keys = list(
                    type = "named",
                    must.include = c("id", "source"),
                    subset.of = c("source", "id", "lon", "lat", "label")
                ),
                fields = list(
                    id = list(check = list(kind = "string", min.chars = 1L)),
                    source = list(check = list(kind = "string", min.chars = 1L)),
                    lon = list(check = list(kind = "number", lower = -180, upper = 360)),
                    lat = list(check = list(kind = "number", lower = -90, upper = 90)),
                    label = list(check = list(kind = "string", min.chars = 1L))
                )
            ),
            step_spec = list(
                check = list(kind = "list"),
                keys = list(
                    type = "named",
                    must.include = c("scale", "method"),
                    subset.of = c("scale", "method", "options")
                ),
                fields = list(
                    scale = list(check = list(kind = "choice", choices = c("monthly", "daily", "hourly"))),
                    method = list(check = list(kind = "string", min.chars = 1L)),
                    options = list(check = list(kind = "list"), keys = list(type = "named"))
                )
            )
        ),
        check = list(kind = "list"),
        keys = list(
            type = "named",
            must.include = c("version", "sites", "scenarios", "dir"),
            subset.of = c("dir", "version", "scenarios", "steps", "timeout", "sites")
        ),
        fields = list(
            version = list(check = list(kind = "count", positive = TRUE)),
            sites = list(
                check = list(kind = "list", min.len = 1L),
                keys = list(type = "unnamed"),
                rest = list(`$ref` = "#/$defs/site_entry")
            ),
            scenarios = list(check = list(kind = "character", min.len = 1L, any.missing = FALSE, unique = TRUE)),
            steps = list(
                any = list(
                    list(`$ref` = "#/$defs/step_spec"),
                    list(
                        check = list(kind = "list", min.len = 1L),
                        keys = list(type = "unnamed"),
                        rest = list(`$ref` = "#/$defs/step_spec")
                    )
                )
            ),
            timeout = list(check = list(kind = "number", lower = 0, finite = TRUE)),
            dir = list(check = list(kind = "string", min.chars = 1L))
        )
    ))

    # Only `version` (count -> int) needs x-schemate; reordered subset.of and doubly-bounded lon/lat emit zero noise
    js_ext <- to_json_schema(workflow_doc, representation = "r", extensions = TRUE)
    expect_identical(count_x_schemate(js_ext), 1L)

    # Pure Draft 2020-12 export also passes with zero x-schemate
    js_pure <- to_json_schema(workflow_doc, representation = "r", extensions = FALSE)
    expect_identical(count_x_schemate(js_pure), 0L)

    tmp <- tempfile(fileext = ".schema.json")
    on.exit(unlink(tmp), add = TRUE)
    schema_write(workflow_doc, tmp, format = "json_schema", representation = "r", extensions = FALSE)
    restored <- schema_flatten(schema_read(tmp))

    good_cfg <- list(
        version = 1L,
        sites = list(list(id = "s1", source = "a.epw", lon = 106.55, lat = 29.56)),
        scenarios = c("ssp245", "ssp585"),
        steps = list(list(scale = "daily", method = "morph")),
        timeout = 30,
        dir = "/tmp/out"
    )
    expect_true(schema_validate(restored, good_cfg, mode = "test"))

    bad_lat <- good_cfg
    bad_lat$sites[[1L]]$lat <- 120
    expect_false(schema_validate(restored, bad_lat, mode = "test"))

    bad_inf <- good_cfg
    bad_inf$timeout <- Inf
    expect_false(schema_validate(restored, bad_inf, mode = "test"))

    bad_extra <- good_cfg
    bad_extra$unknown <- TRUE
    expect_false(schema_validate(restored, bad_extra, mode = "test"))
})

# Shared lock-like Draft 2020-12 fixture reused across pure export and file round-trip tests
make_lock_like_int_schema <- function() {
    list(
        `$schema` = "https://json-schema.org/draft/2020-12/schema",
        type = "object",
        required = list("size", "sizes"),
        properties = list(
            size = list(type = list("integer", "null"), minimum = 0),
            max_bytes = list(type = "integer", minimum = 2147483648, maximum = 9007199254740991),
            sizes = list(type = "array", items = list(type = "integer", minimum = 0))
        ),
        additionalProperties = FALSE
    )
}

test_that("Draft 2020-12 integer supports >32-bit mathematical integers across scalar, nullable, array, const, enum, and pure export", {
    # Verify both SchemaDoc and compiled SchemaFlat produce identical results
    expect_both <- function(doc, values, expected) {
        flat <- schema_flatten(doc)
        for (val in values) {
            expect_identical(schema_validate(doc, val, mode = "test"), expected, info = deparse(val))
            expect_identical(schema_validate(flat, val, mode = "test"), expected, info = paste("flat:", deparse(val)))
        }
    }

    # 1. Scalar integer and nullable integer
    int_doc <- from_json_schema(list(type = "integer"))
    nullable_int_doc <- from_json_schema(list(type = list("integer", "null")))

    valid_ints <- list(
        0L,
        42L,
        2147483647L,
        0,
        42.0,
        2147483648,
        3221225472,
        5368709121,
        9007199254740991,
        9007199254740992,
        -3221225472
    )
    invalid_ints <- list(
        12.5,
        0.0001,
        1e-9,
        12.000000001,
        3221225472.5,
        NA,
        NA_real_,
        NA_integer_,
        NaN,
        Inf,
        -Inf,
        "42",
        TRUE,
        3 + 0i,
        structure(1e-314, class = "integer64"),
        as.Date("2025-01-01"),
        as.POSIXct("2025-01-01", tz = "UTC"),
        as.difftime(1, units = "hours")
    )

    expect_both(int_doc, valid_ints, TRUE)
    expect_both(int_doc, c(invalid_ints, list(NULL)), FALSE)

    expect_both(nullable_int_doc, c(valid_ints, list(NULL)), TRUE)
    expect_both(nullable_int_doc, invalid_ints, FALSE)

    # 2. minimum / maximum (<= 2^31 - 1 and > 2^31 - 1)
    nonneg_size <- from_json_schema(list(type = list("integer", "null"), minimum = 0))
    expect_both(nonneg_size, list(0L, 0, 2147483647L, 2147483648, 3221225472, 9007199254740991, NULL), TRUE)
    expect_both(nonneg_size, list(-1L, -1, -3221225472, 1e-9, 3221225472.5, Inf, -Inf, NA_real_), FALSE)

    large_bounds <- from_json_schema(list(
        type = "integer",
        minimum = 2147483648,
        maximum = 9007199254740991
    ))
    expect_both(large_bounds, list(2147483648, 3221225472, 5368709121, 9007199254740991), TRUE)
    expect_both(large_bounds, list(2147483647L, 2147483647, -3221225472, 9007199254740992, 3221225472.5), FALSE)

    signed_large_bounds <- from_json_schema(list(
        type = "integer",
        minimum = -3221225472,
        maximum = 3221225472
    ))
    expect_both(signed_large_bounds, list(-3221225472, 0L, 2147483648, 3221225472), TRUE)
    expect_both(signed_large_bounds, list(-3221225473, 3221225473), FALSE)

    # 3. Array of integer in both "json" and "r" representations
    arr_schema <- list(
        type = "array",
        items = list(type = "integer", minimum = 0)
    )
    arr_json <- from_json_schema(arr_schema, representation = "json")
    arr_r <- from_json_schema(arr_schema, representation = "r")

    expect_both(arr_json, list(list(), list(0L, 2147483648, 3221225472, 9007199254740991)), TRUE)
    expect_both(
        arr_json,
        list(
            list(3221225472, -1),
            list(3221225472, 1e-9),
            list(3221225472, 3221225472.5),
            list(3221225472, Inf),
            list(as.difftime(1, units = "hours"))
        ),
        FALSE
    )

    expect_both(arr_r, list(integer(0), numeric(0), c(0L, 42L), c(0, 2147483648, 3221225472, 9007199254740991)), TRUE)
    expect_both(
        arr_r,
        list(
            c(3221225472, -1),
            c(3221225472, 1e-9),
            c(3221225472, 3221225472.5),
            c(3221225472, NA_real_),
            c(3221225472, Inf),
            c(1 + 0i, 2 + 0i),
            as.difftime(c(1, 2), units = "hours")
        ),
        FALSE
    )

    # 4. const and enum with >32-bit integers
    const_typed <- from_json_schema(list(type = "integer", const = 3221225472))
    expect_both(const_typed, list(3221225472), TRUE)
    expect_both(const_typed, list(3221225471, 3221225473, 3221225472.5, "3221225472", NULL), FALSE)

    const_untyped <- from_json_schema(list(const = 9007199254740991))
    expect_both(const_untyped, list(9007199254740991), TRUE)
    expect_both(const_untyped, list(9007199254740990, 9007199254740992, as.POSIXct(9007199254740991, origin = "1970-01-01", tz = "UTC"), NULL), FALSE)

    enum_typed <- from_json_schema(list(type = "integer", enum = list(0L, 3221225472, 9007199254740991)))
    expect_both(enum_typed, list(0L, 0, 3221225472, 9007199254740991), TRUE)
    expect_both(enum_typed, list(1L, 3221225473, 3221225472.5, 1e-9, NULL), FALSE)

    enum_mixed <- from_json_schema(list(enum = list(3221225472, 9007199254740991, NULL)))
    expect_both(enum_mixed, list(3221225472, 9007199254740991, NULL), TRUE)
    expect_both(enum_mixed, list(3221225473, 0, "3221225472"), FALSE)

    # Fractional values within checkmate's default tol and bit-packed integer64 are rejected in JSON Schema keywords
    expect_error(from_json_schema(list(type = "integer", const = 1e-9)), "contradicts `type`")
    expect_error(from_json_schema(list(type = "string", minLength = 1 + 1e-9)), "non-negative integer")
    expect_error(from_json_schema(list(type = "integer", minimum = structure(0, class = "integer64"))), "finite number")
    expect_error(from_json_schema(list(type = "integer", const = structure(0, class = "integer64"))), "scalar values")

    # 5. Pure Draft 2020-12 export (representation = "json" and "r", extensions = FALSE, zero x-schemate)
    lock_like_schema <- make_lock_like_int_schema()

    for (rep_mode in c("json", "r")) {
        doc_rt <- from_json_schema(lock_like_schema, representation = rep_mode, extensions = FALSE)
        exported <- to_json_schema(doc_rt, representation = rep_mode, extensions = FALSE)
        expect_false(has_x_schemate(exported), info = rep_mode)
        expect_equal(exported$properties$size$type, list("integer", "null"))
        expect_equal(exported$properties$size$minimum, 0L)
        expect_equal(exported$properties$max_bytes$type, "integer")
        expect_equal(exported$properties$max_bytes$minimum, 2147483648)
        expect_equal(exported$properties$max_bytes$maximum, 9007199254740991)
        expect_equal(exported$properties$sizes$items$type, "integer")
    }

    # Explicit non-zero tol on int/integerish is preserved via x-schemate and rejected under extensions = FALSE
    tol_int <- schema_doc(list(check = list(kind = "int", tol = sqrt(.Machine$double.eps))))
    expect_error(to_json_schema(tol_int, extensions = FALSE))
    tol_js <- to_json_schema(tol_int, extensions = TRUE)
    expect_true(has_x_schemate(tol_js))
    tol_rt <- from_json_schema(tol_js, extensions = TRUE)
    expect_true(schema_validate(tol_rt, 1 + 1e-9, mode = "test"))
    expect_false(schema_validate(from_json_schema(tol_js, extensions = FALSE), 1 + 1e-9, mode = "test"))

    # Invalid non-numeric tol / bounds (e.g. Date) are rejected under extensions = FALSE;
    # AsIs-wrapped numeric bounds are unwrapped to plain JSON numbers.
    expect_error(
        to_json_schema(schema_doc(list(check = list(kind = "int", tol = as.Date("1970-01-01")))), extensions = FALSE)
    )
    expect_error(
        to_json_schema(schema_doc(list(check = list(kind = "int", lower = as.Date("1970-01-01")))), extensions = FALSE),
        "Date"
    )
    asis_js <- to_json_schema(
        schema_doc(list(check = list(kind = "int", lower = I(3221225472)))),
        extensions = FALSE
    )
    expect_identical(asis_js$minimum, 3221225472)
    expect_false(inherits(asis_js$minimum, "AsIs"))
})

test_that("schema_write() and schema_read() preserve >32-bit integer bounds and explicit tol precision", {
    skip_if_not_installed("jsonlite")

    tmp_files <- character()
    on.exit(unlink(tmp_files), add = TRUE)
    # Allocate a tracked temporary file cleaned up at test exit
    new_tmp <- function(ext = ".json") {
        p <- tempfile(fileext = ext)
        tmp_files <<- c(tmp_files, p)
        p
    }

    lock_like_schema <- make_lock_like_int_schema()

    for (rep_mode in c("json", "r")) {
        doc_rt <- from_json_schema(lock_like_schema, representation = rep_mode, extensions = FALSE)
        tmp <- new_tmp(".schema.json")
        schema_write(doc_rt, tmp, format = "json_schema", representation = rep_mode, extensions = FALSE)
        reloaded <- schema_read(tmp, format = "json_schema", representation = rep_mode, extensions = FALSE)
        reloaded_flat <- schema_flatten(reloaded)

        valid_payload <- list(
            size = 3221225472,
            max_bytes = 9007199254740991,
            sizes = if (identical(rep_mode, "json")) list(0L, 3221225472) else c(0, 3221225472)
        )
        expect_true(schema_validate(reloaded, valid_payload, mode = "test"), info = rep_mode)
        expect_true(schema_validate(reloaded_flat, valid_payload, mode = "test"), info = rep_mode)

        over_max <- valid_payload
        over_max$max_bytes <- 9007199254740992
        expect_false(schema_validate(reloaded, over_max, mode = "test"), info = rep_mode)

        frac_size <- valid_payload
        frac_size$size <- 3221225472.5
        expect_false(schema_validate(reloaded, frac_size, mode = "test"), info = rep_mode)
    }

    # Fractional >32-bit bound preserves exact validation semantics across file round-trip
    frac_bound_doc <- from_json_schema(list(type = "integer", minimum = 3221225472.00001))
    expect_false(schema_validate(frac_bound_doc, 3221225472, mode = "test"))
    expect_true(schema_validate(frac_bound_doc, 3221225473, mode = "test"))

    for (fmt in c("schemate", "json_schema")) {
        p <- new_tmp()
        if (identical(fmt, "json_schema")) {
            schema_write(frac_bound_doc, p, format = fmt, extensions = FALSE)
        } else {
            schema_write(frac_bound_doc, p, format = fmt)
        }
        rt <- schema_read(p, format = fmt)
        expect_false(schema_validate(rt, 3221225472, mode = "test"), info = fmt)
        expect_true(schema_validate(rt, 3221225473, mode = "test"), info = fmt)
    }

    # Explicit positive tol (including sqrt(.Machine$double.eps)) preserves exact boundary behavior across file round-trip
    eps_tol <- sqrt(.Machine$double.eps)
    tol_doc <- schema_doc(list(check = list(kind = "int", tol = eps_tol)))
    expect_true(schema_validate(tol_doc, 1 + eps_tol, mode = "test"))
    expect_false(schema_validate(tol_doc, 1 + 2 * eps_tol, mode = "test"))

    for (fmt in c("schemate", "json_schema")) {
        p <- new_tmp()
        if (identical(fmt, "json_schema")) {
            schema_write(tol_doc, p, format = fmt, extensions = TRUE)
            rt <- schema_read(p, format = fmt, extensions = TRUE)
        } else {
            schema_write(tol_doc, p, format = fmt)
            rt <- schema_read(p, format = fmt)
        }
        expect_true(schema_validate(rt, 1 + eps_tol, mode = "test"), info = fmt)
        expect_false(schema_validate(rt, 1 + 2 * eps_tol, mode = "test"), info = fmt)
    }
})
