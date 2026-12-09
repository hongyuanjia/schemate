test_that("schema_read()", {
    txt <- '{
      "version": "1.0.0",
      "$defs": {
        "text": {"check": {"kind": "string"}}
      },
      "description": "root alias",
      "$ref": "#/$defs/text"
    }'

    doc <- schema_read(txt)

    expect_true(S7::S7_inherits(doc, SchemaDoc))
    expect_equal(doc@version, "1.0.0")
    expect_null(doc@path)
    expect_equal(doc@root, SchemaNodeRef(desc = "root alias", ref = "#/$defs/text"))
    expect_named(doc@defs, "text")
})

test_that("schema_write()", {
    doc <- schema_doc(list(
        version = "1.2.3",
        `$defs` = list(text = list(check = list(kind = "string"))),
        description = "root alias",
        `$ref` = "#/$defs/text"
    ))

    json <- schema_utils__as_json(doc)
    expect_type(json, "character")
    expect_match(json, '"version"')
    expect_match(json, '"\\$defs"')

    path <- tempfile(fileext = ".json")
    expect_identical(schema_write(doc, path), path)
    expect_error(schema_write(doc, path), "File already exists")
    expect_identical(schema_write(doc, path, overwrite = TRUE), path)

    restored <- schema_read(path)
    expect_true(S7::S7_inherits(restored, SchemaDoc))
    expect_equal(restored@path, path)
    expect_equal(as.list(restored), as.list(doc))
})

test_that("schema_read() auto-detects schemate vs JSON Schema and errors on mixed keys", {
    skip_if_not_installed("jsonlite")

    js_with_uri <- '{
      "$schema": "https://json-schema.org/draft/2020-12/schema",
      "type": "object",
      "properties": {
        "id": {"type": "integer", "minimum": 1}
      },
      "required": ["id"],
      "additionalProperties": false
    }'
    doc_uri <- schema_read(js_with_uri)
    expect_true(S7::S7_inherits(doc_uri, SchemaDoc))
    expect_true(schema_validate(doc_uri, list(id = 1L), mode = "test"))
    expect_false(schema_validate(doc_uri, list(id = 0L), mode = "test"))
    expect_false(schema_validate(doc_uri, list(id = 1L, extra = "x"), mode = "test"))

    js_without_uri <- '{
      "type": "object",
      "properties": {
        "name": {"type": "string", "minLength": 1}
      },
      "required": ["name"]
    }'
    doc_no_uri <- schema_read(js_without_uri)
    expect_true(S7::S7_inherits(doc_no_uri, SchemaDoc))
    expect_true(schema_validate(doc_no_uri, list(name = "alice"), mode = "test"))
    expect_false(schema_validate(doc_no_uri, list(name = ""), mode = "test"))

    mixed_txt <- '{
      "check": {"kind": "string"},
      "type": "string"
    }'
    expect_error(schema_read(mixed_txt, format = "auto"))

    mixed_container_txt <- '{
      "fields": {"id": {"check": {"kind": "int"}}},
      "properties": {"id": {"type": "integer"}}
    }'
    expect_error(schema_read(mixed_container_txt, format = "auto"))

    mixed_version_type_txt <- '{
      "version": "1.0.0",
      "type": "string"
    }'
    expect_error(schema_read(mixed_version_type_txt, format = "auto"))

    mixed_title_check_txt <- '{
      "title": "My Schema",
      "check": {"kind": "string"}
    }'
    expect_error(schema_read(mixed_title_check_txt, format = "auto"))

    # Root with only shared keys ($defs/$ref or not) resolves recursively
    shared_root_js <- '{
      "$defs": {
        "non_empty": {"type": "string", "minLength": 1}
      },
      "$ref": "#/$defs/non_empty"
    }'
    doc_shared_js <- schema_read(shared_root_js)
    expect_true(schema_validate(doc_shared_js, "ok", mode = "test"))
    expect_false(schema_validate(doc_shared_js, "", mode = "test"))

    shared_not_js <- '{"not": {"type": "null"}}'
    doc_not_js <- schema_read(shared_not_js)
    expect_true(schema_validate(doc_not_js, "ok", mode = "test"))
    expect_false(schema_validate(doc_not_js, NULL, mode = "test"))

    shared_not_schemate <- '{"not": {"kind": "null"}}'
    doc_not_schemate <- schema_read(shared_not_schemate)
    expect_true(schema_validate(doc_not_schemate, "ok", mode = "test"))
    expect_false(schema_validate(doc_not_schemate, NULL, mode = "test"))

    shared_title_not_js <- '{"title": "Not null", "not": {"type": "null"}}'
    doc_title_not_js <- schema_read(shared_title_not_js)
    expect_true(schema_validate(doc_title_not_js, "ok", mode = "test"))
    expect_false(schema_validate(doc_title_not_js, NULL, mode = "test"))

    shared_mixed_defs <- '{
      "$defs": {
        "a": {"type": "string"},
        "b": {"check": {"kind": "int"}}
      },
      "$ref": "#/$defs/a"
    }'
    expect_error(schema_read(shared_mixed_defs, format = "auto"))

    # Single-read verification: non-rewindable textConnection succeeds for both formats
    con_schemate <- textConnection('{"check": {"kind": "string", "min.chars": 1}}')
    on.exit(close(con_schemate), add = TRUE)
    doc_con_schemate <- schema_read(con_schemate, format = "auto")
    expect_true(schema_validate(doc_con_schemate, "ok", mode = "test"))
    expect_false(schema_validate(doc_con_schemate, "", mode = "test"))

    con_js <- textConnection('{"$schema": "https://json-schema.org/draft/2020-12/schema", "type": "integer", "minimum": 1}')
    on.exit(close(con_js), add = TRUE)
    doc_con_js <- schema_read(con_js, format = "auto")
    expect_true(schema_validate(doc_con_js, 2L, mode = "test"))
    expect_false(schema_validate(doc_con_js, 0L, mode = "test"))

    # Empty and description-only JSON Schemas route to json_schema under format = "auto"
    doc_empty <- schema_read("{}", format = "auto")
    expect_true(schema_validate(doc_empty, "any", mode = "test"))
    expect_true(schema_validate(doc_empty, 1L, mode = "test"))
    expect_true(schema_validate(doc_empty, NULL, mode = "test"))

    doc_desc_only <- schema_read('{"description": "any value"}', format = "auto")
    expect_equal(doc_desc_only@root@desc, "any value")
    expect_true(schema_validate(doc_desc_only, list(a = 1L), mode = "test"))

    doc_defs_empty <- schema_read('{"$defs": {"a": {}}, "$ref": "#/$defs/a"}', format = "auto")
    expect_true(schema_validate(doc_defs_empty, "anything", mode = "test"))

    doc_not_empty <- schema_read('{"not": {}}', format = "auto")
    expect_false(schema_validate(doc_not_empty, "anything", mode = "test"))
    expect_false(schema_validate(doc_not_empty, NULL, mode = "test"))

    no_schema_path <- tempfile(fileext = ".json")
    on.exit(unlink(no_schema_path), add = TRUE)
    schema_write(doc_desc_only, no_schema_path, format = "json_schema", schema = NULL)
    restored_no_schema <- schema_read(no_schema_path)
    expect_equal(as.list(restored_no_schema), as.list(doc_desc_only))
})

