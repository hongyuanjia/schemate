#!/usr/bin/env Rscript

args <- commandArgs(trailingOnly = TRUE)
script_arg <- commandArgs(FALSE)
script_file <- sub("^--file=", "", script_arg[startsWith(script_arg, "--file=")][[1L]])
script_file <- normalizePath(script_file, mustWork = TRUE)
source(file.path(dirname(script_file), "utils.R"))

repo <- standalone_repo(script_file)
out_dir <- standalone_arg_value(args, "--out-dir", tempfile("schemate-standalone-"))
source_description_path <- file.path(repo, "DESCRIPTION")
source_description <- standalone_source_description(repo)
source_description_before <- readLines(source_description_path, warn = FALSE)

output <- system2(
    file.path(R.home("bin"), "Rscript"),
    c(file.path(repo, "tools", "standalone", "generate.R"), "--out-dir", out_dir),
    stdout = TRUE,
    stderr = TRUE
)
status <- attr(output, "status")
if (!is.null(status) && !identical(status, 0L)) {
    cat(output, sep = "\n")
    stop("Standalone generation failed.", call. = FALSE)
}

source_description_after <- readLines(source_description_path, warn = FALSE)
if (!identical(source_description_before, source_description_after)) {
    stop("Standalone generation modified the source package DESCRIPTION.", call. = FALSE)
}

standalone_assert_files(out_dir)
standalone_assert_description(file.path(out_dir, "DESCRIPTION"), source_description)

standalone_file <- file.path(out_dir, "R", "standalone-schema.R")
source(standalone_file, chdir = TRUE)

schema <- schema_infer(list(id = 1L, name = "alice"))
schema <- schema_set_desc(schema, "$id", "Identifier")
if (!identical(schema_find(schema, schema_where_check("int")), "$id")) {
    stop("Standalone schema query helpers returned unexpected paths.", call. = FALSE)
}
schema <- schema_replace_where(schema, schema_where_path("^\\$id$"), schema_check("int", lower = 1))
schema_validate(schema, list(id = 2L, name = "bob"))
schema_validate(schema_flatten(schema), list(id = 2L, name = "bob"))

if (requireNamespace("jsonlite", quietly = TRUE)) {
    json_path <- tempfile(fileext = ".json")
    schema_write(schema, json_path)
    restored <- schema_read(json_path)
    schema_validate(restored, list(id = 3L, name = "carol"))
} else {
    restored <- schema
}

failed <- schema_validate(restored, list(id = "bad", name = "carol"), mode = "test")
if (isTRUE(failed)) {
    stop("Invalid input unexpectedly passed schema validation.", call. = FALSE)
}

standalone_copy_tests(repo, out_dir)
on.exit(standalone_remove_tests(out_dir), add = TRUE)
standalone_run_tests(out_dir)
standalone_remove_tests(out_dir)

target_pkg <- tempfile("schemate-target-")
dir.create(file.path(target_pkg, "R"), recursive = TRUE)
file.copy(standalone_file, file.path(target_pkg, "R", "import-standalone-schema.R"))

target_description <- standalone_bundle_description(repo)
standalone_write_description(target_description, file.path(target_pkg, "DESCRIPTION"))
standalone_assert_description(file.path(target_pkg, "DESCRIPTION"), source_description)

if (requireNamespace("devtools", quietly = TRUE)) {
    devtools::load_all(target_pkg, quiet = TRUE)
    schema2 <- schema_infer(list(value = "ok"))
    schema_validate(schema2, list(value = "still ok"))
} else {
    source(file.path(target_pkg, "R", "import-standalone-schema.R"), chdir = TRUE)
}

# Verify pruning the JSON Schema export section leaves import + validation working
bundle_lines <- readLines(standalone_file, warn = FALSE)
sec_idx <- grep("^# -{20} ", bundle_lines)
sec_names <- sub("^# -{20} ", "", bundle_lines[sec_idx])
export_pos <- which(sec_names == "schema-json-schema-export.R")
if (length(export_pos) != 1L) {
    stop("Standalone bundle is missing the `schema-json-schema-export.R` section.", call. = FALSE)
}
export_start <- sec_idx[[export_pos]]
export_end <- if (export_pos < length(sec_idx)) sec_idx[[export_pos + 1L]] - 1L else length(bundle_lines)
pruned_file <- tempfile("schemate-pruned-", fileext = ".R")
on.exit(unlink(pruned_file), add = TRUE)
writeLines(bundle_lines[-(export_start:export_end)], pruned_file)

pruned_env <- new.env(parent = globalenv())
sys.source(pruned_file, envir = pruned_env)
if (exists("to_json_schema", envir = pruned_env, inherits = FALSE)) {
    stop("Pruned standalone unexpectedly retained `to_json_schema()`.", call. = FALSE)
}
pruned_doc <- pruned_env$from_json_schema(list(
    type = "object",
    required = list("id"),
    properties = list(
        id = list(type = "integer", minimum = 1L),
        tags = list(type = "array", items = list(type = "string"), uniqueItems = TRUE)
    ),
    additionalProperties = FALSE
))
pruned_flat <- pruned_env$schema_flatten(pruned_doc)
if (!isTRUE(pruned_env$schema_validate(pruned_flat, list(id = 1L, tags = c("a", "b")), mode = "test"))) {
    stop("Pruned standalone failed valid JSON Schema payload check.", call. = FALSE)
}
if (!isTRUE(pruned_env$schema_validate(pruned_flat, list(id = 3221225472, tags = c("a", "b")), mode = "test"))) {
    stop("Pruned standalone failed >32-bit integer JSON Schema payload check.", call. = FALSE)
}
if (isTRUE(pruned_env$schema_validate(pruned_flat, list(id = 1 + 1e-9, tags = c("a", "b")), mode = "test"))) {
    stop("Pruned standalone unexpectedly passed fractional JSON Schema integer check.", call. = FALSE)
}
if (isTRUE(pruned_env$schema_validate(pruned_flat, list(id = 1L, extra = TRUE), mode = "test"))) {
    stop("Pruned standalone unexpectedly passed invalid JSON Schema payload check.", call. = FALSE)
}

message("Standalone local test passed.")
