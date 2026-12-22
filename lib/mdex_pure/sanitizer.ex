defmodule MDExPure.Sanitizer do
  @moduledoc false

  alias MDExPure.Sanitizer.Builder
  alias MDExPure.Sanitizer.Cleaner
  alias MDExPure.Sanitizer.Html

  @type options :: :clean | MDEx.Options.sanitize_options()

  @spec ported?(MDEx.Options.sanitize()) :: boolean()
  def ported?(%{url_relative: {rewrite, _url}}) when rewrite in [:rewrite_with_base, :rewrite_with_root], do: false
  def ported?(_sanitize), do: true

  @spec clean(MDExPure.html(), options()) :: MDExPure.html()
  def clean(html, :clean), do: clean_dom(html, Builder.default())
  def clean(html, options) when is_map(options), do: clean_dom(html, Builder.new(options))

  @spec clean_dom(MDExPure.html(), Builder.t()) :: MDExPure.html()
  defp clean_dom(html, builder), do: html |> discard_bom() |> Html.parse(context: "div") |> Cleaner.clean_dom(builder) |> Html.to_html()

  @spec discard_bom(MDExPure.html()) :: MDExPure.html()
  defp discard_bom(<<0xFEFF::utf8, html::binary>>), do: html
  defp discard_bom(html), do: html
end
