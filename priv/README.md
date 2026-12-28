# Data

`priv/entities.tsv` holds the named character references of the HTML Standard, from https://html.spec.whatwg.org/entities.json (CC BY 4.0), as `entity<TAB>code points`. `MDExPure.Entity` compiles it into function clauses.

`priv/emoji_shortcodes.tsv` holds the 1,913 shortcodes of the [emojis](https://crates.io/crates/emojis) crate 0.9.0 ((MIT OR Apache-2.0) AND Unicode-3.0), which is where comrak looks up `:rocket:`, as `shortcode<TAB>emoji`. `MDExPure.Parser.Shortcodes` compiles it into a map. `mise run vendor-emojis 0.9.0` writes it from the crate's `src/gen/mod.rs`; the version is the one of `emojis` in comrak's `Cargo.lock`.

`priv/unicode/` holds eight tables: seven of the Unicode Character Database ([Unicode License v3](https://www.unicode.org/license.txt)), and one of the unicode-width crate (MIT OR Apache-2.0), which `MDExPure.Unicode` compiles in. comrak takes them from three crates and from the Rust standard library, which embed different Unicode versions, so mdex_pure does not use the tables of the Elixir and OTP release it runs on:

- `punctuation.txt`: the general categories P and S of Unicode 17.0.0, as in finl_unicode 1.4.0, the version in mdex_native's `Cargo.lock`.
- `anchor.txt`: the general categories L, M, N and Pc of Unicode 17.0.0, as in finl_unicode 1.4.0. They are the characters a heading id keeps.
- `case_folding.txt`: full case folding of Unicode 16.0.0, as in caseless 0.2.2.
- `lowercase.txt`, `cased.txt` and `case_ignorable.txt`: the lowercase mappings and the properties Cased and Case_Ignorable of Unicode 18.0.0, as in `str::to_lowercase` of the Rust standard library that compiled mdex_native 0.3.7. A heading id is the lowercased heading, and `Σ` lowercases to `ς` after a cased letter that no cased letter follows.
- `uppercase.txt`: the uppercase mappings of Unicode 18.0.0, as in `char::to_uppercase` of the same Rust standard library. The title of a callout without one is its type with the first character in uppercase, and `ß` becomes `SS`.
- `width.txt`: the columns of every character that does not take one, as `UnicodeWidthChar::width` of unicode-width 0.2.3 (Unicode 18.0.0) returns them, with 0 for a control character. A grid table counts its columns with them. `mise run vendor-unicode-width 0.2.3` writes it from the crate's `src/gen/tables.rs` and `src/gen/lookup.rs`; the version is the one of `unicode-width` in comrak's `Cargo.lock`.

`mise run vendor-unicode 17.0.0 16.0.0 18.0.0` writes them. When comrak changes its crates, read the versions in the `Cargo.lock` of mdex_native, which can be behind comrak's: the first is the Unicode version of finl_unicode (its table is `src/data/characters.rs`), the second is `UNICODE_VERSION` in caseless's `src/case_folding_data.rs`. The third is `char::UNICODE_VERSION` of the Rust toolchain that compiled the mdex_native release in `reference/mix.exs`. `mise run reference` records what `mdex_native` returns for every code point, and `mix test --include exhaustive` then compares the tables with it, and it names the code points a wrong version gets wrong.
