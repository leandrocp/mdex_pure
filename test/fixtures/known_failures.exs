# The examples mdex_pure does not pass yet, by fixture file and example number,
# as numbers or ranges. `:html` is read by test/spec_test.exs and `:ast` by
# test/differential_test.exs. A listed example that passes fails its test until
# it is removed from here, so this file only gets shorter.
%{
  html: %{
    "docs/extensions/block-directive.md" => [1..7],
    "docs/extensions/description-lists.md" => [45],
    "docs/extensions/footnotes.md" => [29],
    "docs/extensions/inline-footnotes.md" => [1..7],
    "docs/extensions/ofm-block-ids.md" => [1..6],
    "docs/extensions/superscript-subscript.md" => [25, 29]
  },
  ast: %{
    "docs/extensions/block-directive.md" => [1..7],
    "docs/extensions/description-lists.md" => [45],
    "docs/extensions/footnotes.md" => [29],
    "docs/extensions/inline-footnotes.md" => [1..7],
    "docs/extensions/ofm-block-ids.md" => [1..6],
    "docs/extensions/superscript-subscript.md" => [25, 29]
  }
}
