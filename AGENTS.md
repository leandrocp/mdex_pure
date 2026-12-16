# mdex_pure Agent Guidelines

- No useless or stupid comments like `` # `mix fuzz` comes from ex_fuzz, a test-only dependency. `` Ideally we should have NO comments, as they are usually used to justify workarounds or are useless.
- Every function, public and private, has a detailed `@spec`. Use precise types and `@type`/`@typep` definitions, not `term()` or `any()`: the types help the compiler, especially on the latest Elixir.
- `priv/options.exs` is a copy of MDEx's options contract. Never edit it here: change it in MDEx, then run `mix mdex_pure.options <sha>`. CI runs `mix mdex_pure.options --check`.
- `MDExPure.Options` builds its schema, struct, docs and checks from that file. An option the port does not have yet returns `MDExPure.NotImplementedError`.
- Every function takes a keyword list, a map or `%MDExPure.Options{}`, and never validates a struct again.
- Never add mdex_native or MDEx as a dependency of mdex_pure. The tests compare with mdex_native's results recorded in `test/fixtures/reference.etf`; only `reference/`, which records them, and `fuzz/` depend on mdex_native.
- In MDEx, name mdex_pure only where the code needs it: `lib/mdex/parser.ex`, `lib/mdex/parser/pure.ex`, `mix.exs` and `config/config.exs`. Never name it in mdex_native, or in MDEx's docs, guides, changelog or other files.
- Never add ex_doc as a dependency. `mix docs` is an alias that runs the ex_doc escript, installed with `mix escript.install hex ex_doc`, with the settings in `docs.exs`, as mdex_native does.
