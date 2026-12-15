# MDExPure

A port of the Rust [comrak](https://crates.io/crates/comrak) Markdown parser and renderers to Elixir, without NIFs, for [MDEx](https://hex.pm/packages/mdex). It has the functions, options and node structs of `MDExNative.Comrak`, so MDEx can use either package:

```elixir
config :mdex, parser: MDExPure
```

## Status

mdex_pure is not on Hex and is not complete. Ported so far: CommonMark, with the parse and render options that apply to it, and the extensions listed below. The last items of this list say what is missing.

- `MDExPure.parse_document/2`, `MDExPure.markdown_to_html/2` and `MDExPure.document_to_html/2` work. All 652 examples of the CommonMark spec render the HTML the spec expects, and the documents equal the ones `mdex_native` builds, with the `sourcepos` of every node.
- `parse:` reads `smart`, `default_info_string`, `ignore_setext`, `leave_link_reference_definitions`, `escaped_char_spans`, `sourcepos_chars`, `relaxed_autolinks`, `relaxed_tasklist_matching`, `tasklist_in_table` and `leave_footnote_definitions`.
- `render:` reads `unsafe`, `escape`, `hardbreaks`, `sourcepos`, `github_pre_lang`, `full_info_string`, `gfm_quirks`, `compact_html`, `escaped_char_spans`, `ignore_empty_links`, `figure_with_caption`, `tasklist_classes`, `alert_style`, `attributes`, `grid_table_widths` and `grid_table_width_unit`. As in `mdex_native`, `unsafe` alone writes the attributes of links and images; headings, code blocks and code spans need `attributes` and `unsafe`.
- `extension:` reads `strikethrough`, `table`, `autolink`, `tasklist`, `footnotes`, `tagfilter`, `front_matter_delimiter`, `header_id_prefix`, `header_id_prefix_in_href`, `alerts`, `shortcodes`, `header_attributes`, `fenced_code_attributes`, `inline_code_attributes`, `link_attributes`, `phoenix_heex`, `subscript`, `superscript`, `highlight`, `insert`, `spoiler`, `underline`, `cjk_friendly_emphasis`, `greentext`, `subtext`, `multiline_block_quotes`, `description_lists`, `math_dollars`, `math_dollars_block`, `math_latex`, `math_code`, `grid_table`, `wikilinks_title_after_pipe`, `wikilinks_title_before_pipe`, `wikilinks_ignore_embeds` and `ofm_callouts`. comrak 1.4.0 has no `tagfilter`: it is the one `mdex_native` keeps, ported from its `html_formatter/tagfilter.rs`. Every example comrak runs for GFM renders the expected HTML: 669 from the GFM spec, 29 from `extensions.txt` and 26 from `regression.txt`. An alert opens after one `>`, and between `>>>` fences with `multiline_block_quotes`.
- `math_dollars` reads `$a$` and `$$a$$`, `math_latex` reads `\(a\)` and `\[a\]`, and `math_code` reads ``$`a`$`` and a code block whose info string starts with `math`. `math_dollars_block` needs `math_dollars`: a line of only `$$` opens an `MDExPure.MathBlock` that runs to the next such line or to the end of its container. The text of math is not parsed as Markdown.
- With `grid_table`, a `+---+` line opens an `MDExPure.GridTable`, which takes every following line that starts with `+` or `|` at the same indentation. When the table ends, its lines are read as a grid of display columns, a wide character taking two and a tab running to the next multiple of four, and each rectangle that `+`, `-` and `|` close is a cell. The lines of a cell are parsed as a document of their own, so a cell holds blocks, and a table inside a cell can hold another one down to five levels. Lines that draw no grid are parsed again without `grid_table`, so they render as they do with the extension off. `render: [grid_table_widths: true]` writes a `<colgroup>` with the share of each column, and `grid_table_width_unit: :ch` writes its width in `ch`.
- `wikilinks_title_after_pipe` reads `[[url|title]]` and `wikilinks_title_before_pipe` reads `[[title|url]]`, as an `MDExPure.WikiLink` that renders `<a href="url" data-wikilink="true">title</a>`; with both set, the title is after the pipe, as in comrak. `[[url]]` uses the destination as its title. The destination and the title are text, in which only backslash escapes and entities are read, each is at most 1,000 bytes, and a line ending in the destination becomes a space. `![[url]]` is the same node with `embed: true` and the same HTML; with `wikilinks_ignore_embeds`, `![[url]]` stays text, as in comrak.
- With `ofm_callouts`, a block quote whose first line is `> [!type]` is an `MDExPure.Callout`, for any type. The type is lowercased and trimmed, and each run of whitespace in it becomes a `-`. `> [!type|metadata]` keeps the text after the first `|` as `metadata`, and a `+` or `-` after the `]` sets `fold` to `:expanded` or `:collapsed`. After one whitespace character, the rest of the line is the title: it is parsed as blocks into an `MDExPure.CalloutTitle`, so a title can be a heading or a list, and a paragraph in it is written without `<p>`. The HTML is `<div class="callout" data-callout="type" data-callout-metadata="metadata" data-callout-fold="none">` around a `<div class="callout-title">` and a `<div class="callout-content">`. A callout without a title gets its type as the title, with a space for each `-` and the first character in uppercase. As in comrak, the line right after the header line continues the callout as its first paragraph even without a `>`, a title that held only footnote definitions is removed when they move to the end of the document, and with `alerts` set too the callout wins, except between `>>>` fences, which stay an alert.
- With `description_lists`, a `:` or `~` line right under a paragraph makes that paragraph the term without closing it first, as in comrak, so a link reference definition at the start of such a term stays text. After a blank line the paragraph is closed first and its definitions are read.
- The delimiters of `subscript`, `superscript`, `highlight`, `insert`, `spoiler` and `underline` are paired by the code that pairs `*` and `_`, as in comrak. A pair that makes no node of its own is an `MDExPure.EscapedTag`, which writes its delimiter around its content: `|a|` with `spoiler`, and `~~a~~` with `subscript` and without `strikethrough`. With `spoiler` and `table`, two characters that are each `|` or `'` do not end a table cell, which is comrak's `table_cell_spoiler` rule as it is written.
- With `phoenix_heex`, `{` and `}` in the text of every `code` element of the HTML become `&lbrace;` and `&rbrace;`, so HEEx does not read a code sample as an expression. `mdex_native` does that with the Rust crate lol_html 3.0.3; `MDExPure.CodeBraces` ports its tokenizer, the parts of the HTML tree builder it simulates, and its two parser modes, so the same braces are escaped in raw HTML too. As in `mdex_native`, nothing is escaped in a document where lol_html stops, which is a `<title>`, `<textarea>`, `<script>`, `<style>`, `<xmp>`, `<iframe>`, `<noembed>`, `<noframes>`, `<noscript>` or `<plaintext>` start tag inside `<select>` or after `<frameset>`. With or without `phoenix_heex`, `&amp;lbrace;` and `&amp;rbrace;` in the HTML become `&lbrace;` and `&rbrace;`, as in `mdex_native`.
- Not ported yet, which is every difference from `mdex_native`: the extensions `ofm_comments`, `ofm_block_ids`, `inline_footnotes`, `block_directive`, `image_url_rewriter` and `link_url_rewriter`; `syntax_highlight:`; `sanitize:`; the XML and CommonMark renderers; and the `budget:` limits, which MDEx refuses with `MDEx.UnsupportedOptionError` when its parser is `MDExPure`. The 41 examples in `test/fixtures/known_failures.exs` each need one of the first four.
- Every other option is ignored without an error, so a document that needs another extension renders without it. That covers the rest of `extension:`, the options that belong to an extension, such as `list_style`, and `syntax_highlight:`, so a code block renders without highlighting.
- `MDExPure.anchorize/1` and `MDExPure.dangerous_url?/1` work. `document_to_html/2` writes an `MDExPure.Raw` node as it is, which is how MDEx puts the output of `codefence_renderers` in a document.
- `markdown_to_xml/2`, `document_to_xml/2`, `document_to_commonmark/2` and `safe_html/2` report `MDExPure.NotImplementedError`. So do `markdown_to_html/2` and `document_to_html/2` when `sanitize:` is set to anything but `nil` or `false`, because the sanitizer is not ported yet: they return `{:error, %MDExPure.NotImplementedError{function: {:safe_html, 2}}}` and never the HTML without the sanitizing.

## Tests

`mix test` checks mdex_pure against comrak 1.4.0:

- `test/spec_test.exs` renders the 2,281 examples comrak runs in its own CI (the CommonMark and GFM specs, cmark-gfm's extension, regression and smart punctuation tests, and the examples on comrak's `docs/` pages) and compares the HTML.
- `test/differential_test.exs` parses the same examples and compares the document with the one `mdex_native` 0.3.7 builds.
- `test/reference_test.exs` checks the examples themselves: `mdex_native` must render each one to the HTML comrak expects.

- `test/property_test.exs` builds random documents with StreamData, under random combinations of the options above, and compares the HTML and the document with `mdex_native`'s. One property renders random raw HTML under `phoenix_heex` and compares the escaped braces with lol_html's.
- `test/unicode_test.exs` checks the Unicode tables against `mdex_native`: which characters are punctuation next to `*` and `_`, which are CJK for `cjk_friendly_emphasis`, how link labels fold case, what `anchorize/1` returns, and the title a callout gets from its type. `mix test --include exhaustive` checks them for every code point, which takes three minutes.
- `test/differential_test.exs` has one more test behind `--include exhaustive`, which takes 50 seconds: tables at comrak's limits of 65,535 cells in a row and 500,000 cells made up for short rows.
- `test/scaling_test.exs` renders 173 inputs that make a naive Markdown parser quadratic, at two sizes, and fails when doubling the input more than 2.6 times the BEAM reductions.
- `fuzz/` is a coverage-guided fuzz target against `mdex_native`, in its own Mix project. See [fuzz/README.md](fuzz/README.md).

`test/fixtures/known_failures.exs` lists the examples mdex_pure does not pass yet. An example that starts passing fails its test until it is removed from the list. `MIX_ENV=test mix mdex_pure.known_failures` rewrites the list from the examples that fail now; the diff must only remove examples.

The dev chores are [mise](https://mise.jdx.dev) tasks in `mise.toml`; `mise tasks` lists them. `mise run vendor-fixtures PATH_TO_COMRAK_CHECKOUT` copies the example files from a comrak checkout at a release tag, with the submodules `vendor/commonmark-spec` and `vendor/cmark-gfm` initialized, and makes the edits to the GFM files that comrak's `script/cibuild` makes.

## Laws

`laws/` proves properties of mdex_pure's functions for every input with Lynx and Lean 4, in its own Mix project. See [laws/README.md](laws/README.md).

## Data

`priv/entities.tsv` holds the named character references of the HTML Standard, from https://html.spec.whatwg.org/entities.json (CC BY 4.0), as `entity<TAB>code points`. `MDExPure.Entity` compiles it into function clauses.

`priv/emoji_shortcodes.tsv` holds the 1,913 shortcodes of the [emojis](https://crates.io/crates/emojis) crate 0.9.0 ((MIT OR Apache-2.0) AND Unicode-3.0), which is where comrak looks up `:rocket:`, as `shortcode<TAB>emoji`. `MDExPure.Parser.Shortcodes` compiles it into a map. `mise run vendor-emojis 0.9.0` writes it from the crate's `src/gen/mod.rs`; the version is the one of `emojis` in comrak's `Cargo.lock`.

`priv/unicode/` holds eight tables: seven of the Unicode Character Database ([Unicode License v3](https://www.unicode.org/license.txt)), and one of the unicode-width crate (MIT OR Apache-2.0), which `MDExPure.Unicode` compiles in. comrak takes them from three crates and from the Rust standard library, which embed different Unicode versions, so mdex_pure does not use the tables of the Elixir and OTP release it runs on:

- `punctuation.txt`: the general categories P and S of Unicode 17.0.0, as in finl_unicode 1.4.0.
- `anchor.txt`: the general categories L, M, N and Pc of Unicode 17.0.0, as in finl_unicode 1.4.0. They are the characters a heading id keeps.
- `case_folding.txt`: full case folding of Unicode 16.0.0, as in caseless 0.2.2.
- `lowercase.txt`, `cased.txt` and `case_ignorable.txt`: the lowercase mappings and the properties Cased and Case_Ignorable of Unicode 18.0.0, as in `str::to_lowercase` of the Rust standard library that compiled mdex_native 0.3.7. A heading id is the lowercased heading, and `Σ` lowercases to `ς` after a cased letter that no cased letter follows.
- `uppercase.txt`: the uppercase mappings of Unicode 18.0.0, as in `char::to_uppercase` of the same Rust standard library. The title of a callout without one is its type with the first character in uppercase, and `ß` becomes `SS`.
- `width.txt`: the columns of every character that does not take one, as `UnicodeWidthChar::width` of unicode-width 0.2.3 (Unicode 18.0.0) returns them, with 0 for a control character. A grid table counts its columns with them. `mise run vendor-unicode-width 0.2.3` writes it from the crate's `src/gen/tables.rs` and `src/gen/lookup.rs`; the version is the one of `unicode-width` in comrak's `Cargo.lock`.

`mise run vendor-unicode 17.0.0 16.0.0 18.0.0` writes them. When comrak changes its crates, read the versions in comrak's `Cargo.lock` at the release mdex_pure matches: the first is the Unicode version of finl_unicode (its table is `src/data/characters.rs`), the second is `UNICODE_VERSION` in caseless's `src/case_folding_data.rs`. The third is `char::UNICODE_VERSION` of the Rust toolchain that compiled the mdex_native release in `mix.exs`. `mix test --include exhaustive` then compares the tables with `mdex_native` for every code point, and it names the code points a wrong version gets wrong.

## License

Copyright 2026 Leandro Pereira. mdex_pure is licensed under the Apache License, Version 2.0: see [LICENSE.md](LICENSE.md).
