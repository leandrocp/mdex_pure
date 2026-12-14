# The examples mdex_pure does not pass yet, by fixture file and example number,
# as numbers or ranges. `:html` is read by test/spec_test.exs and `:ast` by
# test/differential_test.exs. A listed example that passes fails its test until
# it is removed from here, so this file only gets shorter.
%{
  html: %{
    "docs/extensions/alerts.md" => [35],
    "docs/extensions/attributes.md" => [43],
    "docs/extensions/autolink.md" => [44],
    "docs/extensions/block-directive.md" => [1..7],
    "docs/extensions/description-lists.md" => [45],
    "docs/extensions/footnotes.md" => [29],
    "docs/extensions/grid-table.md" => [1..2, 6, 8..9, 11..13, 15..32, 34, 36, 39, 41..50, 52..54],
    "docs/extensions/inline-footnotes.md" => [1..7],
    "docs/extensions/ofm-block-ids.md" => [1..6],
    "docs/extensions/ofm-callouts.md" => [1..2, 4, 7, 9..25, 27, 30],
    "docs/extensions/ofm-comments.md" => [1..4, 6..10, 12..13, 16..20],
    "docs/extensions/superscript-subscript.md" => [25, 29],
    "docs/extensions/table.md" => [44, 47],
    "docs/extensions/wikilinks.md" => [1..11, 13..15, 17..19, 21..29, 31..38],
    "docs/options/escaped-char-spans.md" => [11],
    "docs/options/grid-table-width-unit.md" => [1..2],
    "docs/options/grid-table-widths.md" => [1..2],
    "docs/options/hardbreaks.md" => [12]
  },
  ast: %{
    "docs/extensions/alerts.md" => [35],
    "docs/extensions/attributes.md" => [43],
    "docs/extensions/autolink.md" => [44],
    "docs/extensions/block-directive.md" => [1..7],
    "docs/extensions/description-lists.md" => [45],
    "docs/extensions/footnotes.md" => [29],
    "docs/extensions/grid-table.md" => [1..2, 6, 8..9, 11..13, 15..32, 34, 36, 39, 41..50, 52..54],
    "docs/extensions/inline-footnotes.md" => [1..7],
    "docs/extensions/ofm-block-ids.md" => [1..6],
    "docs/extensions/ofm-callouts.md" => [1..2, 4, 7, 9..25, 27, 30],
    "docs/extensions/ofm-comments.md" => [1..4, 6..10, 12..13, 16..20],
    "docs/extensions/superscript-subscript.md" => [25, 29],
    "docs/extensions/table.md" => [44, 47],
    "docs/extensions/wikilinks.md" => [1..11, 13..15, 17..19, 21..29, 31..38],
    "docs/options/escaped-char-spans.md" => [11],
    "docs/options/grid-table-width-unit.md" => [1..2],
    "docs/options/grid-table-widths.md" => [1..2],
    "docs/options/hardbreaks.md" => [12]
  }
}
