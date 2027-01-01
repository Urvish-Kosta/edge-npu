# Contributing

Issues, questions and patches are welcome. The most useful report is a job that gives a
wrong result: attach its `.img` and `.exp` files.

- Every stated result must come from a script. Run `make report`; do not edit tables.
- A change to `rtl/` must pass `make test mutants`.
- Commit messages follow Conventional Commits, one logical change each.
