#!/usr/bin/env Rscript

args <- commandArgs(trailingOnly = TRUE)
check_all <- "--all" %in% args
base_idx <- which(args == "--base")
base_ref <- if (length(base_idx) && base_idx[[1L]] < length(args)) {
    args[[base_idx[[1L]] + 1L]]
} else {
    NULL
}

non_script_pattern <- paste(
    c(
        "^R/",
        "^man/",
        "^tests/",
        "^vignettes/",
        "^inst/",
        "^\\.github/",
        "^DESCRIPTION$",
        "^NAMESPACE$",
        "^NEWS\\.md$",
        "^README\\.(md|Rmd)$",
        "^_pkgdown\\.yml$",
        "^LICENSE$",
        "^tools/standalone/NEWS\\.md$"
    ),
    collapse = "|"
)

if (check_all) {
    lines <- system2("git", c("ls-tree", "-r", "HEAD"), stdout = TRUE, stderr = TRUE)
    status <- attr(lines, "status")
    if (!is.null(status) && !identical(status, 0L)) {
        message(paste(lines, collapse = "\n"))
        quit(status = 1)
    }
    # Format: "<mode> <type> <hash>\t<path>"
    exec_lines <- lines[startsWith(lines, "100755 ")]
    paths <- sub("^[^\t]+\t", "", exec_lines)
} else {
    git_args <- if (!is.null(base_ref)) {
        c("diff", "--raw", "--no-renames", sprintf("%s...HEAD", base_ref))
    } else {
        c("diff", "--cached", "--raw", "--no-renames")
    }
    lines <- system2("git", git_args, stdout = TRUE, stderr = TRUE)
    status <- attr(lines, "status")
    if (!is.null(status) && !identical(status, 0L)) {
        message(paste(lines, collapse = "\n"))
        quit(status = 1)
    }
    # Format: ":<oldmode> <newmode> <oldsha> <newsha> <status>\t<path>"
    exec_lines <- lines[grepl("^:[0-7]+ 100755 ", lines)]
    paths <- sub("^[^\t]+\t", "", exec_lines)
}

offenders <- paths[grepl(non_script_pattern, paths)]
if (length(offenders)) {
    message(
        "Non-script file(s) must use mode 100644 instead of 100755:\n",
        paste0("  - ", offenders, collapse = "\n"),
        "\nFix with: git update-index --chmod=-x <file>"
    )
    quit(status = 1)
}
