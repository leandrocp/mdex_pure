# mdex_pure fuzz

Three coverage-guided [ex_fuzz](https://hex.pm/packages/ex_fuzz) targets that run random input through mdex_pure and `mdex_native` and fail on the first difference. They are in a separate Mix project because they depend on `mdex_native`, which mdex_pure does not.

- `mdex_pure matches mdex_native` renders and parses random Markdown.
- `safe_html/2 sanitizes as ammonia` sanitizes random HTML under one of four sets of sanitize options.
- `filter_style_properties: filters as ammonia` filters a random `style` attribute.

```sh
cd fuzz
export MDEX_NATIVE_BUILD=1
mix deps.get
mix test
mise run fuzz --minutes 10
mise run fuzz --minutes 10 --target "safe_html/2 sanitizes as ammonia"
```

`mix test` replays the seeds and the failing inputs saved in `test/fixtures/fuzz/`. `mise run fuzz` fuzzes one target, `mdex_pure matches mdex_native` unless `--target` names another, until an input fails or for the given minutes. The Fuzz workflow fuzzes each target for an hour every night.

The two sanitizer targets leave out what [MISSING.md](../MISSING.md) lists as different from ammonia, so that a failure is a new difference:

- The option sets remove the URL attributes (`href`, `src`, `cite`), because mdex_pure checks a URL by its scheme alone.
- An input is skipped when it has `isindex`, `search` or `<?`, or `<math` or `<svg` followed by the name of a MathML or SVG integration point, because html5ever builds a different tree for them. It is also skipped when it has more than 12 start tags of formatting elements, such as `<b>` and `<a>`, because mdex_pure opens at most 12 of them again at once.
- The `style` target allows no URL scheme, because mdex_pure keeps an allowed absolute URL in `url()` as written and ammonia writes it as the `url` crate serializes it.
- An input ammonia panics on is skipped. It panics on a `style` declaration with more than 75 nested functions.
