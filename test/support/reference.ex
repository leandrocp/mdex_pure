defmodule MDExPure.Test.Reference do
  @moduledoc """
  What `MDExNative.Comrak` 0.3.8, built on comrak 1.4.0, returns for the calls the tests make.

  `mix test` reads the results recorded in `test/fixtures/reference.etf`. `mise run reference` runs the same
  tests, with `--include exhaustive`, in `reference/`, a Mix project that has mdex_native, and writes the file
  again with what `MDExNative.Comrak` returned for every call they made. A call that is not recorded raises,
  so the properties run with fixed seeds and, without mdex_native, do not shrink a failing input.

  `same?/3` records only a digest of the results, for the tests that compare more output than the file can hold.

  `to_html/2`, `to_xml/2` and `to_markdown/2` drop the trailing line ending, as `MDExPure` does, with
  `trim_line_ending/1`. `same?/3` compares the digest with `MDExPure` results that get a `\\n` back.

  Documents go in and come out as `MDExPure` structs.
  """

  alias MDExPure.Test.Fixtures

  @path Path.expand("../fixtures/reference.etf", __DIR__)
  @native MDExNative.Comrak

  @type function_name ::
          :markdown_to_html
          | :markdown_to_xml
          | :parse_document
          | :document_to_html
          | :document_to_xml
          | :document_to_commonmark
          | :anchorize
          | :dangerous_url?
          | :safe_html
          | :invalid_documents
          | :structs
          | :same?
          | :same_html?
  @type call :: {function_name(), [term()]}
  @type key :: <<_::128>>
  @type outcome :: {:ok, term()} | {:raise, :error | :exit | :throw, term()}
  @typep mode :: {:replay, %{key() => outcome()}} | {:record, :ets.tid()}

  @doc """
  Reads the recorded results, or, when mdex_native is loaded, starts recording and writes the file after the suite.
  """
  @spec start() :: :ok
  def start do
    if Code.ensure_loaded?(@native) do
      table = :ets.new(__MODULE__, [:set, :public, :compressed, write_concurrency: true])
      :persistent_term.put(__MODULE__, {:record, table})
      ExUnit.after_suite(fn _result -> write(table) end)
    else
      :persistent_term.put(__MODULE__, {:replay, @path |> File.read!() |> :erlang.binary_to_term()})
      Application.put_env(:stream_data, :max_shrinking_steps, 0)
    end

    :ok
  end

  @spec to_html(MDExPure.markdown() | MDEx.Root.t() | MDExPure.Document.t(), MDExPure.options()) :: {:ok, MDExPure.html()} | {:error, map()}
  def to_html(markdown, options) when is_binary(markdown), do: trimmed(call({:markdown_to_html, [markdown, options]}))
  def to_html(document, options), do: trimmed(call({:document_to_html, [document, options]}))

  @spec to_xml(MDExPure.markdown() | MDEx.Root.t() | MDExPure.Document.t(), MDExPure.options()) :: {:ok, MDExPure.xml()} | {:error, map()}
  def to_xml(markdown, options) when is_binary(markdown), do: trimmed(call({:markdown_to_xml, [markdown, options]}))
  def to_xml(document, options), do: trimmed(call({:document_to_xml, [document, options]}))

  @spec parse_document(MDExPure.markdown(), MDExPure.options()) :: {:ok, MDEx.Root.t()} | {:error, map()}
  def parse_document(markdown, options), do: call({:parse_document, [markdown, options]})

  @spec to_markdown(MDEx.Root.t() | MDExPure.Document.t(), MDExPure.options()) :: {:ok, MDExPure.markdown()} | {:error, map()}
  def to_markdown(document, options), do: trimmed(call({:document_to_commonmark, [document, options]}))

  @spec anchorize(String.t()) :: String.t()
  def anchorize(text), do: call({:anchorize, [text]})

  @spec dangerous_url?(String.t()) :: boolean()
  def dangerous_url?(url), do: call({:dangerous_url?, [url]})

  @doc "What `MDExNative.Ammonia.safe_html/2` returns for `html` and `options`."
  @spec safe_html(MDExPure.html(), keyword()) :: MDExPure.html()
  def safe_html(html, options), do: call({:safe_html, [html, options]})

  @doc """
  What ammonia returns for `html` and a `sanitize:` value of `MDEx.Options`, without the escaping of `safe_html/2`.
  """
  @spec sanitized(MDExPure.html(), MDEx.Options.sanitize_input()) :: MDExPure.html()
  def sanitized(html, sanitize), do: safe_html(html, sanitize: native_sanitize(sanitize), escape_content: false, escape_curly_braces_in_code: false)

  @doc """
  The `sanitize:` value `MDExNative.Comrak` and `MDExNative.Ammonia` take for a `sanitize:` value of `MDEx.Options`:
  every sanitize option as `MDEx.Options` validates it, sorted by key, because a keyword list is merged over ammonia's
  own allowlists in mdex_native 0.3.8 and over `MDEx.Options.default_sanitize_options/0` in `MDEx.Options`.
  """
  @spec native_sanitize(MDEx.Options.sanitize_input()) :: :clean | nil | [MDEx.Options.sanitize_option()]
  def native_sanitize(sanitize) do
    case MDEx.Options.validate_sanitize(sanitize) do
      {:ok, options} when is_map(options) -> options |> Map.to_list() |> Enum.sort()
      {:ok, :clean} -> :clean
      {:ok, off} when off in [nil, false] -> nil
    end
  end

  @doc """
  For each of `args_list`, whether `MDExNative.Comrak`'s `function` returns `InvalidInputError` with
  `reason: :invalid_document`, or `:raised` when it raises.
  """
  @spec invalid_documents(:to_html | :to_xml | :to_markdown, [[term()]]) :: [boolean() | :raised]
  def invalid_documents(function, args_list), do: call({:invalid_documents, [document_function(function), args_list]})

  @spec document_function(:to_html | :to_xml | :to_markdown) :: :document_to_html | :document_to_xml | :document_to_commonmark
  defp document_function(:to_html), do: :document_to_html
  defp document_function(:to_xml), do: :document_to_xml
  defp document_function(:to_markdown), do: :document_to_commonmark

  @doc "The default of every `MDExNative.Comrak` struct, as the `MDEx` struct of the same name, or `MDExPure.Document` for the root."
  @spec structs() :: [struct()]
  def structs, do: call({:structs, []})

  @doc """
  Whether `results` are what `MDExNative.Comrak` returns for `function` with each of `args_list`, in order.
  """
  @spec same?(function_name(), [[term()]], [term()]) :: boolean()
  def same?(function, args_list, results)
      when function in [:markdown_to_html, :markdown_to_xml, :document_to_html, :document_to_xml, :document_to_commonmark],
      do: call({:same?, [function, args_list]}) == digest(Enum.map(results, &with_line_ending/1))

  def same?(function, args_list, results), do: call({:same?, [function, args_list]}) == digest(results)

  @doc """
  Whether `results` are what `to_html/2` returns for the Markdown and options of each of `args_list`, in order.
  `same?/3` gives a result back the `\\n` that `to_html/2` drops, which is not what mdex_native returned when the
  sanitizer removed the end of the HTML.
  """
  @spec same_html?([[term()]], [{:ok, MDExPure.html()} | {:error, map()}]) :: boolean()
  def same_html?(args_list, results), do: call({:same_html?, [args_list]}) == digest(results)

  @doc """
  Drops the trailing line ending as `MDExPure` does: a result that ends in `>\\n` loses that `\\n`, and any other
  loses every trailing `\\r\\n`, `\\n` and `\\r`.
  """
  @spec trim_line_ending(String.t()) :: String.t()
  def trim_line_ending(result) do
    size = byte_size(result) - 2

    case result do
      <<_::binary-size(^size), ">\n">> -> binary_part(result, 0, size + 1)
      _ -> :string.trim(result, :trailing, [~c"\r\n" | ~c"\n\r"])
    end
  end

  @spec trimmed({:ok, String.t()} | {:error, map()}) :: {:ok, String.t()} | {:error, map()}
  defp trimmed({:ok, result}), do: {:ok, trim_line_ending(result)}
  defp trimmed(error), do: error

  @spec with_line_ending({:ok, String.t()} | {:error, map()}) :: {:ok, String.t()} | {:error, map()}
  defp with_line_ending({:ok, result}) when result != "", do: {:ok, result <> "\n"}
  defp with_line_ending(result), do: result

  @spec digest(term()) :: key()
  defp digest(term), do: :erlang.md5(:erlang.term_to_binary(term, [:deterministic, minor_version: 2]))

  @spec call(call()) :: term()
  defp call(call) do
    key = digest(call)

    outcome =
      case mode() do
        {:replay, results} ->
          Map.get_lazy(results, key, fn ->
            raise "mdex_native's result is not recorded for #{inspect(call, limit: 5, printable_limit: 200)}: `mise run reference` records it and runs the test against mdex_native"
          end)

        {:record, table} ->
          record(table, key, call)
      end

    case outcome do
      {:ok, result} -> result
      {:raise, kind, reason} -> :erlang.raise(kind, reason, [])
    end
  end

  @spec mode() :: mode()
  defp mode, do: :persistent_term.get(__MODULE__)

  @spec record(:ets.tid(), key(), call()) :: outcome()
  defp record(table, key, call) do
    outcome =
      try do
        {:ok, native(call)}
      catch
        kind, reason -> {:raise, kind, reason}
      end

    :ets.insert(table, {key, outcome})
    outcome
  end

  @spec native(call()) :: term()
  defp native({:safe_html, args}), do: apply(MDExNative.Ammonia, :safe_html, args)

  defp native({:invalid_documents, [function, args_list]}) do
    for args <- args_list do
      try do
        match?({:error, %{reason: :invalid_document}}, native({function, args}))
      catch
        _kind, _reason -> :raised
      end
    end
  end

  defp native({:same_html?, [args_list]}), do: digest(Enum.map(args_list, &trimmed(native({:markdown_to_html, &1}))))

  defp native({:same?, [function, args_list]}), do: digest(Enum.map(args_list, &native({function, &1})))

  defp native({:structs, []}) do
    for module <- Application.spec(:mdex_native, :modules),
        match?(["MDExNative", "Comrak", _name], Module.split(module)),
        Code.ensure_loaded?(module) and function_exported?(module, :__struct__, 0),
        do: Fixtures.to_pure(module.__struct__())
  end

  defp native({function, [document, options]}) when function in [:document_to_html, :document_to_xml, :document_to_commonmark] and is_map(document),
    do: apply(@native, function, [document |> MDExPure.Document.from_root() |> to_native(), options])

  defp native({function, args}) do
    case apply(@native, function, args) do
      {:ok, %{__struct__: _module} = document} -> {:ok, document |> Fixtures.to_pure() |> MDExPure.Document.to_root()}
      result -> result
    end
  end

  @spec to_native(term()) :: term()
  defp to_native(%{__struct__: module} = node) when is_atom(module) do
    fields = node |> Map.delete(:__struct__) |> Map.new(fn {key, value} -> {key, to_native(value)} end)

    case Atom.to_string(module) do
      "Elixir.MDExPure.Document" -> Map.put(fields, :__struct__, Module.concat(@native, Document))
      "Elixir.MDEx." <> name -> Map.put(fields, :__struct__, Module.concat(@native, name))
      _other -> Map.put(fields, :__struct__, module)
    end
  end

  defp to_native([head | tail]), do: [to_native(head) | to_native(tail)]
  defp to_native(value), do: value

  @spec write(:ets.tid()) :: :ok
  defp write(table) do
    File.write!(@path, :erlang.term_to_binary(Map.new(:ets.tab2list(table)), [:deterministic, compressed: 9]))
  end
end
