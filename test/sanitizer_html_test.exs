defmodule MDExPure.SanitizerHtmlTest do
  use ExUnit.Case, async: true

  alias MDExPure.Sanitizer.Html
  alias MDExPure.Test.Html5lib

  for path <- Html5lib.files(), scripting <- [true, false] do
    test "#{Html5lib.name(path)} of html5lib-tests with scripting #{scripting}" do
      assert Html5lib.failures(unquote(path), unquote(scripting)) == []
    end
  end

  test "text with a space in it after the end tag of html goes into the body in parse/1" do
    assert Html.parse("<body></body></html>a b") == [{"html", [], [{"head", [], []}, {"body", [], ["a b"]}]}]
  end

  @size 2_000
  @max_growth 2.6
  @max_square_growth 5.2

  for input <- [
        :nested_block_quotes,
        :nested_divs,
        :nested_divs_in_an_object,
        :nested_divs_and_end_tags_of_no_open_element,
        :nested_lists,
        :nested_table_cells,
        :nested_formatting,
        :links_without_end_tags,
        :misnested_formatting,
        :misnested_formatting_in_nested_divs,
        :formatting_with_distinct_attributes,
        :links_after_formatting_with_distinct_attributes,
        :closed_formatting_after_formatting_with_distinct_attributes,
        :attributes_of_one_tag,
        :elements_of_distinct_names,
        :text_in_a_table,
        :paragraphs
      ] do
    test "#{input} take linear work in parse/2" do
      work = work(input(unquote(input), @size))
      doubled = work(input(unquote(input), 2 * @size))

      assert doubled / work < @max_growth, "#{unquote(input)}: #{work} reductions at #{@size}, #{doubled} at #{2 * @size}"
    end
  end

  test "paragraphs in formatting elements of distinct attributes take work in proportion to the tree parse/2 builds" do
    input = fn n -> Enum.map_join(1..n, &"<b class=#{&1}><p>") end
    work = work(input.(100))
    doubled = work(input.(200))

    assert doubled / work < @max_square_growth, "#{work} reductions at 100, #{doubled} at 200"
  end

  defp work(html) do
    task =
      Task.async(fn ->
        {:reductions, before} = Process.info(self(), :reductions)
        Html.parse(html, context: "div")
        {:reductions, after_} = Process.info(self(), :reductions)
        after_ - before
      end)

    Task.await(task, 60_000)
  end

  defp input(:nested_block_quotes, n), do: String.duplicate("<blockquote>\n", n) <> "<p>x</p>" <> String.duplicate("</blockquote>\n", n)
  defp input(:nested_divs, n), do: String.duplicate("<div>", n)
  defp input(:nested_divs_in_an_object, n), do: "<p><object>" <> String.duplicate("<div>", n)
  defp input(:nested_divs_and_end_tags_of_no_open_element, n), do: String.duplicate("<div>", n) <> String.duplicate("</blockquote>", n)
  defp input(:nested_lists, n), do: String.duplicate("<ul><li>", n)
  defp input(:nested_table_cells, n), do: String.duplicate("<table><tr><td>", n)
  defp input(:nested_formatting, n), do: String.duplicate("<b>", n)
  defp input(:links_without_end_tags, n), do: String.duplicate("<a href=x>y", n)
  defp input(:misnested_formatting, n), do: String.duplicate("<b><i></b></i>", n)
  defp input(:misnested_formatting_in_nested_divs, n), do: String.duplicate("<div>", n) <> String.duplicate("<b><p></b>", n)
  defp input(:formatting_with_distinct_attributes, n), do: Enum.map_join(1..n, &"<b a=#{&1}>")

  defp input(:links_after_formatting_with_distinct_attributes, n),
    do: input(:formatting_with_distinct_attributes, n) <> String.duplicate("<a href=x>y", n)

  defp input(:closed_formatting_after_formatting_with_distinct_attributes, n),
    do: input(:formatting_with_distinct_attributes, n) <> String.duplicate("<i>x</i>", n)

  defp input(:attributes_of_one_tag, n), do: "<p " <> Enum.map_join(1..n, " ", &"a#{&1}=1") <> ">"
  defp input(:elements_of_distinct_names, n), do: Enum.map_join(1..n, &"<t#{&1}>")
  defp input(:text_in_a_table, n), do: "<table>" <> String.duplicate("x<tr>", n)
  defp input(:paragraphs, n), do: String.duplicate("<p>x</p>", n)
end
