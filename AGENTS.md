# mdex_pure Agent Guidelines

- No useless or stupid comments like `` # `mix fuzz` comes from ex_fuzz, a test-only dependency. `` Ideally we should have NO comments, as they are usually used to justify workarounds or are useless.
- Every function, public and private, has a detailed `@spec`. Use precise types and `@type`/`@typep` definitions, not `term()` or `any()`: the types help the compiler, especially on the latest Elixir.
- The options contract is `priv/options.exs` of the `mdex_core` dependency (https://github.com/leandrocp/mdex_core). `lib/mdex_pure/options.ex` reads it with `Application.app_dir(:mdex_core, "priv/options.exs")`. Never copy it here: change it in mdex_core.
- `MDExPure.Options` builds its schema, struct, docs and checks from that file. An option the port does not have yet (`syntax_highlight:`, `sanitize:`, `budget:`) returns `{:error, %MDEx.UnsupportedOptionError{option: option}}`.
- Every function takes a keyword list, a map or `%MDExPure.Options{}`, and never validates a struct again.
- mdex_core is the only MDEx-related dependency of mdex_pure. Never add mdex_native or MDEx as a dependency of mdex_pure. The tests compare with mdex_native's results recorded in `test/fixtures/reference.etf`; only `reference/`, which records them, and `fuzz/` depend on mdex_native.
- `MDExPure` implements the `MDEx.Parser` behaviour of mdex_core and returns the `MDEx.*` node structs and exceptions. MDEx selects it in `lib/mdex/parser_choice.ex`, and MDEx's README, guides and changelog name it as one of the two parsers. Never name mdex_pure in mdex_native.
- Never add ex_doc as a dependency. `mix docs` is an alias that runs the ex_doc escript, installed with `mix escript.install hex ex_doc`, with the settings in `docs.exs`, as mdex_native does.
