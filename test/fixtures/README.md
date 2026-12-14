# Fixtures

`comrak/` is written by `mise run vendor-fixtures` from a comrak release tag (see `comrak/VERSION`). Do not edit it by hand.

- `comrak/commonmark/spec.txt`: the CommonMark spec, from comrak's `vendor/commonmark-spec` submodule. CC BY-SA 4.0.
- `comrak/gfm/*.txt`: the GFM spec and cmark-gfm's extension, regression and smart punctuation tests, from comrak's `vendor/cmark-gfm` submodule, with the edits comrak's `script/cibuild` makes. The spec is CC BY-SA 4.0, the tests are BSD-2-Clause.
- `comrak/docs/`: comrak's `docs/extensions` and `docs/options` pages, whose `example` blocks comrak tests in `www/tests/examples.rs`. BSD-2-Clause.

`known_failures.exs` lists the examples mdex_pure does not pass yet.
