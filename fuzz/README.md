# mdex_pure fuzz

A coverage-guided [ex_fuzz](https://hex.pm/packages/ex_fuzz) target that renders and parses random Markdown with mdex_pure and `mdex_native` and fails on the first difference. It is a separate Mix project because it depends on `mdex_native`, which mdex_pure does not.

```sh
cd fuzz
mix deps.get
mix test
mise run fuzz --minutes 10
```

`mix test` replays the seeds and the failing inputs saved in `test/fixtures/fuzz/`. `mise run fuzz` fuzzes until an input fails, or for the given minutes. The Fuzz workflow fuzzes for an hour every night.
