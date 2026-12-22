defmodule MDExPure.Sanitizer.Html do
  @moduledoc false

  alias MDExPure.Sanitizer.Html.Serializer
  alias MDExPure.Sanitizer.Html.Tokenizer
  alias MDExPure.Sanitizer.Html.TreeBuilder

  @type attr_name :: String.t() | {:xlink | :xml | :xmlns, String.t()}
  @type attr :: {attr_name(), String.t()}
  @type html_node ::
          String.t()
          | {String.t(), [attr()], [html_node()]}
          | {{:svg | :math, String.t()}, [attr()], [html_node()]}
          | {:content, [html_node()]}
          | {:comment, String.t()}
          | {:pi, String.t(), String.t()}
          | {:doctype, String.t() | nil, String.t() | nil, String.t() | nil}
  @type parse_option :: {:context, String.t()} | {:scripting, boolean()}
  @typep namespace :: :svg | :math | nil
  @typep tokenizer_options :: [initial_state: :rcdata | :script_data | :plaintext | :rawtext]

  @raw_text_elements ~w(style xmp iframe noembed noframes)
  @rcdata_elements ~w(title textarea)

  @spec parse(String.t(), [parse_option()]) :: [html_node()]
  def parse(html, options \\ []) when is_binary(html), do: html |> parse_with_errors(options) |> elem(0)

  @spec parse_with_errors(String.t(), [parse_option()]) :: {[html_node()], non_neg_integer()}
  def parse_with_errors(html, options \\ []) when is_binary(html) do
    scripting = Keyword.get(options, :scripting, true)

    case Keyword.get(options, :context) do
      nil ->
        html |> Tokenizer.new() |> TreeBuilder.build_with_errors(scripting)

      context ->
        {namespace, tag} = context(context)
        html |> Tokenizer.new(tokenizer_options(namespace, tag, scripting)) |> TreeBuilder.build_fragment_with_errors(namespace, tag, scripting)
    end
  end

  @spec to_html([html_node()]) :: String.t()
  def to_html(nodes) when is_list(nodes), do: Serializer.serialize(nodes, [])

  @spec context(String.t()) :: {namespace(), String.t()}
  defp context("svg " <> tag), do: {:svg, tag}
  defp context("math " <> tag), do: {:math, tag}
  defp context(tag), do: {nil, tag}

  @spec tokenizer_options(namespace(), String.t(), boolean()) :: tokenizer_options()
  defp tokenizer_options(namespace, _tag, _scripting) when namespace in [:svg, :math], do: []
  defp tokenizer_options(nil, tag, _scripting) when tag in @rcdata_elements, do: [initial_state: :rcdata]
  defp tokenizer_options(nil, "script", _scripting), do: [initial_state: :script_data]
  defp tokenizer_options(nil, "plaintext", _scripting), do: [initial_state: :plaintext]
  defp tokenizer_options(nil, "noscript", true), do: [initial_state: :rawtext]
  defp tokenizer_options(nil, tag, _scripting) when tag in @raw_text_elements, do: [initial_state: :rawtext]
  defp tokenizer_options(nil, _tag, _scripting), do: []
end
