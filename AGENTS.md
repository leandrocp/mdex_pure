# mdex_pure Agent Guidelines

- No useless or stupid comments like `` # `mix fuzz` comes from ex_fuzz, a test-only dependency. `` Ideally we should have NO comments, as they are usually used to justify workarounds or are useless.
- Every function, public and private, has a detailed `@spec`. Use precise types and `@type`/`@typep` definitions, not `term()` or `any()`: the types help the compiler, especially on the latest Elixir.
- `priv/options.exs` is a copy of MDEx's options contract. Never edit it here: change it in MDEx, then run `mix mdex_pure.options <sha>`. CI runs `mix mdex_pure.options --check`.
- `MDExPure.Options` builds its schema, struct, docs and checks from that file. An option the port does not have yet returns `MDExPure.NotImplementedError`.
- Every function takes a keyword list, a map or `%MDExPure.Options{}`, and never validates a struct again.
- Add no new use of mdex_native or MDEx as a dependency. The mdex_native test dependency is temporary and will be removed.
- In MDEx, name mdex_pure only where the code needs it: `lib/mdex/parser.ex`, `lib/mdex/parser/pure.ex`, `mix.exs` and `config/config.exs`. Never name it in mdex_native, or in MDEx's docs, guides, changelog or other files.
