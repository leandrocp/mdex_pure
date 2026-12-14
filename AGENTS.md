# mdex_pure Agent Guidelines

- No useless or stupid comments like `` # `mix fuzz` comes from ex_fuzz, a test-only dependency. `` Ideally we should have NO comments, as they are usually used to justify workarounds or are useless.
- Every function, public and private, has a detailed `@spec`. Use precise types and `@type`/`@typep` definitions, not `term()` or `any()`: the types help the compiler, especially on the latest Elixir.
