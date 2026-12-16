# mdex_pure laws

Proofs, with [Lynx](https://hex.pm/packages/lynx) and Lean 4, that mdex_pure's functions keep a property for every input. It is a separate Mix project because Lynx needs Elixir 1.18 or later and [Elan](https://github.com/leanprover/elan) with `lake` on `PATH`.

```sh
cd laws
mix deps.get
mix test --only laws
```

The first run builds Lynx's Lean library in about three minutes. The Laws workflow runs on every push to `main` that changes `lib/`, `priv/` or `laws/`.

## Proven so far

- `MDExPure.Parser.Cjk.cjk?/1` and `MDExPure.Unicode.punctuation?/1` return `true` or `false` for every integer, and `cjk?/1` returns `false` for every integer below 0x1100.
- `MDExPure.Strings.trim_slice/1` and `MDExPure.Strings.unescape/1` return, for every binary, a binary that is not longer than the input.
- `MDExPure.Html.escape/1` returns, for every binary, iodata without a `<`, `>`, `"` or NUL byte.
- `MDExPure.Strings.normalize_code/1` and `MDExPure.Strings.unquote_title/1`, the step of `clean_title/1` that removes the quotes or parentheses around a link title, return, for every binary, a binary of the same size or two bytes shorter.
- `MDExPure.Parser.Table.unescape_pipes/1` returns, for every binary, a binary that is not longer than the input and a list.
- `MDExPure.CodeBraces.escape/1` returns every binary without a `{` or `}` byte unchanged.
- `MDExPure.Anchorizer.anchorize/2` gives an empty heading an id that is neither empty nor the id reserved before it, for every reserved binary.
- `MDExPure.Parser.Math.block_fence?/1` returns `true` or `false` for every binary, and `true` only for a binary of two bytes or more.
- `MDExPure.Parser.Math.closing_dollar/3` returns `nil` or an offset after `pos`, for every binary, every `pos` from 1 to the size of the binary and every third argument, so the scan for a closing `$` moves forward.
- `MDExPure.Parser.Math.closing_latex/3` returns `nil` or an offset at or after `pos`, for every binary, every `pos` from 0 and every closing byte.
- `MDExPure.Parser.GridTable.Layout.trim_end/1` returns, for every binary, a binary that is not longer than the input, and `MDExPure.Parser.GridTable.Layout.rule?/2` returns `true` or `false` for every binary and every fill byte.
- `MDExPure.Unicode.width/1` returns 0, 1, 2 or 3 for every integer.
- `MDExPure.Parser.Wikilink.component/2` returns `nil` or an offset after `pos`, for every binary and every `pos` from 0, so the scan for the end of a wikilink part moves forward.
- `MDExPure.Parser.Wikilink.trimmed_range/3` returns, for every binary and every `start` and `stop` with `0 <= start <= stop <= byte_size(input)`, a range `{first, last}` with `start <= first <= last <= stop`, so a trimmed wikilink part stays inside the part.
- `MDExPure.Parser.Callouts.header/1` returns, for every binary, `nil` or a header whose `title_start` is at least 4 and at most the size of the binary, so the block parser never moves past the end of the line for a callout title.
- `MDExPure.Parser.Comments.inline_end/2` returns `nil` or an offset after `pos`, for every binary and every `pos` from 0, so the scan for the `%%` that closes an inline comment ends at an offset after its opener.
- `MDExPure.Parser.Comments.block_end/2` returns, for every binary and every `offset` from 0, `nil` or an offset `found` with `offset <= found` and `found + 2 <= byte_size(line)`, so the `%%` that closes a block comment is inside the line and the block parser never moves past its end.
- `MDExPure.Parser.InlineFootnotes.bracket_pairs/1` returns a list for every binary, so the scan that pairs each `[` with its `]` for an inline footnote ends without an error on any bytes.
- `MDExPure.Parser.BlockIds.name_start/2` returns an offset from 0 to `pos`, for every binary and every `pos` from 0 to its size, so the scan back over the name of a block identifier stays inside the content.
- `MDExPure.Html.escape_content/1`, the escaping of `safe_html/2` with `escape_content: true`, returns, for every binary, iodata without a `<`, `>`, `"`, `'` or `/` byte.

`BLOCKED.md` lists the functions a law was attempted for and the error that stopped it.
