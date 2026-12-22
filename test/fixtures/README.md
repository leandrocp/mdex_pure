# Fixtures

`comrak/` is written by `mise run vendor-fixtures` from a comrak release tag (see `comrak/VERSION`). Do not edit it by hand.

- `comrak/commonmark/spec.txt`: the CommonMark spec, from comrak's `vendor/commonmark-spec` submodule. CC BY-SA 4.0.
- `comrak/gfm/*.txt`: the GFM spec and cmark-gfm's extension, regression and smart punctuation tests, from comrak's `vendor/cmark-gfm` submodule, with the edits comrak's `script/cibuild` makes. The spec is CC BY-SA 4.0, the tests are BSD-2-Clause.
- `comrak/docs/`: comrak's `docs/extensions` and `docs/options` pages, whose `example` blocks comrak tests in `www/tests/examples.rs`. BSD-2-Clause.

`html5lib/` holds the tests of `MDExPure.Sanitizer.Html`, the HTML parser the sanitizer parses with. Do not edit it by hand.

- `html5lib/tree-construction/*.dat`: the tree-construction tests of [html5lib-tests](https://github.com/html5lib/html5lib-tests) at the commit in `html5lib/UPSTREAM`, without the `scripted/` directory, whose cases expect the tree after their scripts ran. MIT, in `html5lib/LICENSE`.
- `html5lib/corrections/`: the cases of those tests whose expectation differs from the WHATWG text, with the walk through the text for each in `WALKS.md`, from `test/fixtures/corrections` of [pure_html](https://github.com/mdepolli/pure_html) 0.5.0. MIT.

`known_failures.exs` lists the examples mdex_pure does not pass yet.
