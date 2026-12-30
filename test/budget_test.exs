defmodule MDExPure.BudgetTest do
  use ExUnit.Case, async: true

  @extension [table: true, strikethrough: true, autolink: true]
  @limit 8_000_000
  @options [extension: @extension, budget: [parse_memory: @limit]]
  @memory_exceeded {:error, %MDEx.ParseMemoryExceededError{parse_memory: @limit}}

  @mixed "## T\n\nSome *text*, `code`, [a link](https://e.com).\n\n- one\n\n|a|b|\n|-|-|\n|1|2|\n\n"

  test "parse_document/2 returns ParseMemoryExceededError over parse_memory:" do
    assert MDExPure.parse_document(String.duplicate(">", 50_000), @options) == @memory_exceeded
  end

  test "to_html/2 returns ParseMemoryExceededError over parse_memory:" do
    assert MDExPure.to_html(String.duplicate(">", 50_000), @options) == @memory_exceeded
  end

  test "to_xml/2 returns ParseMemoryExceededError over parse_memory:" do
    assert MDExPure.to_xml(String.duplicate(">", 50_000), @options) == @memory_exceeded
  end

  test "parse_document!/2 raises ParseMemoryExceededError over parse_memory:" do
    assert_raise MDEx.ParseMemoryExceededError, fn -> MDExPure.parse_document!(String.duplicate(">", 50_000), @options) end
  end

  for {name, columns, rows} <- [{"4 KB", 500, 1_000}, {"48 KB", 5_000, 14_000}] do
    test "a table of #{name} whose short rows are filled up is refused" do
      assert MDExPure.parse_document(table(unquote(columns), unquote(rows)), @options) == @memory_exceeded
    end
  end

  for depth <- [20, 50, 100] do
    test "50 KB of paragraphs inside #{depth} block quotes are refused" do
      assert MDExPure.parse_document(fill(String.duplicate(">", unquote(depth)) <> "a\n\n"), @options) == @memory_exceeded
    end
  end

  test "50 KB of ordinary Markdown gives the same document with and without the limit" do
    markdown = fill(@mixed)
    assert {:ok, document} = MDExPure.parse_document(markdown, extension: @extension, budget: [parse_memory: 32_000_000])
    assert MDExPure.parse_document(markdown, extension: @extension) == {:ok, document}
  end

  test "the rest of a larger binary the Markdown is a part of does not count" do
    markdown = binary_part(String.duplicate("a", 20_000_000), 0, 100)
    assert {:ok, _document} = MDExPure.parse_document(markdown, @options)
  end

  test "50 KB of prose passes" do
    assert {:ok, _document} = MDExPure.parse_document(fill("Some plain words in a line of text.\n"), @options)
  end

  test "the inline nodes of one paragraph count" do
    assert MDExPure.parse_document(fill("*a* "), @options) == @memory_exceeded
  end

  @tag :shared_binaries
  test "the text of one long line counts" do
    assert MDExPure.parse_document(String.duplicate("a", 9_000_000), @options) == @memory_exceeded
  end

  test "the text of a code block counts" do
    assert MDExPure.parse_document("```\n" <> String.duplicate("aaaa\n", 1_000_000), @options) == @memory_exceeded
  end

  @tag :shared_binaries
  test "front matter counts" do
    markdown = "---\n" <> String.duplicate("a", 9_000_000) <> "\n---\n"
    options = [extension: [front_matter_delimiter: "---"], budget: [parse_memory: @limit]]
    assert MDExPure.parse_document(markdown, options) == @memory_exceeded
  end

  test "the line endings of blank CRLF lines count" do
    assert limit_error?(String.duplicate("\r\n", 1_000_000), [], @limit)
  end

  test "the lines of front matter count" do
    assert limit_error?("---\n" <> String.duplicate("\n", 1_000_000) <> "---\n", [front_matter_delimiter: "---"], @limit)
  end

  test "the escaped pipes of a table cell count" do
    assert limit_error?("|a|\n|-|\n|" <> String.duplicate("\\|", 1_000_000) <> "|\n", [table: true], @limit)
  end

  test "the attributes of a heading count" do
    assert limit_error?("# x {" <> String.duplicate(".a ", 500_000) <> "}\n", [header_attributes: true], @limit)
  end

  test "email autolinks count" do
    assert limit_error?(String.duplicate("a@b.c ", 1_000), [autolink: true], 500_000)
  end

  test "inline footnotes count" do
    assert limit_error?(String.duplicate("a^[b *c*] ", 1_000), [footnotes: true, inline_footnotes: true], 1_000_000)
  end

  test "the cells of a grid table count" do
    markdown = "+---+---+\n" <> String.duplicate("| a | b |\n+---+---+\n", 1_000)
    assert limit_error?(markdown, [grid_table: true], 1_000_000)
  end

  test "link reference definitions count" do
    markdown = Enum.map_join(1..5_000, "\n", &"[l#{&1}]: /u")
    assert limit_error?(markdown, [], 1_000_000)
  end

  test "a document that is already parsed is rendered, whatever the budget" do
    document = MDExPure.parse_document!("*a*")
    budget = [parse_memory: 1, parse_time: 1]
    assert MDExPure.to_html(document, budget: budget) == {:ok, "<p><em>a</em></p>"}
    assert {:ok, _xml} = MDExPure.to_xml(document, budget: budget)
  end

  test "to_markdown/2 ignores the budget when it parses its own output to leave out backslashes" do
    document = MDExPure.parse_document!("1\\. \\*a\\*")
    render = [experimental_minimize_commonmark: true]
    assert MDExPure.to_markdown(document, render: render, budget: [parse_memory: 1]) == MDExPure.to_markdown(document, render: render)
  end

  test "0 and nil mean no limit" do
    markdown = String.duplicate(">", 50_000)

    for budget <- [nil, [], [parse_time: 0, parse_memory: nil], %{parse_time: nil, parse_memory: 0}] do
      assert {:ok, _document} = MDExPure.parse_document(markdown, budget: budget)
    end
  end

  test "the largest limits are accepted" do
    max = 2 ** 64 - 1
    assert {:ok, _document} = MDExPure.parse_document("a", budget: [parse_time: max, parse_memory: max])
  end

  test "an empty document counts" do
    assert MDExPure.parse_document("", budget: [parse_memory: 1]) == {:error, %MDEx.ParseMemoryExceededError{parse_memory: 1}}
  end

  test "every function returns ParseTimeExceededError over parse_time:" do
    markdown = String.duplicate("*a* ", 200_000)
    exceeded = {:error, %MDEx.ParseTimeExceededError{parse_time: 1}}

    for function <- [:parse_document, :to_html, :to_xml] do
      assert {function, apply(MDExPure, function, [markdown, [budget: [parse_time: 1]]])} == {function, exceeded}
    end
  end

  test "parse_time: stops a parse long before its end" do
    markdown = String.duplicate("a\n\n", 60_000)
    {full, {:ok, _document}} = :timer.tc(fn -> MDExPure.parse_document(markdown) end)
    {stopped, {:error, %MDEx.ParseTimeExceededError{}}} = :timer.tc(fn -> MDExPure.parse_document(markdown, budget: [parse_time: 1]) end)
    assert stopped < full / 5
  end

  test "parse_time: stops a parse whose lines are slow" do
    markdown = "|a|\n|-|\n" <> String.duplicate("|" <> String.duplicate("a|", 60_000) <> "\n", 60)
    {stopped, result} = :timer.tc(fn -> MDExPure.parse_document(markdown, extension: @extension, budget: [parse_time: 100]) end)
    assert result == {:error, %MDEx.ParseTimeExceededError{parse_time: 100}}
    assert stopped < 1_000_000
  end

  test "a parse within parse_time: returns the document" do
    assert MDExPure.parse_document("*a*", budget: [parse_time: 60_000]) == MDExPure.parse_document("*a*")
  end

  test "the memory limit is reported when both limits are set and only it is exceeded" do
    assert MDExPure.parse_document("a", budget: [parse_time: 60_000, parse_memory: 1]) == {:error, %MDEx.ParseMemoryExceededError{parse_memory: 1}}
  end

  test "Markdown that is not valid UTF-8 is refused before the budget applies" do
    assert {:error, %MDEx.InvalidInputError{reason: :invalid_utf8}} = MDExPure.parse_document(<<255>>, budget: [parse_memory: 1])
  end

  @spec limit_error?(String.t(), keyword(boolean()), pos_integer()) :: boolean()
  defp limit_error?(markdown, extension, limit) do
    MDExPure.parse_document(markdown, extension: extension, budget: [parse_memory: limit]) ==
      {:error, %MDEx.ParseMemoryExceededError{parse_memory: limit}}
  end

  @spec table(pos_integer(), pos_integer()) :: String.t()
  defp table(columns, rows), do: row(columns, "a") <> "\n" <> row(columns, "-") <> "\n" <> String.duplicate("a\n", rows)

  @spec row(pos_integer(), String.t()) :: String.t()
  defp row(columns, cell), do: Enum.map_join(1..columns, "|", fn _ -> cell end)

  @spec fill(String.t()) :: String.t()
  defp fill(markdown), do: String.duplicate(markdown, div(50_000, byte_size(markdown)))
end
