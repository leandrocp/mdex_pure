defmodule MDExPure do
  @moduledoc """
  A port of the Rust [comrak](https://crates.io/crates/comrak) Markdown parser and
  renderers to Elixir, without NIFs.

  The functions, options and node structs are the ones `MDExNative.Comrak` has,
  so [MDEx](https://hex.pm/packages/mdex) can use either package.

  Nothing is ported yet: every function reports `MDExPure.NotImplementedError`.
  """

  alias MDExPure.NotImplementedError

  @comrak_version "1.4.0"

  @type markdown :: String.t()
  @type html :: String.t()
  @type xml :: String.t()

  @typedoc "Comrak options as `[extension: _, parse: _, render: _]`, each a keyword list or a map."
  @type options :: keyword() | map()

  @doc """
  The comrak release this version of mdex_pure matches.
  """
  @spec comrak_version() :: String.t()
  def comrak_version, do: @comrak_version

  @spec parse_document(markdown(), options()) :: {:ok, MDExPure.Document.t()} | {:error, Exception.t()}
  def parse_document(markdown, options \\ []) when is_binary(markdown), do: not_implemented(:parse_document, options)

  @spec markdown_to_html(markdown(), options()) :: {:ok, html()} | {:error, Exception.t()}
  def markdown_to_html(markdown, options \\ []) when is_binary(markdown), do: not_implemented(:markdown_to_html, options)

  @spec document_to_html(MDExPure.Document.t(), options()) :: {:ok, html()} | {:error, Exception.t()}
  def document_to_html(%MDExPure.Document{}, options \\ []), do: not_implemented(:document_to_html, options)

  @spec markdown_to_xml(markdown(), options()) :: {:ok, xml()} | {:error, Exception.t()}
  def markdown_to_xml(markdown, options \\ []) when is_binary(markdown), do: not_implemented(:markdown_to_xml, options)

  @spec document_to_xml(MDExPure.Document.t(), options()) :: {:ok, xml()} | {:error, Exception.t()}
  def document_to_xml(%MDExPure.Document{}, options \\ []), do: not_implemented(:document_to_xml, options)

  @spec document_to_commonmark(MDExPure.Document.t(), options()) :: {:ok, markdown()} | {:error, Exception.t()}
  def document_to_commonmark(%MDExPure.Document{}, options \\ []), do: not_implemented(:document_to_commonmark, options)

  @spec anchorize(String.t()) :: String.t()
  def anchorize(text) when is_binary(text), do: raise(NotImplementedError, function: {:anchorize, 1})

  @spec dangerous_url?(String.t()) :: boolean()
  def dangerous_url?(url) when is_binary(url), do: raise(NotImplementedError, function: {:dangerous_url?, 1})

  @spec safe_html(html(), keyword()) :: html()
  def safe_html(html, options \\ []) when is_binary(html) and is_list(options), do: raise(NotImplementedError, function: {:safe_html, 2})

  defp not_implemented(name, _options), do: {:error, %NotImplementedError{function: {name, 2}}}
end
