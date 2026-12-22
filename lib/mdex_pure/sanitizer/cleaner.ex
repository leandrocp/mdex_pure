defmodule MDExPure.Sanitizer.Cleaner do
  @moduledoc false

  alias MDExPure.Sanitizer.Builder
  alias MDExPure.Sanitizer.Html
  alias MDExPure.Sanitizer.Srcset
  alias MDExPure.Sanitizer.Style
  alias MDExPure.Sanitizer.Tags
  alias MDExPure.Sanitizer.Url

  @typep namespace :: :html | :svg | :math
  @typep tag :: String.t() | {:svg | :math, String.t()}
  @typep parent :: {namespace(), String.t(), [Html.attr()]}
  @typep ancestors :: [{namespace(), String.t()}]
  @typep ids :: %{optional(String.t()) => String.t() | nil}

  @spec clean_dom([Html.html_node()], Builder.t()) :: [Html.html_node()]
  def clean_dom(nodes, %Builder{} = builder) do
    ids = id_to_tag_name_map(nodes, %{})
    clean_children(nodes, {:html, "html", []}, [], builder, ids)
  end

  @spec id_to_tag_name_map([Html.html_node()], ids()) :: ids()
  defp id_to_tag_name_map(nodes, acc) do
    Enum.reduce(nodes, acc, fn
      {tag, attrs, children}, acc when is_list(attrs) ->
        acc =
          Enum.reduce(attrs, acc, fn {name, value}, acc ->
            if local(name) == "id", do: Map.update(acc, value, tag_local(tag), fn _ -> nil end), else: acc
          end)

        id_to_tag_name_map(children, acc)

      _, acc ->
        acc
    end)
  end

  @spec ns(tag()) :: namespace()
  defp ns({ns, _}), do: ns
  defp ns(tag) when is_binary(tag), do: :html

  @spec tag_local(tag()) :: String.t()
  defp tag_local({_, l}), do: l
  defp tag_local(tag), do: tag

  @spec local(Html.attr_name()) :: String.t()
  defp local({_, l}), do: l
  defp local(name), do: name

  @spec clean_children([Html.html_node()], parent(), ancestors(), Builder.t(), ids()) :: [Html.html_node()]
  defp clean_children(nodes, parent, kept, c, ids) do
    Enum.flat_map(nodes, &clean_node(&1, parent, kept, c, ids))
  end

  @spec clean_node(Html.html_node(), parent(), ancestors(), Builder.t(), ids()) :: [Html.html_node()]
  defp clean_node(text, _parent, _kept, _c, _ids) when is_binary(text), do: [text]
  defp clean_node({:comment, _} = n, _parent, _kept, c, _ids), do: if(c.strip_comments, do: [], else: [n])
  defp clean_node({:doctype, _, _, _}, _parent, _kept, _c, _ids), do: []
  defp clean_node({:pi, _, _}, _parent, _kept, _c, _ids), do: []
  defp clean_node({:content, _}, _parent, _kept, _c, _ids), do: []

  defp clean_node({tag, attrs, children}, parent, kept, c, ids) do
    ns = ns(tag)
    name = tag_local(tag)
    children = if ns == :html and name == "selectedcontent" and {:html, "select"} in kept, do: [], else: children
    {pass, attrs} = clean_child(ns, name, attrs, parent, c, ids)
    attrs = adjust_node_attributes(ns, name, attrs, parent, c, ids)

    cond do
      MapSet.member?(c.clean_content_tags, name) or not check_expected_namespace(parent, ns, name) ->
        []

      pass ->
        [{tag, attrs, clean_children(children, {ns, name, attrs}, [{ns, name} | kept], c, ids)}]

      true ->
        clean_children(children, parent, kept, c, ids)
    end
  end

  @spec whitelisted?(Builder.t(), String.t(), String.t(), String.t()) :: boolean()
  defp whitelisted?(c, tag, attr, val) do
    MapSet.member?(c.generic_attributes, attr) or
      (c.generic_attribute_prefixes != nil and Enum.any?(c.generic_attribute_prefixes, &String.starts_with?(attr, &1))) or
      (Map.has_key?(c.tag_attributes, tag) and MapSet.member?(c.tag_attributes[tag], attr)) or
      case c.tag_attribute_values do
        %{^tag => %{^attr => vs}} -> Enum.any?(vs, &(String.downcase(&1) == String.downcase(val)))
        _ -> false
      end
  end

  @spec attr_filter(Builder.t(), String.t(), String.t(), String.t()) :: boolean()
  defp attr_filter(c, tag, attr, val) do
    cond do
      not whitelisted?(c, tag, attr, val) ->
        attr == "class" and Map.has_key?(c.allowed_classes, tag)

      attr == "srcset" ->
        val |> Srcset.parse() |> Enum.all?(fn {url, _width, _density} -> url_allowed?(c, url) end)

      url_attr?(tag, attr) ->
        url_allowed?(c, val)

      true ->
        true
    end
  end

  @spec url_allowed?(Builder.t(), String.t()) :: boolean()
  defp url_allowed?(c, url) do
    case Url.classify(url) do
      {:ok, scheme} -> MapSet.member?(c.url_schemes, scheme)
      :relative -> c.url_relative != :deny
    end
  end

  @spec find([Html.attr()], String.t()) :: {:ok, String.t()} | nil
  defp find(attrs, name), do: Enum.find_value(attrs, fn {n, v} -> if local(n) == name, do: {:ok, v} end)

  @spec animate_tag_name([Html.attr()], parent(), ids()) :: String.t() | nil
  defp animate_tag_name(attrs, parent, ids) do
    case find(attrs, "href") do
      {:ok, "#" <> id} -> Map.get(ids, id)
      {:ok, _} -> nil
      nil -> elem(parent, 1)
    end
  end

  @spec clean_child(namespace(), String.t(), [Html.attr()], parent(), Builder.t(), ids()) :: {boolean(), [Html.attr()]}
  defp clean_child(ns, name, attrs, parent, c, ids) do
    if MapSet.member?(c.tags, name) do
      attrs = Enum.filter(attrs, fn {n, v} -> attr_filter(c, name, local(n), v) end)

      pass =
        if ns == :svg and Tags.svg_animation?(name) do
          an = find(attrs, "attributeName")
          values = find(attrs, "values")
          from = find(attrs, "from")
          to = find(attrs, "to")
          tag = animate_tag_name(attrs, parent, ids)

          case {an, values, from, to, tag} do
            {nil, _, _, _, _} ->
              false

            {_, _, _, _, nil} ->
              false

            {{:ok, an}, values, from, to, tag} ->
              cond do
                match?(%{^tag => %{^an => _}}, c.set_tag_attribute_values) -> false
                values != nil and from == nil and to == nil -> values |> elem(1) |> String.split(";") |> Enum.all?(&attr_filter(c, tag, an, &1))
                values == nil and from != nil and to != nil -> attr_filter(c, tag, an, elem(from, 1)) and attr_filter(c, tag, an, elem(to, 1))
                values == nil and from != nil -> attr_filter(c, tag, an, elem(from, 1))
                values == nil and to != nil -> attr_filter(c, tag, an, elem(to, 1))
                true -> false
              end
          end
        else
          true
        end

      {pass, attrs}
    else
      {false, attrs}
    end
  end

  @spec url_attr?(String.t(), String.t()) :: boolean()
  defp url_attr?(element, attr) do
    (not Tags.svg_animation?(element) and attr in ["href", "xlink:href"]) or attr in ["src", "srcset"] or
      (element == "form" and attr == "action") or (element == "object" and attr == "data") or
      (element in ["button", "input"] and attr == "formaction") or (element == "a" and attr == "ping") or
      (element == "video" and attr == "poster") or (element in ~w(blockquote q ins del) and attr == "cite")
  end

  @spec swap_remove([Html.attr()], [non_neg_integer()]) :: [Html.attr()]
  defp swap_remove(attrs, []), do: attrs

  defp swap_remove(attrs, drops) do
    drops
    |> Enum.sort(:desc)
    |> Enum.reduce(attrs, fn i, attrs ->
      last = length(attrs) - 1
      if i == last, do: List.delete_at(attrs, last), else: attrs |> List.replace_at(i, List.last(attrs)) |> List.delete_at(last)
    end)
  end

  @spec srcset(String.t(), Builder.t()) :: String.t() | nil
  defp srcset(value, c) do
    sources =
      value
      |> Srcset.parse()
      |> Enum.map(fn {url, width, density} ->
        {if(Url.classify(url) == :relative, do: Url.evaluate(c.url_relative, url), else: url), width, density}
      end)

    if Enum.any?(sources, &(elem(&1, 0) == nil)), do: nil, else: Srcset.to_string(sources)
  end

  @spec classes(String.t(), MapSet.t(String.t())) :: String.t()
  defp classes(value, allowed),
    do: value |> String.split([" ", "\t", "\n", "\f", "\r"], trim: true) |> Enum.filter(&MapSet.member?(allowed, &1)) |> Enum.join(" ")

  @spec adjust_node_attributes(namespace(), String.t(), [Html.attr()], parent(), Builder.t(), ids()) :: [Html.attr()]
  defp adjust_node_attributes(ns, name, attrs, parent, c, ids) do
    attrs =
      Enum.reduce(Map.get(c.set_tag_attribute_values, name, %{}), attrs, fn {set_name, set_value}, attrs ->
        if Enum.any?(attrs, fn {n, _} -> local(n) == set_name end),
          do: first_only(set_name, set_value, attrs),
          else: attrs ++ [{set_name, set_value}]
      end)

    attrs = if c.link_rel && name == "a", do: attrs ++ [{"rel", c.link_rel}], else: attrs

    attrs =
      if c.id_prefix,
        do:
          Enum.map(attrs, fn {n, v} -> if local(n) == "id" and not String.starts_with?(v, c.id_prefix), do: {n, c.id_prefix <> v}, else: {n, v} end),
        else: attrs

    {attrs, drops} =
      attrs
      |> Enum.with_index()
      |> Enum.map_reduce([], fn {{n, v}, i}, drops ->
        cond do
          local(n) == "srcset" ->
            case srcset(v, c) do
              nil -> {{n, v}, [i | drops]}
              new -> {{n, new}, drops}
            end

          url_attr?(name, local(n)) and Url.classify(v) == :relative ->
            case Url.evaluate(c.url_relative, v) do
              nil -> {{n, v}, [i | drops]}
              new -> {{n, new}, drops}
            end

          true ->
            {{n, v}, drops}
        end
      end)

    attrs = attrs |> swap_remove(drops) |> style(c, &(&1 == "style"), &[&1])

    attrs =
      case c.allowed_classes do
        %{^name => allowed} -> Enum.map(attrs, fn {n, v} -> if local(n) == "class", do: {n, classes(v, allowed)}, else: {n, v} end)
        _ -> attrs
      end

    if ns == :svg and Tags.svg_animation?(name) do
      with {:ok, an} <- find(attrs, "attributeName"), tag when is_binary(tag) <- animate_tag_name(attrs, parent, ids) do
        attrs = if url_attr?(tag, an), do: animate_urls(attrs, c), else: attrs
        attrs = if an == "style", do: animate_style(attrs, c), else: attrs

        case {an, c.allowed_classes} do
          {"class", %{^tag => allowed}} ->
            Enum.map(attrs, fn {n, v} ->
              case local(n) do
                "values" -> {n, v |> String.split(";") |> Enum.map_join(";", &classes(&1, allowed))}
                l when l in ["from", "to"] -> {n, classes(v, allowed)}
                _ -> {n, v}
              end
            end)

          _ ->
            attrs
        end
      else
        _ -> attrs
      end
    else
      attrs
    end
  end

  @spec style([Html.attr()], Builder.t(), (String.t() -> boolean()), (String.t() -> [String.t()])) :: [Html.attr()]
  defp style(attrs, %Builder{style_properties: nil}, _name?, _split), do: attrs

  defp style(attrs, c, name?, split) do
    Enum.map(attrs, fn {n, v} ->
      if name?.(local(n)),
        do: {n, v |> split.() |> Enum.map_join(";", &Style.filter_style_attribute(&1, c.style_properties, c.url_relative, c.url_schemes))},
        else: {n, v}
    end)
  end

  @spec animate_style([Html.attr()], Builder.t()) :: [Html.attr()]
  defp animate_style(attrs, c), do: attrs |> style(c, &(&1 == "values"), &String.split(&1, ";")) |> style(c, &(&1 in ["from", "to"]), &[&1])

  @spec first_only(String.t(), String.t(), [Html.attr()]) :: [Html.attr()]
  defp first_only(set_name, set_value, attrs) do
    {out, _} =
      Enum.map_reduce(attrs, false, fn {n, v}, done ->
        if not done and local(n) == set_name, do: {{n, set_value}, true}, else: {{n, v}, done}
      end)

    out
  end

  @spec animate_urls([Html.attr()], Builder.t()) :: [Html.attr()]
  defp animate_urls(attrs, c) do
    i = Enum.find_index(attrs, fn {n, _} -> local(n) == "values" end)

    attrs =
      if i do
        {n, v} = Enum.at(attrs, i)
        parts = v |> String.split(";") |> Enum.map(fn p -> if Url.classify(p) == :relative, do: Url.evaluate(c.url_relative, p), else: p end)
        if Enum.any?(parts, &is_nil/1), do: swap_remove(attrs, [i]), else: List.replace_at(attrs, i, {n, Enum.join(parts, ";")})
      else
        attrs
      end

    drops =
      for {{n, v}, i} <- Enum.with_index(attrs),
          local(n) in ["from", "to"],
          Url.classify(v) == :relative,
          Url.evaluate(c.url_relative, v) == nil,
          do: i

    swap_remove(attrs, drops)
  end

  @spec check_expected_namespace(parent(), namespace(), String.t()) :: boolean()
  defp check_expected_namespace({pns, plocal, pattrs}, cns, clocal) do
    cond do
      pns == :html and cns == :svg ->
        clocal == "svg"

      pns == :html and cns == :math ->
        clocal == "math"

      pns == :math and cns != :math ->
        if plocal == "annotation-xml" do
          enc = for {n, v} <- pattrs, local(n) == "encoding", do: v

          if cns == :html and Enum.all?(enc, &(&1 in ["text/html", "application/xhtml+xml"])),
            do: Tags.html?(clocal) and length(enc) == 1,
            else: clocal == "svg" and cns == :svg
        else
          plocal in ~w(mi mo mn ms mtext) and
            case cns do
              :html -> Tags.html?(clocal)
              :svg -> clocal == "svg"
            end
        end

      pns == :svg and cns != :svg ->
        plocal == "foreignObject" and
          case cns do
            :html -> Tags.html?(clocal)
            :math -> clocal == "math"
          end

      cns == :svg ->
        Tags.svg?(clocal)

      cns == :math ->
        Tags.mathml?(clocal)

      cns == :html ->
        Tags.html?(clocal)
    end
  end
end
