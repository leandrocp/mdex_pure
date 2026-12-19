defmodule MDExPureTest do
  use ExUnit.Case, async: true

  @markdown "- [x] Write\n- [ ] Review"
  @options [extension: [tasklist: true]]
  @document MDExPure.parse_document!(@markdown, @options)
  @invalid_document %{nodes: [%MDEx.Text{literal: nil}]}

  test "the README examples return what the README shows" do
    assert MDExPure.to_html!("# Hello") == "<h1>Hello</h1>"
    assert MDExPure.to_html!("Hello ~~world~~", extension: [strikethrough: true]) == "<p>Hello <del>world</del></p>"

    options = MDExPure.Options.validate!(extension: [table: true])
    assert MDExPure.to_html!("| a |\n|---|\n| b |", options) =~ "<table>"
  end

  test "render functions drop only the trailing line endings" do
    greentext = [extension: [greentext: true]]
    assert MDExPure.to_markdown!(MDExPure.parse_document!("> \n", greentext), greentext) == "> "

    assert MDExPure.to_html!("") == ""
    assert MDExPure.to_markdown!(MDExPure.parse_document!("")) == ""

    document = MDExPure.parse_document!("a\r\n\r\n")

    for result <- [
          MDExPure.to_html!("a\r\n\r\n"),
          MDExPure.to_xml!("a\r\n\r\n"),
          MDExPure.to_html!(document),
          MDExPure.to_xml!(document),
          MDExPure.to_markdown!(document)
        ] do
      refute String.ends_with?(result, ["\r", "\n"])
    end
  end

  test "each bang function returns the value of its non-bang function" do
    assert %MDExPure.Options{extension: %{tasklist: true}} = MDExPure.validate_options!(@options)
    assert MDExPure.validate_options!(@options) == elem(MDExPure.validate_options(@options), 1)

    assert %{nodes: [%MDEx.List{nodes: [%MDEx.TaskItem{checked: true}, %MDEx.TaskItem{checked: false}]}]} = @document

    assert MDExPure.to_html!(@markdown, @options) ==
             "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> Write</li>\n<li><input type=\"checkbox\" disabled=\"\" /> Review</li>\n</ul>"

    assert MDExPure.to_html!(@document, @options) == MDExPure.to_html!(@markdown, @options)
    assert MDExPure.to_markdown!(@document, @options) == "- [x] Write\n- [ ] Review"
    assert MDExPure.to_xml!(@markdown, @options) == elem(MDExPure.to_xml(@markdown, @options), 1)
    assert MDExPure.to_xml!(@document, @options) == MDExPure.to_xml!(@markdown, @options)
    assert MDExPure.to_xml!(@markdown, @options) =~ ~s(<taskitem completed="true">)
  end

  test "each bang function raises the error of its non-bang function" do
    unknown = [unknown: true]
    sanitize = [sanitize: :clean]
    invalid_utf8 = <<97, 255>>

    cases = [
      {&MDExPure.validate_options!/1, [unknown], NimbleOptions.ValidationError},
      {&MDExPure.parse_document!/2, [@markdown, unknown], NimbleOptions.ValidationError},
      {&MDExPure.parse_document!/2, [invalid_utf8, []], MDEx.InvalidInputError},
      {&MDExPure.to_html!/2, [invalid_utf8, []], MDEx.InvalidInputError},
      {&MDExPure.to_html!/2, [@markdown, sanitize], MDEx.UnsupportedOptionError},
      {&MDExPure.to_xml!/2, [invalid_utf8, []], MDEx.InvalidInputError},
      {&MDExPure.to_html!/2, [@invalid_document, []], MDEx.DecodeError},
      {&MDExPure.to_html!/2, [@document, sanitize], MDEx.UnsupportedOptionError},
      {&MDExPure.to_xml!/2, [@invalid_document, []], MDEx.DecodeError},
      {&MDExPure.to_markdown!/2, [@invalid_document, []], MDEx.DecodeError}
    ]

    for {fun, args, exception} <- cases do
      assert_raise exception, fn -> apply(fun, args) end
    end
  end

  test "renders a node or a non-empty list of nodes as a document that holds them" do
    heading = %MDEx.Heading{level: 1, nodes: [%MDEx.Text{literal: "Hi"}]}
    paragraph = %MDEx.Paragraph{nodes: [%MDEx.Text{literal: "text"}]}

    for source <- [heading, [heading, paragraph], %MDEx.Text{literal: "a"}],
        fun <- [:to_html, :to_xml, :to_markdown],
        options <- [[], [render: [sourcepos: true]]] do
      document = %{nodes: List.wrap(source), sourcepos: %MDEx.Sourcepos{}}
      assert apply(MDExPure, fun, [source, options]) == apply(MDExPure, fun, [document, options])
    end

    assert MDExPure.to_html(heading) == {:ok, "<h1>Hi</h1>"}

    for fun <- [:to_html, :to_xml, :to_markdown] do
      for source <- [[], %URI{}] do
        assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: ^source}} = apply(MDExPure, fun, [source, []])
      end

      assert {:error, %MDEx.DecodeError{}} = apply(MDExPure, fun, [%{a: 1}, []])
    end
  end

  test "returns invalid options and a source of the wrong type as errors, which the bang functions raise" do
    calls = [
      {:parse_document, [@document, []], {:invalid_type, @document}},
      {:to_html, [123, []], {:invalid_type, 123}},
      {:to_xml, [nil, []], {:invalid_type, nil}},
      {:to_markdown, [@markdown, []], {:invalid_type, @markdown}},
      {:parse_document, [@markdown, [extension: [nope: true]]], :options},
      {:to_html, [@markdown, :x], :options},
      {:to_xml, [123, [render: [unsafe: 1]]], :options},
      {:to_markdown, [@document, [nope: true]], :options}
    ]

    for {fun, args, expected} <- calls do
      result = apply(MDExPure, fun, args)

      case expected do
        {:invalid_type, found} -> assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: ^found}} = result
        :options -> assert {:error, %NimbleOptions.ValidationError{}} = result
      end

      {:error, exception} = result
      assert_raise exception.__struct__, Exception.message(exception), fn -> apply(MDExPure, :"#{fun}!", args) end
    end
  end

  describe "hand-built documents" do
    test "return DecodeError for a node outside the parent its format needs" do
      text = %MDEx.Text{literal: "x"}
      cell = %MDEx.TableCell{nodes: [text]}
      grid_cell = %MDEx.GridTableCell{nodes: [%MDEx.Paragraph{nodes: [text]}]}
      term = %MDEx.DescriptionTerm{nodes: [%MDEx.Paragraph{nodes: [text]}]}
      heading = %MDEx.Heading{level: 1, nodes: [text]}

      calls = [
        {:to_html, cell},
        {:to_html, %MDEx.TableRow{nodes: [cell]}},
        {:to_html, grid_cell},
        {:to_html, %MDEx.GridTable{nodes: [%MDEx.Paragraph{nodes: [grid_cell]}]}},
        {:to_xml, cell},
        {:to_markdown, %MDEx.ListItem{nodes: [%MDEx.Paragraph{nodes: [text]}]}},
        {:to_markdown, %MDEx.DescriptionDetails{nodes: [%MDEx.Paragraph{nodes: [text]}]}},
        {:to_markdown, %MDEx.DescriptionItem{nodes: [term]}},
        {:to_html, [heading | :x]},
        {:to_xml, %{nodes: [%MDEx.Paragraph{nodes: [text | :x]}], sourcepos: %MDEx.Sourcepos{}}},
        {:to_markdown, [heading | :x]}
      ]

      for {fun, source} <- calls do
        assert {:error, %MDEx.DecodeError{}} = apply(MDExPure, fun, [source, []]),
               "#{fun} #{inspect(source)}"
      end
    end

    test "render a node the formatter does not descend into" do
      item = %MDEx.ListItem{nodes: [%MDEx.Paragraph{nodes: [%MDEx.Text{literal: "i"}]}]}
      cell = %MDEx.TableCell{nodes: [%MDEx.Text{literal: "a"}]}

      calls = [
        {:to_markdown, %MDEx.Paragraph{nodes: [%MDEx.Escaped{nodes: [item]}]}, [], "i"},
        {:to_markdown, %MDEx.Paragraph{nodes: [%MDEx.WikiLink{url: "u", nodes: [item]}]}, [extension: [wikilinks_title_after_pipe: true]], "[[u|i]]"},
        {:to_html, %MDEx.Paragraph{nodes: [%MDEx.Image{url: "u", nodes: [cell]}]}, [], "<p><img src=\"u\" alt=\"a\" /></p>"}
      ]

      for {fun, source, options, expected} <- calls do
        assert apply(MDExPure, fun, [source, options]) == {:ok, expected}
      end
    end

    test "render a table with missing alignments or grid columns" do
      cell = fn s -> %MDEx.TableCell{nodes: [%MDEx.Text{literal: s}]} end

      rows = [
        %MDEx.TableRow{header: true, nodes: [cell.("a"), cell.("b")]},
        %MDEx.TableRow{nodes: [cell.("c"), cell.("d")]}
      ]

      grid_cell = fn s, column ->
        %MDEx.GridTableCell{column: column, nodes: [%MDEx.Paragraph{nodes: [%MDEx.Text{literal: s}]}]}
      end

      grid = fn columns, cells -> %MDEx.GridTable{columns: columns, nodes: [%MDEx.GridTableRow{nodes: cells}]} end
      no_columns = grid.([], [grid_cell.("a", 0)])
      short_columns = grid.([%MDEx.GridTableColumn{}], [grid_cell.("a", 0), grid_cell.("b", 1)])
      widths = [render: [grid_table_widths: true]]

      xml = fn align ->
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document xmlns=\"http://commonmark.org/xml/1.0\">\n  <table>\n    <table_header>\n      <table_cell#{align}>\n        <text xml:space=\"preserve\">a</text>\n      </table_cell>\n      <table_cell>\n        <text xml:space=\"preserve\">b</text>\n      </table_cell>\n    </table_header>\n    <table_row>\n      <table_cell>\n        <text xml:space=\"preserve\">c</text>\n      </table_cell>\n      <table_cell>\n        <text xml:space=\"preserve\">d</text>\n      </table_cell>\n    </table_row>\n  </table>\n</document>"
      end

      calls = [
        {:to_html, %MDEx.Table{nodes: rows}, [],
         "<table>\n<thead>\n<tr>\n<th>a</th>\n<th>b</th>\n</tr>\n</thead>\n<tbody>\n<tr>\n<td>c</td>\n<td>d</td>\n</tr>\n</tbody>\n</table>"},
        {:to_html, %MDEx.Table{alignments: [:center], num_columns: 1, nodes: rows}, [],
         "<table>\n<thead>\n<tr>\n<th align=\"center\">a</th>\n<th>b</th>\n</tr>\n</thead>\n<tbody>\n<tr>\n<td align=\"center\">c</td>\n<td>d</td>\n</tr>\n</tbody>\n</table>"},
        {:to_html, %MDEx.Table{alignments: [:left, :right, :center], num_columns: 3, nodes: rows}, [],
         "<table>\n<thead>\n<tr>\n<th align=\"left\">a</th>\n<th align=\"right\">b</th>\n</tr>\n</thead>\n<tbody>\n<tr>\n<td align=\"left\">c</td>\n<td align=\"right\">d</td>\n</tr>\n</tbody>\n</table>"},
        {:to_xml, %MDEx.Table{nodes: rows}, [], xml.("")},
        {:to_xml, %MDEx.Table{alignments: [:center], num_columns: 1, nodes: rows}, [], xml.(" align=\"center\"")},
        {:to_html, no_columns, [], "<table>\n<tbody>\n<tr>\n<td>a</td>\n</tr>\n</tbody>\n</table>"},
        {:to_html, short_columns, [], "<table>\n<tbody>\n<tr>\n<td>a</td>\n<td>b</td>\n</tr>\n</tbody>\n</table>"},
        {:to_html, no_columns, widths, "<table>\n<colgroup>\n</colgroup>\n<tbody>\n<tr>\n<td>a</td>\n</tr>\n</tbody>\n</table>"},
        {:to_html, short_columns, widths,
         "<table>\n<colgroup>\n<col style=\"width:NaN%\" />\n</colgroup>\n<tbody>\n<tr>\n<td>a</td>\n<td>b</td>\n</tr>\n</tbody>\n</table>"},
        {:to_html, grid.([%MDEx.GridTableColumn{alignment: :center}], [grid_cell.("a", 0), grid_cell.("b", 5_000_000_000)]), [],
         "<table>\n<tbody>\n<tr>\n<td align=\"center\">a</td>\n<td>b</td>\n</tr>\n</tbody>\n</table>"}
      ]

      for {fun, source, options, expected} <- calls do
        assert apply(MDExPure, fun, [source, options]) == {:ok, expected}
      end
    end

    test "write a hand-built paragraph without p tags where its grandparent is a tight list" do
      paragraph = %MDEx.Paragraph{nodes: [%MDEx.Text{literal: "x"}]}

      calls = [
        {%MDEx.List{nodes: [%MDEx.BlockQuote{nodes: [paragraph]}]}, "<ul>\n<blockquote>\nx\n</blockquote>\n</ul>"},
        {%MDEx.DescriptionTerm{nodes: [%MDEx.ListItem{nodes: [paragraph]}]}, "<dt>\n<li>\n<p>x</p>\n</li>\n</dt>"},
        {%MDEx.List{nodes: [%MDEx.CodeBlock{nodes: [paragraph]}]}, "<ul>\n<pre><code></code></pre>\nx</ul>"},
        {%MDEx.DescriptionTerm{nodes: [%MDEx.CodeBlock{nodes: [paragraph]}]}, "<dt>\n<pre><code></code></pre>\n<p>x</p>\n</dt>"}
      ]

      for {source, expected} <- calls do
        assert MDExPure.to_html(source) == {:ok, expected}
      end
    end

    test "return DecodeError in Markdown for a grid table its cells do not fit" do
      cell = fn column, colspan, rowspan ->
        %MDEx.GridTableCell{column: column, colspan: colspan, rowspan: rowspan, nodes: [%MDEx.Paragraph{nodes: [%MDEx.Text{literal: "x"}]}]}
      end

      grid = fn alignments, rows ->
        %MDEx.GridTable{
          columns: Enum.map(alignments, &%MDEx.GridTableColumn{alignment: &1}),
          nodes: Enum.map(rows, fn {section, cells} -> %MDEx.GridTableRow{section: section, nodes: cells} end)
        }
      end

      options = [extension: [grid_table: true]]

      invalid = [
        grid.([:none, :none], [{:body, [cell.(1, 0, 1)]}]),
        grid.([:none], [{:body, [cell.(0, 1, 0)]}]),
        grid.([:none, :none], [{:body, [cell.(1, 2, 1)]}]),
        grid.([:none], [{:body, [cell.(0, 1, 2)]}]),
        grid.([], [{:body, [cell.(0, 1, 1)]}]),
        grid.([:none, :left], [{:body, [cell.(0, 1, 1)]}]),
        grid.([:none, :left], [{:head, [cell.(0, 1, 1)]}, {:body, [cell.(0, 1, 1)]}]),
        grid.([:none, :right], [{:body, [cell.(0, 1, 1)]}, {:foot, [cell.(0, 1, 1)]}]),
        grid.([:none, :center], [{:head, [cell.(0, 1, 2)]}, {:head, []}, {:body, [cell.(0, 1, 1)]}])
      ]

      for source <- invalid do
        assert {:error, %MDEx.DecodeError{}} = MDExPure.to_markdown(source, options), inspect(source)
        assert {:ok, _html} = MDExPure.to_html(source, options)
      end

      assert MDExPure.to_markdown(grid.([:left, :none], [{:body, [cell.(0, 2, 1)]}]), options) == {:ok, "+:----+\n| x   |\n+-----+"}

      assert MDExPure.to_markdown(grid.([:none, :left], [{:head, [cell.(0, 1, 1)]}, {:body, [cell.(0, 2, 1)]}]), options) ==
               {:ok, "+--+    \n| x|    \n+==+:==+\n| x    |\n+------+"}

      assert MDExPure.to_markdown(grid.([:none, :left], [{:head, [cell.(0, 2, 1)]}, {:body, [cell.(0, 1, 1)]}]), options) ==
               {:ok, "+------+\n| x    |\n+==+:==+\n| x|    \n+--+    "}
    end
  end
end
