#!/usr/bin/env Rscript

if (identical(Sys.getenv("SCHEMATE_SKIP_STANDALONE_NEWS"), "1")) {
    quit(status = 0)
}

args <- commandArgs(trailingOnly = TRUE)
base_idx <- which(args == "--base")
base_ref <- if (length(base_idx) && base_idx[[1L]] < length(args)) {
    args[[base_idx[[1L]] + 1L]]
} else {
    NULL
}

git_args <- if (!is.null(base_ref)) {
    c("diff", "--name-only", sprintf("%s...HEAD", base_ref))
} else {
    c("diff", "--cached", "--name-only")
}

changed <- system2("git", git_args, stdout = TRUE, stderr = TRUE)
status <- attr(changed, "status")
if (!is.null(status) && !identical(status, 0L)) {
    message(paste(changed, collapse = "\n"))
    quit(status = 1)
}

if (!length(changed)) {
    quit(status = 0)
}

news <- "tools/standalone/NEWS.md"
# Keep this list focused on files that can change the generated standalone
# bundle's API or behavior. Workflow and vignette-only changes should not force
# standalone changelog churn.
relevant <- grepl(
    paste(c(
        "^R/schema-",
        "^DESCRIPTION$",
        "^tools/standalone/"
    ), collapse = "|"),
    changed
)

if (any(relevant) && !news %in% changed) {
    scope_msg <- if (!is.null(base_ref)) {
        sprintf("changed since %s, but %s was not updated.", base_ref, news)
    } else {
        sprintf("changed, but %s is not staged.", news)
    }
    message(
        "Schema/standalone-related files ",
        scope_msg,
        "\nUpdate the standalone changelog, or commit with ",
        "SCHEMATE_SKIP_STANDALONE_NEWS=1 if this change should not be recorded."
    )
    quit(status = 1)
}
