defmodule MDExPure.Test.Html5lib do
  @moduledoc """
  The tree-construction tests of html5lib-tests for `MDExPure.Sanitizer.Html`, the HTML parser the sanitizer parses with.

  `test/fixtures/html5lib/tree-construction` holds the `.dat` files. A case has the HTML in `#data`, one line per parse
  error in `#errors` and the tree in `#document`. `#document-fragment` names the context element of a fragment, and
  `#script-on` or `#script-off` the one scripting mode the case runs in.

  `test/fixtures/html5lib/corrections` holds, under the name of a fixture file, the cases whose expectation differs from
  the WHATWG text, as pure_html corrects them. A correction is found by its `#data`, keeps what html5lib-tests lists in
  `#upstream-errors` and `#upstream-document`, and gives the `#errors` and `#document` of the text. `cases/1` raises when
  a correction matches no case or when html5lib-tests no longer lists what the correction kept.
  """

  alias MDExPure.Sanitizer.Html

  @dir Path.expand("../fixtures/html5lib/tree-construction", __DIR__)
  @corrections_dir Path.expand("../fixtures/html5lib/corrections", __DIR__)

  @type test_case :: %{
          data: String.t(),
          errors: [String.t()],
          document: String.t() | nil,
          document_fragment: String.t() | nil,
          upstream_errors: [String.t()] | nil,
          upstream_document: String.t() | nil,
          script_off: boolean(),
          script_on: boolean()
        }
  @typep section :: String.t() | [String.t()]

  @spec files() :: [Path.t()]
  def files, do: @dir |> Path.join("*.dat") |> Path.wildcard() |> Enum.sort()

  @spec name(Path.t()) :: String.t()
  def name(path), do: Path.basename(path, ".dat")

  @spec cases(Path.t()) :: [test_case()]
  def cases(path) do
    corrections = Path.join(@corrections_dir, Path.basename(path))
    tests = read(path)
    if File.exists?(corrections), do: corrections |> read() |> Enum.reduce(tests, &correct(&2, &1, corrections)), else: tests
  end

  @doc "One report for each case of the fixture file that fails in the scripting mode."
  @spec failures(Path.t(), boolean()) :: [String.t()]
  def failures(path, scripting) do
    for {test, index} <- path |> cases() |> Enum.with_index(),
        runs?(test, scripting),
        {document, errors} = Html.parse_with_errors(test.data, options(test, scripting)),
        tree = document |> tree() |> String.trim_trailing("\n"),
        expected = String.trim_trailing(test.document, "\n"),
        tree != expected or errors != length(test.errors) do
      """
      #{name(path)}:#{index} scripting #{scripting}
      #data
      #{test.data}
      #expected
      #{expected}
      #actual
      #{tree}
      #errors expected #{length(test.errors)} got #{errors}
      """
    end
  end

  @doc "The tree of `nodes` as html5lib-tests writes a `#document`."
  @spec tree([Html.html_node()]) :: String.t()
  def tree(nodes), do: Enum.map_join(nodes, &node(&1, 0))

  @spec read(Path.t()) :: [test_case()]
  defp read(path) do
    for text <- path |> File.read!() |> String.split(~r/\n\n(?=#data\n)/), text = String.trim(text), text != "" do
      sections = sections(text)

      %{
        data: Map.get(sections, "data", ""),
        errors: Map.get(sections, "errors", []),
        document: sections["document"],
        document_fragment: sections["document-fragment"],
        upstream_errors: sections["upstream-errors"],
        upstream_document: sections["upstream-document"],
        script_off: is_map_key(sections, "script-off"),
        script_on: is_map_key(sections, "script-on")
      }
    end
  end

  @spec sections(String.t()) :: %{optional(String.t()) => section()}
  defp sections(text) do
    for part <- Regex.split(~r/^#/m, text, trim: true), into: %{} do
      case String.split(part, "\n", parts: 2) do
        [keyword] -> {keyword, ""}
        [keyword, content] -> {keyword, section(keyword, content)}
      end
    end
  end

  @spec section(String.t(), String.t()) :: section()
  defp section(keyword, content) when keyword in ["errors", "new-errors", "upstream-errors"], do: String.split(content, "\n", trim: true)
  defp section("spec", content), do: String.trim(content)
  defp section("data", content), do: String.replace_suffix(content, "\n", "")
  defp section(_keyword, content), do: String.trim_trailing(content, "\n")

  @spec correct([test_case()], test_case(), Path.t()) :: [test_case()]
  defp correct(tests, correction, source) do
    case for {test, index} <- Enum.with_index(tests), test.data == correction.data, do: {test, index} do
      [{test, index}] ->
        if test.errors != correction.upstream_errors or (correction.upstream_document != nil and test.document != correction.upstream_document) do
          raise "#{source}: html5lib-tests no longer lists what the correction for #data #{inspect(test.data)} kept"
        end

        List.replace_at(tests, index, %{test | errors: correction.errors, document: correction.document || test.document})

      matches ->
        raise "#{source}: #data #{inspect(correction.data)} matches #{length(matches)} cases"
    end
  end

  @spec runs?(test_case(), boolean()) :: boolean()
  defp runs?(%{script_off: true}, scripting), do: not scripting
  defp runs?(%{script_on: true}, scripting), do: scripting
  defp runs?(_test, _scripting), do: true

  @spec options(test_case(), boolean()) :: [Html.parse_option()]
  defp options(%{document_fragment: nil}, scripting), do: [scripting: scripting]
  defp options(%{document_fragment: context}, scripting), do: [scripting: scripting, context: context]

  @spec node(Html.html_node(), non_neg_integer()) :: String.t()
  defp node(text, depth) when is_binary(text), do: ~s(#{indent(depth)}"#{text}"\n)

  defp node({:doctype, name, public_id, system_id}, _depth) when public_id in ["", nil] and system_id in ["", nil],
    do: "| <!DOCTYPE #{name}>\n"

  defp node({:doctype, name, public_id, system_id}, _depth), do: ~s(| <!DOCTYPE #{name} "#{public_id}" "#{system_id}">\n)
  defp node({:comment, text}, depth), do: "#{indent(depth)}<!-- #{text} -->\n"
  defp node({:pi, target, data}, depth), do: "#{indent(depth)}<?#{target} #{data}>\n"
  defp node({:content, children}, depth), do: "#{indent(depth)}content\n" <> Enum.map_join(children, &node(&1, depth + 1))
  defp node({{namespace, tag}, attributes, children}, depth), do: element("#{namespace} #{tag}", attributes, children, depth)
  defp node({tag, attributes, children}, depth), do: element(tag, attributes, children, depth)

  @spec element(String.t(), [Html.attr()], [Html.html_node()], non_neg_integer()) :: String.t()
  defp element(tag, attributes, children, depth) do
    attributes = attributes |> Enum.map(fn {name, value} -> {attribute_name(name), value} end) |> Enum.sort_by(&elem(&1, 0))

    "#{indent(depth)}<#{tag}>\n" <>
      Enum.map_join(attributes, fn {name, value} -> ~s(#{indent(depth + 1)}#{name}="#{value}"\n) end) <>
      Enum.map_join(children, &node(&1, depth + 1))
  end

  @spec attribute_name(Html.attr_name()) :: String.t()
  defp attribute_name({namespace, local}), do: "#{namespace} #{local}"
  defp attribute_name(name), do: name

  @spec indent(non_neg_integer()) :: String.t()
  defp indent(depth), do: "| " <> String.duplicate("  ", depth)
end
