defmodule MDExPure.Sanitizer.Builder do
  @moduledoc false

  defstruct [
    :tags,
    :clean_content_tags,
    :tag_attributes,
    :tag_attribute_values,
    :set_tag_attribute_values,
    :generic_attributes,
    :generic_attribute_prefixes,
    :url_schemes,
    :url_relative,
    :link_rel,
    :allowed_classes,
    :strip_comments,
    :id_prefix,
    :style_properties
  ]

  @type names :: MapSet.t(String.t())
  @type url_relative :: :deny | :passthrough | {:rewrite_with_base, String.t()} | {:rewrite_with_root, {String.t(), String.t()}}

  @type t :: %__MODULE__{
          tags: names(),
          clean_content_tags: names(),
          tag_attributes: %{optional(String.t()) => names()},
          tag_attribute_values: %{optional(String.t()) => %{optional(String.t()) => names()}},
          set_tag_attribute_values: %{optional(String.t()) => %{optional(String.t()) => String.t()}},
          generic_attributes: names(),
          generic_attribute_prefixes: names() | nil,
          url_schemes: names(),
          url_relative: url_relative(),
          link_rel: String.t() | nil,
          allowed_classes: %{optional(String.t()) => names()},
          strip_comments: boolean(),
          id_prefix: String.t() | nil,
          style_properties: names() | nil
        }

  @type by_tag(value) :: %{optional(String.t()) => value}

  @typep given :: MDEx.Options.sanitize_options()

  @default_tags ~w(a abbr acronym area article aside b bdi bdo blockquote br caption center cite code
    col colgroup data dd del details dfn div dl dt em figcaption figure footer h1 h2
    h3 h4 h5 h6 header hgroup hr i img ins kbd li map mark nav ol p pre
    q rp rt rtc ruby s samp small span strike strong sub summary sup table tbody
    td th thead time tr tt u ul var wbr)
  @default_tag_attributes %{
    "a" => ~w(href hreflang),
    "bdo" => ~w(dir),
    "blockquote" => ~w(cite),
    "col" => ~w(align char charoff span),
    "colgroup" => ~w(align char charoff span),
    "del" => ~w(cite datetime),
    "hr" => ~w(align size width),
    "img" => ~w(align alt height src width),
    "ins" => ~w(cite datetime),
    "ol" => ~w(start),
    "q" => ~w(cite),
    "table" => ~w(align char charoff summary),
    "tbody" => ~w(align char charoff),
    "td" => ~w(align char charoff colspan headers rowspan),
    "tfoot" => ~w(align char charoff),
    "th" => ~w(align char charoff colspan headers rowspan scope),
    "thead" => ~w(align char charoff),
    "tr" => ~w(align char charoff)
  }
  @default_url_schemes ~w(bitcoin ftp ftps geo http https im irc ircs magnet mailto mms mx news nntp
    openpgp4fpr sip sms smsto ssh tel url webcal wtai xmpp)

  @spec default() :: t()
  def default do
    %__MODULE__{
      tags: MapSet.new(@default_tags),
      clean_content_tags: MapSet.new(~w(script style)),
      tag_attributes: map_of_sets(@default_tag_attributes),
      tag_attribute_values: %{},
      set_tag_attribute_values: %{},
      generic_attributes: MapSet.new(~w(lang title)),
      generic_attribute_prefixes: nil,
      url_schemes: MapSet.new(@default_url_schemes),
      url_relative: :passthrough,
      link_rel: "noopener noreferrer",
      allowed_classes: %{},
      strip_comments: true,
      id_prefix: nil,
      style_properties: nil
    }
  end

  @spec new(given()) :: t()
  def new(o) when is_map(o) do
    b = default()

    filter_style_properties(
      %__MODULE__{
        b
        | tags: set_add_rm(b.tags, o, :tags, :add_tags, :rm_tags),
          clean_content_tags: set_add_rm(b.clean_content_tags, o, :clean_content_tags, :add_clean_content_tags, :rm_clean_content_tags),
          tag_attributes: map_set_add_rm(b.tag_attributes, o, :tag_attributes, :add_tag_attributes, :rm_tag_attributes),
          tag_attribute_values: tag_attribute_values(b.tag_attribute_values, o),
          generic_attribute_prefixes: generic_attribute_prefixes(b.generic_attribute_prefixes, o),
          generic_attributes: set_add_rm(b.generic_attributes, o, :generic_attributes, :add_generic_attributes, :rm_generic_attributes),
          url_schemes: set_add_rm(b.url_schemes, o, :url_schemes, :add_url_schemes, :rm_url_schemes),
          allowed_classes: map_set_add_rm(b.allowed_classes, o, :allowed_classes, :add_allowed_classes, :rm_allowed_classes),
          set_tag_attribute_values: set_tag_attribute_values(b.set_tag_attribute_values, o),
          strip_comments: if(is_boolean(o[:strip_comments]), do: o[:strip_comments], else: b.strip_comments),
          link_rel: Map.get(o, :link_rel, b.link_rel),
          id_prefix: Map.get(o, :id_prefix, b.id_prefix),
          url_relative: o[:url_relative] || b.url_relative
      },
      o[:filter_style_properties]
    )
  end

  @spec set_add_rm(names(), given(), atom(), atom(), atom()) :: names()
  defp set_add_rm(current, o, set, add, rm) do
    current = if o[set], do: MapSet.new(o[set]), else: current
    current = if o[add], do: MapSet.union(current, MapSet.new(o[add])), else: current
    if o[rm], do: MapSet.difference(current, MapSet.new(o[rm])), else: current
  end

  @spec map_set_add_rm(by_tag(names()), given(), atom(), atom(), atom()) :: by_tag(names())
  defp map_set_add_rm(current, o, set, add, rm) do
    current = if o[set], do: map_of_sets(o[set]), else: current

    current =
      Enum.reduce(o[add] || %{}, current, fn {tag, values}, acc ->
        Map.update(acc, tag, MapSet.new(values), &MapSet.union(&1, MapSet.new(values)))
      end)

    Enum.reduce(o[rm] || %{}, current, fn {tag, values}, acc ->
      case acc do
        %{^tag => set} -> %{acc | tag => MapSet.difference(set, MapSet.new(values))}
        _ -> acc
      end
    end)
  end

  @spec tag_attribute_values(by_tag(by_tag(names())), given()) :: by_tag(by_tag(names()))
  defp tag_attribute_values(current, o) do
    current = if o[:tag_attribute_values], do: Map.new(o[:tag_attribute_values], fn {tag, attrs} -> {tag, map_of_sets(attrs)} end), else: current

    current =
      for {tag, attrs} <- o[:add_tag_attribute_values] || %{}, {attr, values} <- attrs, reduce: current do
        acc ->
          Map.update(acc, tag, %{attr => MapSet.new(values)}, fn of_tag ->
            Map.update(of_tag, attr, MapSet.new(values), &MapSet.union(&1, MapSet.new(values)))
          end)
      end

    for {tag, attrs} <- o[:rm_tag_attribute_values] || %{}, {attr, values} <- attrs, reduce: current do
      acc ->
        case acc do
          %{^tag => %{^attr => set} = of_tag} -> %{acc | tag => %{of_tag | attr => MapSet.difference(set, MapSet.new(values))}}
          _ -> acc
        end
    end
  end

  @spec set_tag_attribute_values(by_tag(by_tag(String.t())), given()) :: by_tag(by_tag(String.t()))
  defp set_tag_attribute_values(current, o) do
    current = if o[:set_tag_attribute_values], do: Map.new(o[:set_tag_attribute_values], fn {tag, attrs} -> {tag, Map.new(attrs)} end), else: current

    current =
      for {tag, attrs} <- o[:set_tag_attribute_value] || %{}, {attr, value} <- attrs, reduce: current do
        acc -> Map.update(acc, tag, %{attr => value}, &Map.put(&1, attr, value))
      end

    Enum.reduce(o[:rm_set_tag_attribute_value] || %{}, current, fn {tag, attr}, acc ->
      case acc do
        %{^tag => of_tag} -> %{acc | tag => Map.delete(of_tag, attr)}
        _ -> acc
      end
    end)
  end

  @spec generic_attribute_prefixes(names() | nil, given()) :: names() | nil
  defp generic_attribute_prefixes(current, o) do
    current = if o[:generic_attribute_prefixes], do: MapSet.new(o[:generic_attribute_prefixes]), else: current

    current =
      if o[:add_generic_attribute_prefixes], do: MapSet.union(current || MapSet.new(), MapSet.new(o[:add_generic_attribute_prefixes])), else: current

    with %MapSet{} <- current, rm when is_list(rm) <- o[:rm_generic_attribute_prefixes] do
      left = MapSet.difference(current, MapSet.new(rm))
      if MapSet.size(left) == 0, do: nil, else: left
    else
      _ -> current
    end
  end

  @spec filter_style_properties(t(), [String.t()] | nil) :: t()
  defp filter_style_properties(builder, nil), do: builder

  defp filter_style_properties(builder, properties) when is_list(properties) do
    if MapSet.member?(builder.tags, "style"), do: builder, else: %{builder | style_properties: MapSet.new(properties)}
  end

  @spec map_of_sets(by_tag([String.t()])) :: by_tag(names())
  defp map_of_sets(map), do: Map.new(map, fn {key, values} -> {key, MapSet.new(values)} end)
end