test_that("schema_read(format = 'json_schema') preserves mixed-type enum without coercion", {
    skip_if_not_installed("jsonlite")

    mixed_enum_txt <- '{
      "$schema": "https://json-schema.org/draft/2020-12/schema",
      "enum": ["auto", 1, true, null]
    }'

    doc_explicit <- schema_read(mixed_enum_txt, format = "json_schema")
    doc_auto <- schema_read(mixed_enum_txt)

    for (doc in list(doc_explicit, doc_auto)) {
        expect_true(schema_validate(doc, "auto", mode = "test"))
        expect_true(schema_validate(doc, 1L, mode = "test"))
        expect_true(schema_validate(doc, 1, mode = "test"))
        expect_true(schema_validate(doc, TRUE, mode = "test"))
        expect_true(schema_validate(doc, NULL, mode = "test"))
        expect_false(schema_validate(doc, "1", mode = "test"))
        expect_false(schema_validate(doc, "TRUE", mode = "test"))
        expect_false(schema_validate(doc, "true", mode = "test"))
        expect_false(schema_validate(doc, FALSE, mode = "test"))
        expect_false(schema_validate(doc, 2L, mode = "test"))
        expect_false(schema_validate(doc, NA, mode = "test"))
    }
})

test_that("schema_write(format = 'json_schema') round-trips pure and x-schemate schemas", {
    skip_if_not_installed("jsonlite")

    pure_doc <- schema_doc(list(
        description = "Pure JSON-compatible doc",
        check = list(kind = "list"),
        keys = list(type = "named", must.include = "id", subset.of = c("id", "tags")),
        fields = list(
            id = list(check = list(kind = "int", lower = 1)),
            tags = list(check = list(kind = "character", any.missing = FALSE, min.len = 1L))
        )
    ))

    pure_path <- tempfile(fileext = ".json")
    on.exit(unlink(pure_path), add = TRUE)

    expect_identical(schema_write(pure_doc, pure_path, format = "json_schema"), pure_path)
    raw_pure <- paste(readLines(pure_path, warn = FALSE), collapse = "\n")
    expect_match(raw_pure, '"\\$schema"')
    expect_match(raw_pure, '"required":\\s*\\[\\s*"id"\\s*\\]')
    expect_false(grepl('"x-schemate"', raw_pure, fixed = TRUE))

    restored_pure <- schema_read(pure_path)
    expect_equal(restored_pure@path, pure_path)
    expect_true(schema_validate(restored_pure, list(id = 1L, tags = c("a", "b")), mode = "test"))
    expect_false(schema_validate(restored_pure, list(id = 0L, tags = "a"), mode = "test"))
    expect_false(schema_validate(restored_pure, list(id = 1L, extra = 2L), mode = "test"))

    restored_json_rep <- schema_read(pure_path, format = "json_schema", representation = "json")
    expect_true(schema_validate(restored_json_rep, list(id = 1L, tags = list("a")), mode = "test"))
    expect_false(schema_validate(restored_json_rep, list(id = 1L, tags = "a"), mode = "test"))

    ext_doc <- schema_doc(list(
        version = "2.0.0",
        check = list(kind = "data_frame"),
        keys = list(type = "unique", must.include = "n"),
        fields = list(
            n = list(check = list(kind = "count", positive = TRUE))
        ),
        groups = list(
            list(names = c("x", "y"), check = list(kind = "numeric", any.missing = FALSE))
        )
    ))

    ext_path <- tempfile(fileext = ".json")
    on.exit(unlink(ext_path), add = TRUE)

    expect_error(schema_write(ext_doc, ext_path, format = "json_schema", extensions = FALSE))
    expect_identical(schema_write(ext_doc, ext_path, format = "json_schema"), ext_path)

    restored_ext <- schema_read(ext_path)
    expect_equal(restored_ext@path, ext_path)
    expect_equal(as.list(restored_ext), as.list(ext_doc))
})
