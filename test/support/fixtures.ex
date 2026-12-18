defmodule MDExPure.Test.Fixtures do
  @moduledoc false

  # Reads the example files vendored from comrak (see test/fixtures/README.md)
  # and turns the comrak CLI flags they run with into mdex_pure options.

  import ExUnit.Assertions

  @root Path.expand("../fixtures", __DIR__)
  @fence String.duplicate("`", 32)

  # comrak's script/cibuild runs each of these through its CLI. cmark-gfm's
  # test/cmark.py adds `--unsafe`, cibuild adds `--relaxed-autolinks` to every
  # run and the flags below to one file each.
  @spec_flags "--unsafe --relaxed-autolinks"
  @spec_files [
    {"commonmark/spec.txt", ""},
    {"gfm/spec.txt", "--gfm-quirks"},
    {"gfm/smart_punct.txt", "--smart"},
    {"gfm/extensions.txt", "-e table -e strikethrough -e autolink -e footnotes -e tasklist"},
    {"gfm/regression.txt", ""}
  ]

  @switches %{
    "--smart" => {:parse, :smart},
    "--relaxed-tasklist-character" => {:parse, :relaxed_tasklist_matching},
    "--tasklist-in-table" => {:parse, :tasklist_in_table},
    "--relaxed-autolinks" => {:parse, :relaxed_autolinks},
    "--ignore-setext" => {:parse, :ignore_setext},
    "--leave-link-reference-definitions" => {:parse, :leave_link_reference_definitions},
    "--sourcepos-chars" => {:parse, :sourcepos_chars},
    "--hardbreaks" => {:render, :hardbreaks},
    "--github-pre-lang" => {:render, :github_pre_lang},
    "--full-info-string" => {:render, :full_info_string},
    "--unsafe" => {:render, :unsafe},
    "--escape" => {:render, :escape},
    "--sourcepos" => {:render, :sourcepos},
    "--attributes" => {:render, :attributes},
    "--experimental-minimize-commonmark" => {:render, :experimental_minimize_commonmark},
    "--compact" => {:render, :compact_html},
    "--escaped-char-spans" => {:render, :escaped_char_spans},
    "--ignore-empty-links" => {:render, :ignore_empty_links},
    "--gfm-quirks" => {:render, :gfm_quirks},
    "--tasklist-classes" => {:render, :tasklist_classes},
    "--grid-table-widths" => {:render, :grid_table_widths},
    "--gemoji" => {:extension, :shortcodes},
    "--header-id-prefix-in-href" => {:extension, :header_id_prefix_in_href}
  }

  @valued %{
    "--default-info-string" => {:parse, :default_info_string, :string},
    "--width" => {:render, :width, :integer},
    "--list-style" => {:render, :list_style, :atom},
    "--alert-style" => {:render, :alert_style, :atom},
    "--grid-table-width-unit" => {:render, :grid_table_width_unit, :atom},
    "--header-id-prefix" => {:extension, :header_id_prefix, :string},
    "--front-matter-delimiter" => {:extension, :front_matter_delimiter, :string}
  }

  # What `--gfm` turns on in `OptionArgs::to_options` (comrak's src/cli.rs).
  @gfm [
    {:extension, :strikethrough, true},
    {:extension, :table, true},
    {:extension, :autolink, true},
    {:extension, :tasklist, true},
    {:render, :github_pre_lang, true},
    {:render, :gfm_quirks, true}
  ]

  # Examples that mdex_native renders differently from comrak's CLI on purpose.
  # mdex_pure has to match mdex_native on them, because MDEx users see its output.
  @reference_differences %{
    # `unsafe: true` renders link and image attributes without `attributes: true`
    # (see `:attributes` in `MDEx.Document`); comrak needs both.
    "docs/options/attributes.md" => [1]
  }

  @doc """
  The comrak release the fixtures were copied from, such as `"1.4.0"`.
  """
  def comrak_version do
    "v" <> version = @root |> Path.join("comrak/VERSION") |> File.read!() |> String.trim()
    version
  end

  @doc """
  The fixture files, as paths under test/fixtures/comrak.
  """
  def files do
    docs =
      for path <- @root |> Path.join("comrak/docs/*/*.md") |> Path.wildcard() |> Enum.sort(), do: Path.relative_to(path, Path.join(@root, "comrak"))

    Enum.map(@spec_files, &elem(&1, 0)) ++ docs
  end

  @doc """
  Every example comrak runs, in file order. `:flags` holds comrak CLI flags.
  """
  def examples, do: Enum.flat_map(files(), &examples/1)

  @doc """
  The examples of one fixture file.
  """
  def examples(file) do
    examples =
      case List.keyfind(@spec_files, file, 0) do
        {^file, flags} ->
          for example <- read(file) do
            extensions = example.flags |> String.split() |> Enum.map_join(" ", &"-e #{&1}")
            %{example | flags: String.trim("#{@spec_flags} #{flags} #{extensions}"), disabled: example.flags == "disabled"}
          end

        nil ->
          for example <- read(file), do: %{example | newline: true}
      end

    Enum.map(examples, &%{&1 | expect: expect(&1)})
  end

  # Where the HTML mdex_pure must produce comes from: the example itself
  # (`:file`), or mdex_native (`:reference`) when the example cannot say.
  defp expect(example) do
    cond do
      # cmark-gfm's spec_tests.py accepts any output for these.
      String.trim(example.html) == "<IGNORE>" -> :reference
      # comrak's www crate renders the docs examples with a syntect plugin.
      String.contains?(example.html, ~s(<pre class="syntax-highlighting)) -> :reference
      example.number in Map.get(@reference_differences, example.file, []) -> :reference
      true -> :file
    end
  end

  @doc """
  The HTML mdex_pure must render for an example.
  """
  def expected_html(%{expect: :file} = example, _options), do: example.html
  def expected_html(%{expect: :reference} = example, options), do: html(example, reference_html(example, options))

  def reference_html(example, options) do
    {:ok, html} = MDExPure.Test.Reference.to_html(example.markdown, options)
    html
  end

  @doc """
  Turns `MDExNative.Comrak` structs into the `MDEx` structs of the same name, and the root into `MDExPure.Document`.
  """
  def to_pure(%module{} = node) do
    ["MDExNative", "Comrak", name] = Module.split(module)
    target = if name == "Document", do: MDExPure.Document, else: Module.concat(MDEx, name)
    struct!(target, Map.new(Map.from_struct(node), fn {key, value} -> {key, to_pure(value)} end))
  end

  def to_pure(nodes) when is_list(nodes), do: Enum.map(nodes, &to_pure/1)
  def to_pure(value), do: value

  @doc """
  Runs `fun` on every example of `file` that comrak runs. `fun` receives the
  example and its options and returns `{actual, expected}`.

  Fails when an example differs from what is expected, and when an example
  listed under `kind` in `test/fixtures/known_failures.exs` does not differ any more.
  """
  def check(file, kind, known_failures, fun) do
    results =
      for {example, actual, expected} <- results(file, fun) do
        {example, known_failure?(known_failures, kind, example), actual, expected}
      end

    fixed = for {example, true, same, same} <- results, do: example.number
    failed = for {example, false, actual, expected} <- results, actual != expected, do: {example, actual, expected}

    if fixed != [] do
      flunk("#{file}: examples #{inspect(fixed, limit: :infinity)} pass now: remove them from #{inspect(kind)} in test/fixtures/known_failures.exs")
    end

    with [{example, actual, expected} | _] <- failed do
      numbers = for {example, _actual, _expected} <- failed, do: example.number

      flunk("""
      #{file}: examples #{inspect(numbers, limit: :infinity)} fail. The first is #{example.id}, at line #{example.line}:

      flags:    #{example.flags}
      markdown: #{inspect(example.markdown)}
      expected: #{inspect(expected, limit: :infinity, printable_limit: :infinity)}
      actual:   #{inspect(actual, limit: :infinity, printable_limit: :infinity)}
      """)
    end
  end

  @doc """
  `{example, actual, expected}` for every example of `file` that comrak runs.
  An example that raises has the exception as its actual value.
  """
  def results(file, fun) do
    for example <- examples(file), not example.disabled do
      {actual, expected} =
        try do
          fun.(example, options(example.flags))
        rescue
          exception -> {{:raised, Exception.format(:error, exception, __STACKTRACE__)}, :no_exception}
        end

      {example, actual, expected}
    end
  end

  @doc """
  mdex_pure's HTML for an example and the HTML it must be, for `check/4`.
  """
  def html_result(example, options) do
    actual = with {:ok, html} <- MDExPure.to_html(example.markdown, options), do: html
    {actual, MDExPure.Test.Reference.trim_line_ending(expected_html(example, options))}
  end

  @doc """
  mdex_pure's document for an example and mdex_native's, for `check/4`.
  """
  def ast_result(example, options) do
    {:ok, reference} = MDExPure.Test.Reference.parse_document(example.markdown, options)
    actual = with {:ok, document} <- MDExPure.parse_document(example.markdown, options), do: document
    {actual, reference}
  end

  @doc """
  The HTML to compare with an example's `:html`.

  comrak's www/src/lib.rs ends the rendered docs examples with a line break
  when they lack one; its spec runs compare the output as it is.
  """
  def html(%{newline: true}, html) when html != "", do: if(String.ends_with?(html, "\n"), do: html, else: html <> "\n")
  def html(_example, html), do: html

  @doc """
  Whether `test/fixtures/known_failures.exs` lists the example under `kind`.
  """
  def known_failure?(known_failures, kind, example) do
    known_failures
    |> Map.fetch!(kind)
    |> Map.get(example.file, [])
    |> Enum.any?(fn
      %Range{} = range -> example.number in range
      number -> example.number == number
    end)
  end

  def known_failures do
    {known_failures, _binding} = @root |> Path.join("known_failures.exs") |> Code.eval_file()
    known_failures
  end

  @doc """
  Options for comrak CLI flags, as `[extension: _, parse: _, render: _]`.
  """
  def options(flags) do
    # Not `OptionParser.split/1`, which drops the empty argument in `--header-id-prefix ""`.
    ~r/"([^"]*)"|\S+/
    |> Regex.scan(flags)
    |> Enum.map(&List.last/1)
    |> settings()
    |> Enum.group_by(&elem(&1, 0), fn {_group, key, value} -> {key, value} end)
    |> Map.to_list()
  end

  defp settings([]), do: []
  defp settings(["--gfm" | rest]), do: @gfm ++ settings(rest)

  defp settings([flag, names | rest]) when flag in ["-e", "--extension"] do
    for(name <- String.split(names, ","), do: {:extension, atom(name), true}) ++ settings(rest)
  end

  defp settings([flag | rest]) when is_map_key(@switches, flag) do
    {group, key} = Map.fetch!(@switches, flag)
    [{group, key, true} | settings(rest)]
  end

  defp settings([flag, value | rest]) when is_map_key(@valued, flag) do
    {group, key, type} = Map.fetch!(@valued, flag)
    [{group, key, cast(type, value)} | settings(rest)]
  end

  defp settings([flag | _rest]), do: raise(ArgumentError, "no option is known for the comrak flag #{inspect(flag)}")

  defp cast(:string, value), do: value
  defp cast(:integer, value), do: String.to_integer(value)
  defp cast(:atom, value), do: atom(value)

  defp atom(name), do: name |> String.replace("-", "_") |> String.to_atom()

  # The line rules of cmark-gfm's test/spec_tests.py: a line of 32 backticks
  # followed by " example" opens an example, "." ends its Markdown, and a line
  # of 32 backticks closes it. "→" stands for a tab.
  defp read(file) do
    {examples, :text} =
      @root
      |> Path.join("comrak")
      |> Path.join(file)
      |> File.read!()
      # Not `File.stream!/1`, which reads "\r\n" as "\n": gfm/regression.txt has an example with "\r\r\n".
      |> String.split("\n")
      |> Enum.map(&(&1 <> "\n"))
      |> Stream.with_index(1)
      |> Enum.reduce({[], :text}, fn {line, line_number}, {examples, state} ->
        case {state, String.trim(line)} do
          {:text, @fence <> " example" <> flags} ->
            {examples, {:markdown, %{line: line_number, flags: String.trim(flags), markdown: [], html: []}}}

          {{:markdown, example}, "."} ->
            {examples, {:html, example}}

          {{_part, example}, @fence} ->
            {[example(file, length(examples) + 1, example) | examples], :text}

          {{:markdown, example}, _line} ->
            {examples, {:markdown, %{example | markdown: [line | example.markdown]}}}

          {{:html, example}, _line} ->
            {examples, {:html, %{example | html: [line | example.html]}}}

          {:text, _line} ->
            {examples, :text}
        end
      end)

    Enum.reverse(examples)
  end

  defp example(file, number, example) do
    %{
      id: "#{file}:#{number}",
      file: file,
      number: number,
      line: example.line,
      flags: example.flags,
      markdown: text(example.markdown),
      html: text(example.html),
      disabled: false,
      newline: false,
      expect: :file
    }
  end

  defp text(lines), do: lines |> Enum.reverse() |> IO.iodata_to_binary() |> String.replace("→", "\t")
end
