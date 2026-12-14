defmodule MDExPure.UnicodeTest do
  use ExUnit.Case, async: true

  # Every code point from U+0080. A function: as a module attribute, the list would be compiled into each test that uses it.
  defp codepoints, do: Enum.concat(0x80..0xD7FF, 0xE000..0x10FFFF)

  test "punctuation next to a delimiter run, at both ends of every range of priv/unicode/punctuation.txt" do
    codepoints =
      for line <- File.stream!("priv/unicode/punctuation.txt"),
          not String.starts_with?(line, "#"),
          [first, last] = line |> String.trim() |> String.split("..") |> Enum.map(&String.to_integer(&1, 16)),
          codepoint <- [first - 1, first, last, last + 1],
          codepoint in 0x80..0xD7FF or codepoint in 0xE000..0x10FFFF,
          uniq: true,
          do: codepoint

    assert length(codepoints) > 1_000
    assert differing_next_to_delimiter_run(codepoints) == []
  end

  @tag :exhaustive
  @tag timeout: 300_000
  test "punctuation and whitespace next to a delimiter run, for every code point from U+0080" do
    assert differing_next_to_delimiter_run(codepoints()) == []
  end

  test "case folding of link labels, for every folding of priv/unicode/case_folding.txt" do
    assert map_size(case_folding()) > 1_000
    assert differing_labels(Map.keys(case_folding())) == []
  end

  @tag :exhaustive
  @tag timeout: 300_000
  test "case folding of link labels, for every code point from U+0080" do
    assert differing_labels(codepoints()) == []
  end

  test "anchors, for the lowercase mappings and both ends of every range of priv/unicode" do
    lowercase = for line <- File.stream!("priv/unicode/lowercase.txt"), do: line |> String.split(";") |> hd() |> String.to_integer(16)

    ends =
      for file <- ["anchor.txt", "cased.txt", "case_ignorable.txt"],
          line <- File.stream!(Path.join("priv/unicode", file)),
          [first, last] = line |> String.trim() |> String.split("..") |> Enum.map(&String.to_integer(&1, 16)),
          codepoint <- [first - 1, first, last, last + 1],
          codepoint in 0..0xD7FF or codepoint in 0xE000..0x10FFFF,
          do: codepoint

    codepoints = Enum.uniq(lowercase ++ ends)

    assert length(codepoints) > 4_000
    assert differing_anchors(codepoints) == []
  end

  @tag :exhaustive
  @tag timeout: 300_000
  test "anchors, for every code point" do
    assert differing_anchors(Enum.concat(0..0x7F, codepoints())) == []
  end

  defp differing_anchors(codepoints) do
    for codepoint <- codepoints,
        text <- [
          <<codepoint::utf8>>,
          <<"Α", codepoint::utf8, "Σ">>,
          <<"ΑΣ", codepoint::utf8>>,
          <<"ΑΣ", codepoint::utf8, "Α">>,
          <<codepoint::utf8, "Σ">>
        ],
        MDExPure.anchorize(text) != MDExNative.Comrak.anchorize(text),
        do: {codepoint, text}
  end

  defp case_folding do
    for line <- File.stream!("priv/unicode/case_folding.txt"), not String.starts_with?(line, "#"), into: %{} do
      [code, folded] = line |> String.trim() |> String.split("; ")
      {String.to_integer(code, 16), for(code <- String.split(folded, " "), into: "", do: <<String.to_integer(code, 16)::utf8>>)}
    end
  end

  # "[n X]" refers to the definition "[n Y]: /u" when X and Y fold to the same
  # text. Y is what priv/unicode/case_folding.txt folds X to, and X in the
  # other cases Elixir and OTP know, where a missing folding would show.
  defp differing_labels(codepoints) do
    case_folding = case_folding()

    pairs =
      for codepoint <- codepoints,
          character = <<codepoint::utf8>>,
          other <- Enum.uniq([case_folding[codepoint], String.downcase(character), String.upcase(character), :string.casefold(character)]),
          other not in [nil, character],
          do: {codepoint, other}

    pairs
    |> Enum.chunk_every(2_048)
    |> Enum.flat_map(&differing(&1, fn {codepoint, other} -> "[#{codepoint} #{<<codepoint::utf8>>}]: /u\n\n[#{codepoint} #{other}]\n\n" end))
  end

  # In "a*Xb*" the first "*" opens emphasis unless X is whitespace or
  # punctuation, and in "*aX*" the last "*" closes it unless X is whitespace.
  defp differing_next_to_delimiter_run(codepoints) do
    codepoints
    |> Enum.chunk_every(8_192)
    |> Task.async_stream(&differing(&1, fn codepoint -> "a*#{<<codepoint::utf8>>}b*\n\n*a#{<<codepoint::utf8>>}*\n\n" end), timeout: 120_000)
    |> Enum.flat_map(fn {:ok, codepoints} -> codepoints end)
  end

  # The items whose Markdown mdex_pure and mdex_native render differently.
  defp differing(items, markdown) do
    document = Enum.map_join(items, markdown)

    if MDExPure.markdown_to_html(document, []) == MDExNative.Comrak.markdown_to_html(document, []),
      do: [],
      else: Enum.filter(items, &(MDExPure.markdown_to_html(markdown.(&1), []) != MDExNative.Comrak.markdown_to_html(markdown.(&1), [])))
  end
end
