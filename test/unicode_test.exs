defmodule MDExPure.UnicodeTest do
  use ExUnit.Case, async: true

  alias MDExPure.Test.Reference

  # Every code point from U+0080. A function: as a module attribute, the list would be compiled into each test that uses it.
  defp codepoints, do: Enum.concat(0x80..0xD7FF, 0xE000..0x10FFFF)

  test "punctuation next to a delimiter run, at both ends of every range of priv/unicode/punctuation.txt" do
    codepoints =
      for line <- File.stream!(Path.expand("../priv/unicode/punctuation.txt", __DIR__)),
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

  test "CJK characters next to a delimiter run, around every range comrak's `is_cjk` has" do
    spans =
      [0x10F0..0x33FF, 0xA480..0xA4D0, 0xA950..0xA990, 0xABF0..0xAC10, 0xD790..0xD7FF, 0xF8F0..0xFFFD, 0x16FD0..0x1B310] ++
        [0x1D2F0..0x1D380, 0x1F1A0..0x1F270, 0x1F7D0..0x1F7E0, 0x1FFF0..0x20010, 0x3FFF0..0x40010, 0xE00F0..0xE0200]

    assert differing_next_to_cjk_delimiter_run(Enum.concat(spans)) == []
  end

  @tag :exhaustive
  @tag timeout: 300_000
  test "CJK characters next to a delimiter run, for every code point from U+0080" do
    assert differing_next_to_cjk_delimiter_run(codepoints()) == []
  end

  test "case folding of link labels, for every folding of priv/unicode/case_folding.txt" do
    assert map_size(case_folding()) > 1_000
    assert differing_labels(case_folding() |> Map.keys() |> Enum.sort()) == []
  end

  @tag :exhaustive
  @tag timeout: 300_000
  test "case folding of link labels, for every code point from U+0080" do
    assert differing_labels(codepoints()) == []
  end

  test "anchors, for the lowercase mappings and both ends of every range of priv/unicode" do
    lowercase =
      for line <- File.stream!(Path.expand("../priv/unicode/lowercase.txt", __DIR__)), do: line |> String.split(";") |> hd() |> String.to_integer(16)

    ends =
      for file <- ["anchor.txt", "cased.txt", "case_ignorable.txt"],
          line <- File.stream!(Path.expand("../priv/unicode/#{file}", __DIR__)),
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

  test "default callout titles, for the uppercase and lowercase mappings of priv/unicode" do
    codepoints =
      for file <- ["uppercase.txt", "lowercase.txt"],
          line <- File.stream!(Path.expand("../priv/unicode/#{file}", __DIR__)),
          uniq: true,
          do: line |> String.split(";") |> hd() |> String.to_integer(16)

    assert length(codepoints) > 2_900
    assert differing_callout_titles(codepoints) == []
  end

  @tag :exhaustive
  @tag timeout: 300_000
  test "default callout titles, for every code point" do
    assert differing_callout_titles(Enum.concat(0x01..0x7F, codepoints())) == []
  end

  # The title is the callout type with its first character in uppercase. The
  # type is `x<char>` once, so that the character is not the first one.
  defp differing_callout_titles(codepoints) do
    options = [extension: [ofm_callouts: true]]

    codepoints
    |> Enum.reject(&(&1 in [?\n, ?\r, ?], ?|]))
    |> Enum.chunk_every(2_000)
    |> Enum.flat_map(fn chunk ->
      markdown = Enum.map_join(chunk, "\n", &"> [!#{<<&1::utf8>>}a]\n\n> [!x#{<<&1::utf8>>}]\n")

      if Reference.same?(:markdown_to_html, [[markdown, options]], [MDExPure.markdown_to_html(markdown, options)]) do
        []
      else
        Enum.filter(chunk, fn codepoint ->
          markdown = "> [!#{<<codepoint::utf8>>}a]\n\n> [!x#{<<codepoint::utf8>>}]\n"
          MDExPure.markdown_to_html(markdown, options) != Reference.markdown_to_html(markdown, options)
        end)
      end
    end)
  end

  defp differing_anchors(codepoints) do
    texts =
      for codepoint <- codepoints,
          text <- [
            <<codepoint::utf8>>,
            <<"Α", codepoint::utf8, "Σ">>,
            <<"ΑΣ", codepoint::utf8>>,
            <<"ΑΣ", codepoint::utf8, "Α">>,
            <<codepoint::utf8, "Σ">>
          ],
          do: {codepoint, text}

    texts
    |> Enum.chunk_every(8_192)
    |> Enum.flat_map(fn chunk ->
      if Reference.same?(:anchorize, for({_codepoint, text} <- chunk, do: [text]), for({_codepoint, text} <- chunk, do: MDExPure.anchorize(text))),
        do: [],
        else: Enum.filter(chunk, fn {_codepoint, text} -> MDExPure.anchorize(text) != Reference.anchorize(text) end)
    end)
  end

  defp case_folding, do: mapping("case_folding.txt")

  defp mapping(file) do
    for line <- File.stream!(Path.expand("../priv/unicode/#{file}", __DIR__)), not String.starts_with?(line, "#"), into: %{} do
      [code, folded] = line |> String.trim() |> String.split("; ")
      {String.to_integer(code, 16), for(code <- String.split(folded, " "), into: "", do: <<String.to_integer(code, 16)::utf8>>)}
    end
  end

  # "[n X]" refers to the definition "[n Y]: /u" when X and Y fold to the same
  # text. Y is what priv/unicode/case_folding.txt folds X to, and X in the
  # lowercase and uppercase of priv/unicode, where a missing folding would show.
  defp differing_labels(codepoints) do
    mappings = [case_folding(), mapping("lowercase.txt"), mapping("uppercase.txt")]

    pairs =
      for codepoint <- codepoints,
          character = <<codepoint::utf8>>,
          other <- Enum.uniq(for(mapping <- mappings, do: mapping[codepoint])),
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

  # With `cjk_friendly_emphasis`, in "**a.**X" the last "**" closes strong when X is a CJK character,
  # and in "X**.a**" the first "**" opens it when X is one or an ideographic variation selector.
  # "é", "." and "\u2018" before a variation selector X are the character two before the run.
  defp differing_next_to_cjk_delimiter_run(codepoints) do
    markdown = fn codepoint ->
      character = <<codepoint::utf8>>
      "**a.**#{character}\n\n#{character}**.a**\n\né#{character}**.a**\n\n.#{character}**.a**\n\n**a.#{character}**b\n\n**a\u2018#{character}**b\n\n"
    end

    codepoints
    |> Enum.chunk_every(8_192)
    |> Task.async_stream(&differing(&1, markdown, extension: [cjk_friendly_emphasis: true]), timeout: 120_000)
    |> Enum.flat_map(fn {:ok, codepoints} -> codepoints end)
  end

  # The items whose Markdown mdex_pure and mdex_native render differently.
  defp differing(items, markdown, options \\ []) do
    document = Enum.map_join(items, markdown)

    if Reference.same?(:markdown_to_html, [[document, options]], [MDExPure.markdown_to_html(document, options)]),
      do: [],
      else: Enum.filter(items, &(MDExPure.markdown_to_html(markdown.(&1), options) != Reference.markdown_to_html(markdown.(&1), options)))
  end
end
