defmodule MDExPure.CodeBraces do
  @moduledoc false

  import Bitwise

  @whitespace [?\s, ?\n, ?\r, ?\t, ?\f]
  @void ~w(area base basefont bgsound br col embed hr img input keygen link meta param source track wbr)
  @rcdata ~w(textarea title)
  @rawtext ~w(style iframe xmp noembed noframes noscript)
  @text_tags @rcdata ++ @rawtext ++ ~w(plaintext script)
  @foreign_exit ~w(b big blockquote body br center code dd div dl dt em embed h1 h2 h3 h4 h5 h6 head hr i img li listing menu meta nobr ol p pre) ++
                  ~w(ruby s small span strong strike sub sup table tt u ul var)
  @mathml_text ~w(mi mo mn ms mtext)
  @svg_html ~w(desc title foreignobject)
  @font_attributes ~w(color size face)
  @html_encodings ~w(text/html application/xhtml+xml)
  @empty_hash 0xFFFFFFFFFFFFFFFF

  @typep pos :: non_neg_integer()
  @typep span :: {start :: pos(), stop :: pos()}
  @typep tag_name :: binary()
  @typep tag_kind :: :start | :end
  @typep tag_hash :: 0..0xFFFFFFFFFFFFFFFF
  @typep namespace :: :html | :svg | :math
  @typep namespaces :: [namespace(), ...]
  @typep guard :: :default | :select | :frameset | {:template, depth :: pos_integer()}
  @typep text_type :: :raw | :script | :plaintext
  @typep mode :: :data | text_type()
  @typep after_tag :: :next | :data
  @typep end_action :: :track | :skip | :fail
  @typep end_tag :: {tag_name(), end_action()}
  @typep quirk :: {text_type(), last :: tag_name()}
  @typep attribute :: {name :: binary(), value :: binary() | nil}
  @typep attributes :: :skip | [attribute()]
  @typep scanned_tag :: {attributes(), self_closing :: boolean(), next :: pos(), after_tag()} | :eof

  @typep state :: %{
           bin: binary(),
           size: non_neg_integer(),
           out: iolist(),
           copied: pos(),
           stack: [tag_name()],
           open: %{optional(tag_name()) => pos_integer()},
           codes: non_neg_integer(),
           ns: namespaces(),
           guard: guard(),
           quirk: quirk() | nil
         }

  defguardp is_alpha(c) when c in ?a..?z or c in ?A..?Z
  defguardp ends_name(c) when c in @whitespace or c == ?/ or c == ?>

  @spec unescape_entities(MDExPure.html()) :: MDExPure.html()
  def unescape_entities(html) do
    case :binary.match(html, ["&amp;lbrace;", "&amp;rbrace;"]) do
      :nomatch -> html
      _ -> html |> :binary.replace("&amp;lbrace;", "&lbrace;", [:global]) |> :binary.replace("&amp;rbrace;", "&rbrace;", [:global])
    end
  end

  @spec escape(MDExPure.html()) :: MDExPure.html()
  def escape(html) do
    case :binary.match(html, ["{", "}"]) do
      :nomatch ->
        html

      _ ->
        data(%{bin: html, size: byte_size(html), out: [], copied: 0, stack: [], open: %{}, codes: 0, ns: [:html], guard: :default, quirk: nil}, 0, 0)
    end
  end

  @spec data(state(), pos(), text_start :: pos()) :: binary()
  defp data(%{bin: bin, size: size} = st, pos, ls) do
    case :binary.match(bin, "<", scope: {pos, size - pos}) do
      :nomatch -> finish(st, ls, size)
      {lt, 1} -> tag_open(st, lt, ls)
    end
  end

  @spec tag_open(state(), lt :: pos(), text_start :: pos()) :: binary()
  defp tag_open(%{bin: bin, size: size} = st, lt, ls) do
    case bin do
      <<_::binary-size(^lt), ?<, c, _::binary>> when is_alpha(c) ->
        tag(st, :start, lt, ls, lt + 1)

      <<_::binary-size(^lt), "</", c, _::binary>> when is_alpha(c) ->
        tag(st, :end, lt, ls, lt + 2)

      <<_::binary-size(^lt), "</">> ->
        finish(st, ls, size)

      <<_::binary-size(^lt), "</", _::binary>> ->
        until_gt(st, lt, ls, lt + 2)

      <<_::binary-size(^lt), "<!-->", _::binary>> ->
        data(text(st, ls, lt), lt + 5, lt + 5)

      <<_::binary-size(^lt), "<!--->", _::binary>> ->
        data(text(st, ls, lt), lt + 6, lt + 6)

      <<_::binary-size(^lt), "<!--", _::binary>> ->
        st = text(st, ls, lt)

        case :binary.match(bin, ["-->", "--!>"], scope: {lt + 4, size - lt - 4}) do
          :nomatch -> done(st)
          {at, length} -> data(st, at + length, at + length)
        end

      <<_::binary-size(^lt), "<![CDATA[", _::binary>> when hd(st.ns) != :html ->
        st = text(st, ls, lt)

        case :binary.match(bin, "]]>", scope: {lt + 9, size - lt - 9}) do
          :nomatch -> finish(st, lt + 9, size)
          {at, 3} -> data(text(st, lt + 9, at), at + 3, at + 3)
        end

      <<_::binary-size(^lt), "<!", _::binary>> ->
        until_gt(st, lt, ls, lt + 2)

      <<_::binary-size(^lt), "<?", _::binary>> ->
        until_gt(st, lt, ls, lt + 2)

      _ ->
        data(st, lt + 1, ls)
    end
  end

  @spec until_gt(state(), lt :: pos(), text_start :: pos(), from :: pos()) :: binary()
  defp until_gt(%{bin: bin, size: size} = st, lt, ls, from) do
    st = text(st, ls, lt)

    case :binary.match(bin, ">", scope: {from, size - from}) do
      :nomatch -> done(st)
      {gt, 1} -> data(st, gt + 1, gt + 1)
    end
  end

  @spec tag(state(), tag_kind(), lt :: pos(), text_start :: pos(), name_start :: pos(), end_action()) :: binary()
  defp tag(%{bin: bin, size: size} = st, kind, lt, ls, name_start, action \\ :track) do
    {name_end, upper} = name_end(binary_part(bin, name_start, size - name_start), name_start, false)
    name = binary_part(bin, name_start, name_end - name_start)
    name = if upper, do: String.downcase(name, :ascii), else: name

    case st do
      _ when name_end == size -> finish(st, ls, lt)
      %{quirk: nil} -> complete_tag(st, kind, name, lt, ls, name_end, action)
      %{quirk: quirk} -> quirk_tag(%{st | quirk: nil}, quirk, kind, name, lt, ls, name_end)
    end
  end

  @spec quirk_tag(state(), quirk(), tag_kind(), tag_name(), lt :: pos(), text_start :: pos(), name_end :: pos()) :: binary()
  defp quirk_tag(st, {type, _last}, :start, "code", lt, _ls, _name_end), do: text_state(push(st, "code"), type, lt, {"code", :skip})
  defp quirk_tag(st, {type, _last}, :start, name, lt, _ls, _name_end) when name in ~w(svg math), do: text_state(st, type, lt, {name, :fail})

  defp quirk_tag(%{ns: [:html, :math | _]} = st, {type, last}, :end, name, lt, ls, name_end) do
    if hash(name, 0) == @empty_hash, do: text_state(st, type, lt, {last, :track}), else: complete_tag(st, :end, name, lt, ls, name_end, :track)
  end

  defp quirk_tag(st, _quirk, kind, name, lt, ls, name_end), do: complete_tag(st, kind, name, lt, ls, name_end, :track)

  @spec text_state(state(), text_type(), pos(), end_tag()) :: binary()
  defp text_state(st, :raw, lt, end_tag), do: raw_text(st, lt, lt, end_tag)
  defp text_state(st, :script, lt, end_tag), do: script(st, lt, lt, end_tag)
  defp text_state(st, :plaintext, lt, _end_tag), do: finish(st, lt, st.size)

  @spec hash(binary(), tag_hash()) :: tag_hash()
  defp hash(<<c, rest::binary>>, h) when h >>> 59 == 0 and c in ?a..?z, do: hash(rest, (h <<< 5 ||| (c &&& 0x1F) + 5) &&& @empty_hash)
  defp hash(<<c, rest::binary>>, h) when h >>> 59 == 0 and c in ?1..?6, do: hash(rest, (h <<< 5 ||| (c &&& 0x0F) - 1) &&& @empty_hash)
  defp hash(<<>>, h), do: h
  defp hash(_name, _h), do: @empty_hash

  @spec complete_tag(state(), tag_kind(), tag_name(), lt :: pos(), text_start :: pos(), name_end :: pos(), end_action()) :: binary()
  defp complete_tag(%{bin: bin, size: size} = st, kind, name, lt, ls, name_end, action) do
    attributes = if hd(st.ns) == :html, do: :skip, else: []

    case before_attribute(binary_part(bin, name_end, size - name_end), bin, name_end, attributes) do
      :eof when kind == :start and st.codes == 0 ->
        if track_start(st.guard, name) == :error, do: bin, else: finish(st, ls, lt)

      :eof ->
        finish(st, ls, lt)

      {attributes, self_closing, next, state} when kind == :start ->
        start_tag(text(st, ls, lt), name, attributes, self_closing, next, state)

      {_attributes, _self_closing, next, _state} ->
        end_tag(text(st, ls, lt), name, next, action)
    end
  end

  @spec end_tag(state(), tag_name(), next :: pos(), end_action()) :: binary()
  defp end_tag(%{guard: :default, ns: [:html]} = st, name, next, :track), do: data(pop(st, name), next, next)
  defp end_tag(st, name, next, :track), do: data(pop(%{st | guard: track_end(st.guard, name), ns: end_ns(st.ns, name)}, name), next, next)
  defp end_tag(st, _name, next, :skip), do: data(st, next, next)
  defp end_tag(st, _name, _next, :fail), do: st.bin

  @spec name_end(binary(), pos(), upper :: boolean()) :: {pos(), upper :: boolean()}
  defp name_end(<<c, _::binary>>, pos, upper) when ends_name(c), do: {pos, upper}
  defp name_end(<<c, rest::binary>>, pos, _upper) when c in ?A..?Z, do: name_end(rest, pos + 1, true)
  defp name_end(<<_, rest::binary>>, pos, upper), do: name_end(rest, pos + 1, upper)
  defp name_end(<<>>, pos, upper), do: {pos, upper}

  @spec before_attribute(rest :: binary(), bin :: binary(), pos(), attributes()) :: scanned_tag()
  defp before_attribute(<<c, rest::binary>>, bin, pos, attributes) when c in @whitespace, do: before_attribute(rest, bin, pos + 1, attributes)
  defp before_attribute(<<?/, rest::binary>>, bin, pos, attributes), do: self_closing(rest, bin, pos + 1, attributes)
  defp before_attribute(<<?>, _::binary>>, _bin, pos, attributes), do: {attributes, false, pos + 1, :next}
  defp before_attribute(<<_, rest::binary>>, bin, pos, attributes), do: attribute_name(rest, bin, pos + 1, pos, attributes)
  defp before_attribute(<<>>, _bin, _pos, _attributes), do: :eof

  @spec self_closing(rest :: binary(), bin :: binary(), pos(), attributes()) :: scanned_tag()
  defp self_closing(<<?>, _::binary>>, _bin, pos, attributes), do: {attributes, true, pos + 1, :next}
  defp self_closing(<<>>, _bin, _pos, _attributes), do: :eof
  defp self_closing(rest, bin, pos, attributes), do: before_attribute(rest, bin, pos, attributes)

  @spec attribute_name(rest :: binary(), bin :: binary(), pos(), start :: pos(), attributes()) :: scanned_tag()
  defp attribute_name(<<c, rest::binary>>, bin, pos, start, attributes) when c in @whitespace do
    after_attribute_name(rest, bin, pos + 1, {start, pos}, attributes)
  end

  defp attribute_name(<<?=, rest::binary>>, bin, pos, start, attributes) do
    before_value(rest, bin, pos + 1, {start, pos}, attributes)
  end

  defp attribute_name(<<?/, rest::binary>>, bin, pos, start, attributes) do
    self_closing(rest, bin, pos + 1, add(attributes, bin, start, pos, nil))
  end

  defp attribute_name(<<?>, _::binary>>, bin, pos, start, attributes) do
    {add(attributes, bin, start, pos, nil), false, pos + 1, :next}
  end

  defp attribute_name(<<_, rest::binary>>, bin, pos, start, attributes), do: attribute_name(rest, bin, pos + 1, start, attributes)
  defp attribute_name(<<>>, _bin, _pos, _start, _attributes), do: :eof

  @spec after_attribute_name(rest :: binary(), bin :: binary(), pos(), name :: span(), attributes()) :: scanned_tag()
  defp after_attribute_name(<<c, rest::binary>>, bin, pos, name, attributes) when c in @whitespace do
    after_attribute_name(rest, bin, pos + 1, name, attributes)
  end

  defp after_attribute_name(<<?/, rest::binary>>, bin, pos, name, attributes), do: self_closing(rest, bin, pos + 1, add(attributes, bin, name, nil))
  defp after_attribute_name(<<?=, rest::binary>>, bin, pos, name, attributes), do: before_value(rest, bin, pos + 1, name, attributes)
  defp after_attribute_name(<<?>, _::binary>>, bin, pos, name, attributes), do: {add(attributes, bin, name, nil), false, pos + 1, :next}

  defp after_attribute_name(<<_, rest::binary>>, bin, pos, name, attributes) do
    attribute_name(rest, bin, pos + 1, pos, add(attributes, bin, name, nil))
  end

  defp after_attribute_name(<<>>, _bin, _pos, _name, _attributes), do: :eof

  @spec before_value(rest :: binary(), bin :: binary(), pos(), name :: span(), attributes()) :: scanned_tag()
  defp before_value(<<c, rest::binary>>, bin, pos, name, attributes) when c in @whitespace, do: before_value(rest, bin, pos + 1, name, attributes)
  defp before_value(<<?", _::binary>>, bin, pos, name, attributes), do: quoted_value(bin, pos + 1, "\"", name, attributes)
  defp before_value(<<?', _::binary>>, bin, pos, name, attributes), do: quoted_value(bin, pos + 1, "'", name, attributes)
  defp before_value(<<?>, _::binary>>, bin, pos, name, attributes), do: {add(attributes, bin, name, nil), false, pos + 1, :data}
  defp before_value(<<>>, _bin, _pos, _name, _attributes), do: :eof
  defp before_value(rest, bin, pos, name, attributes), do: unquoted_value(rest, bin, pos, pos, name, attributes)

  @spec quoted_value(bin :: binary(), start :: pos(), quote :: <<_::8>>, name :: span(), attributes()) :: scanned_tag()
  defp quoted_value(bin, start, quote, name, attributes) do
    case :binary.match(bin, quote, scope: {start, byte_size(bin) - start}) do
      :nomatch ->
        :eof

      {at, 1} ->
        rest = binary_part(bin, at + 1, byte_size(bin) - at - 1)
        before_attribute(rest, bin, at + 1, add(attributes, bin, name, {start, at}))
    end
  end

  @spec unquoted_value(rest :: binary(), bin :: binary(), pos(), start :: pos(), name :: span(), attributes()) :: scanned_tag()
  defp unquoted_value(<<c, rest::binary>>, bin, pos, start, name, attributes) when c in @whitespace do
    before_attribute(rest, bin, pos + 1, add(attributes, bin, name, {start, pos}))
  end

  defp unquoted_value(<<?>, _::binary>>, bin, pos, start, name, attributes) do
    {add(attributes, bin, name, {start, pos}), false, pos + 1, :next}
  end

  defp unquoted_value(<<_, rest::binary>>, bin, pos, start, name, attributes), do: unquoted_value(rest, bin, pos + 1, start, name, attributes)
  defp unquoted_value(<<>>, _bin, _pos, _start, _name, _attributes), do: :eof

  @spec add(attributes(), bin :: binary(), start :: pos(), stop :: pos(), value :: nil) :: attributes()
  defp add(attributes, bin, start, stop, value), do: add(attributes, bin, {start, stop}, value)

  @spec add(attributes(), bin :: binary(), name :: span(), value :: span() | nil) :: attributes()
  defp add(:skip, _bin, _name, _value), do: :skip
  defp add(attributes, bin, {start, stop}, nil), do: [{binary_part(bin, start, stop - start), nil} | attributes]

  defp add(attributes, bin, {start, stop}, {value_start, value_stop}) do
    [{binary_part(bin, start, stop - start), binary_part(bin, value_start, value_stop - value_start)} | attributes]
  end

  @spec start_tag(state(), tag_name(), attributes(), self_closing :: boolean(), next :: pos(), after_tag()) :: binary()
  defp start_tag(st, name, attributes, self_closing, next, state) do
    case track_start(st.guard, name) do
      :error ->
        st.bin

      guard ->
        {ns, text_type} = start_ns(st.ns, name, attributes, self_closing)
        st = if guard == st.guard and ns == st.ns, do: st, else: %{st | guard: guard, ns: ns}
        st = if pushed?(hd(ns), name, self_closing), do: push(st, name), else: st

        case text_type do
          :data -> data(st, next, next)
          _ when state == :data and st.codes == 0 -> data(%{st | quirk: {text_type, name}}, next, next)
          _ when state == :data -> data(st, next, next)
          _ -> text_state(st, text_type, next, {name, :track})
        end
    end
  end

  @spec pushed?(namespace(), tag_name(), self_closing :: boolean()) :: boolean()
  defp pushed?(:html, name, _self_closing), do: name not in @void
  defp pushed?(_ns, _name, self_closing), do: not self_closing

  @spec push(state(), tag_name()) :: state()
  defp push(st, "code"), do: %{st | stack: ["code" | st.stack], open: Map.update(st.open, "code", 1, &(&1 + 1)), codes: st.codes + 1}
  defp push(st, name), do: %{st | stack: [name | st.stack], open: Map.update(st.open, name, 1, &(&1 + 1))}

  @spec pop(state(), tag_name()) :: state()
  defp pop(%{open: open} = st, name) when is_map_key(open, name), do: pop_to(st, name)
  defp pop(st, _name), do: st

  @spec pop_to(state(), tag_name()) :: state()
  defp pop_to(%{stack: [top | stack], open: open} = st, name) do
    open =
      case open do
        %{^top => 1} -> Map.delete(open, top)
        %{^top => count} -> %{open | top => count - 1}
      end

    st = %{st | stack: stack, open: open, codes: if(top == "code", do: st.codes - 1, else: st.codes)}
    if top == name, do: st, else: pop_to(st, name)
  end

  @spec track_start(guard(), tag_name()) :: guard() | :error
  defp track_start(:default, "select"), do: :select
  defp track_start(:default, "frameset"), do: :frameset
  defp track_start(:default, _name), do: :default
  defp track_start(:select, name) when name in ~w(select textarea input keygen), do: :default
  defp track_start(:select, "template"), do: {:template, 1}
  defp track_start(:select, "script"), do: :select
  defp track_start({:template, depth}, "template"), do: {:template, depth + 1}
  defp track_start(:frameset, "noframes"), do: :frameset
  defp track_start(_guard, name) when name in @text_tags, do: :error
  defp track_start(guard, _name), do: guard

  @spec track_end(guard(), tag_name()) :: guard()
  defp track_end(:select, "select"), do: :default
  defp track_end({:template, 1}, "template"), do: :select
  defp track_end({:template, depth}, "template"), do: {:template, depth - 1}
  defp track_end(guard, _name), do: guard

  @spec start_ns(namespaces(), tag_name(), attributes(), self_closing :: boolean()) :: {namespaces(), mode()}
  defp start_ns(ns, "svg", _attributes, _self_closing), do: {[:svg | ns], :data}
  defp start_ns(ns, "math", _attributes, _self_closing), do: {[:math | ns], :data}
  defp start_ns([:html | _] = ns, name, _attributes, _self_closing) when name in @rcdata or name in @rawtext, do: {ns, :raw}
  defp start_ns([:html | _] = ns, "script", _attributes, _self_closing), do: {ns, :script}
  defp start_ns([:html | _] = ns, "plaintext", _attributes, _self_closing), do: {ns, :plaintext}
  defp start_ns([:html | _] = ns, _name, _attributes, _self_closing), do: {ns, :data}
  defp start_ns([_ | ns], name, _attributes, _self_closing) when name in @foreign_exit, do: {ns, :data}
  defp start_ns([:svg | _] = ns, name, _attributes, self_closing) when name in @svg_html, do: {enter_html(ns, self_closing), :data}
  defp start_ns([:math | _] = ns, name, _attributes, self_closing) when name in @mathml_text, do: {enter_html(ns, self_closing), :data}

  defp start_ns([_ | parents] = ns, "font", attributes, _self_closing) do
    if Enum.any?(attributes, fn {name, _value} -> String.downcase(name, :ascii) in @font_attributes end), do: {parents, :data}, else: {ns, :data}
  end

  defp start_ns([:math | _] = ns, "annotation-xml", attributes, false) do
    html? =
      Enum.any?(attributes, fn {name, value} ->
        value != nil and String.downcase(name, :ascii) == "encoding" and String.downcase(value, :ascii) in @html_encodings
      end)

    {enter_html(ns, not html?), :data}
  end

  defp start_ns(ns, _name, _attributes, _self_closing), do: {ns, :data}

  @spec enter_html(namespaces(), self_closing :: boolean()) :: namespaces()
  defp enter_html(ns, true), do: ns
  defp enter_html(ns, false), do: [:html | ns]

  @spec end_ns(namespaces(), tag_name()) :: namespaces()
  defp end_ns([:html, :math | _] = ns, name) when name in @mathml_text or name == "annotation-xml", do: tl(ns)
  defp end_ns([:html, :svg | _] = ns, name) when name in @svg_html, do: tl(ns)
  defp end_ns([:html | _] = ns, _name), do: ns
  defp end_ns([:svg | ns], "svg"), do: ns
  defp end_ns([:math | ns], "math"), do: ns
  defp end_ns([_ | ns], name) when name in ~w(p br), do: ns
  defp end_ns(ns, _name), do: ns

  @spec raw_text(state(), pos(), text_start :: pos(), end_tag()) :: binary()
  defp raw_text(%{bin: bin, size: size} = st, pos, ls, {name, action} = end_tag) do
    case :binary.match(bin, "</", scope: {pos, size - pos}) do
      :nomatch -> finish(st, ls, size)
      {lt, 2} -> if end_tag?(bin, lt + 2, name), do: tag(st, :end, lt, ls, lt + 2, action), else: raw_text(st, lt + 2, ls, end_tag)
    end
  end

  @spec end_tag?(bin :: binary(), pos(), tag_name()) :: boolean()
  defp end_tag?(bin, pos, name) do
    case bin do
      <<_::binary-size(^pos), candidate::binary-size(byte_size(^name)), c, _::binary>> when ends_name(c) -> String.downcase(candidate, :ascii) == name
      _ -> false
    end
  end

  @spec script?(bin :: binary(), pos()) :: boolean()
  defp script?(bin, pos) do
    case bin do
      <<_::binary-size(^pos), candidate::binary-size(6), _::binary>> -> String.downcase(candidate, :ascii) == "script"
      _ -> false
    end
  end

  @spec script(state(), pos(), text_start :: pos(), end_tag()) :: binary()
  defp script(%{bin: bin, size: size} = st, pos, ls, {name, action} = end_tag) do
    case :binary.match(bin, "<", scope: {pos, size - pos}) do
      :nomatch ->
        finish(st, ls, size)

      {lt, 1} ->
        case bin do
          <<_::binary-size(^lt), "</", _::binary>> ->
            if end_tag?(bin, lt + 2, name), do: tag(st, :end, lt, ls, lt + 2, action), else: script(st, lt + 2, ls, end_tag)

          <<_::binary-size(^lt), "<!--", rest::binary>> ->
            escaped_dashes(rest, st, lt + 4, ls, end_tag)

          _ ->
            script(st, lt + 1, ls, end_tag)
        end
    end
  end

  @spec escaped_dashes(rest :: binary(), state(), pos(), text_start :: pos(), end_tag()) :: binary()
  defp escaped_dashes(<<?-, rest::binary>>, st, pos, ls, end_tag), do: escaped_dashes(rest, st, pos + 1, ls, end_tag)
  defp escaped_dashes(<<?<, rest::binary>>, st, pos, ls, end_tag), do: escaped_lt(rest, st, pos + 1, ls, end_tag)
  defp escaped_dashes(<<?>, _::binary>>, st, pos, ls, end_tag), do: script(st, pos, ls, end_tag)
  defp escaped_dashes(<<_, rest::binary>>, st, pos, ls, end_tag), do: escaped(rest, st, pos + 1, ls, end_tag)
  defp escaped_dashes(<<>>, st, _pos, ls, _end_tag), do: finish(st, ls, st.size)

  @spec escaped(rest :: binary(), state(), pos(), text_start :: pos(), end_tag()) :: binary()
  defp escaped(<<"--", rest::binary>>, st, pos, ls, end_tag), do: escaped_dashes(rest, st, pos + 2, ls, end_tag)
  defp escaped(<<?<, rest::binary>>, st, pos, ls, end_tag), do: escaped_lt(rest, st, pos + 1, ls, end_tag)
  defp escaped(<<_, rest::binary>>, st, pos, ls, end_tag), do: escaped(rest, st, pos + 1, ls, end_tag)
  defp escaped(<<>>, st, _pos, ls, _end_tag), do: finish(st, ls, st.size)

  @spec escaped_lt(rest :: binary(), state(), pos(), text_start :: pos(), end_tag()) :: binary()
  defp escaped_lt(<<?/, rest::binary>>, st, pos, ls, {name, action} = end_tag) do
    if end_tag?(st.bin, pos + 1, name), do: tag(st, :end, pos - 1, ls, pos + 1, action), else: escaped(rest, st, pos + 1, ls, end_tag)
  end

  defp escaped_lt(<<_::binary-size(6), c, rest::binary>> = all, st, pos, ls, end_tag) when ends_name(c) do
    if script?(st.bin, pos), do: double_escaped(rest, st, pos + 7, ls, end_tag), else: escaped(all, st, pos, ls, end_tag)
  end

  defp escaped_lt(rest, st, pos, ls, end_tag), do: escaped(rest, st, pos, ls, end_tag)

  @spec double_escaped(rest :: binary(), state(), pos(), text_start :: pos(), end_tag()) :: binary()
  defp double_escaped(<<"--", rest::binary>>, st, pos, ls, end_tag), do: double_escaped_dashes(rest, st, pos + 2, ls, end_tag)
  defp double_escaped(<<?<, rest::binary>>, st, pos, ls, end_tag), do: double_escaped_lt(rest, st, pos + 1, ls, end_tag)
  defp double_escaped(<<_, rest::binary>>, st, pos, ls, end_tag), do: double_escaped(rest, st, pos + 1, ls, end_tag)
  defp double_escaped(<<>>, st, _pos, ls, _end_tag), do: finish(st, ls, st.size)

  @spec double_escaped_dashes(rest :: binary(), state(), pos(), text_start :: pos(), end_tag()) :: binary()
  defp double_escaped_dashes(<<?-, rest::binary>>, st, pos, ls, end_tag), do: double_escaped_dashes(rest, st, pos + 1, ls, end_tag)
  defp double_escaped_dashes(<<?<, rest::binary>>, st, pos, ls, end_tag), do: double_escaped_lt(rest, st, pos + 1, ls, end_tag)
  defp double_escaped_dashes(<<?>, _::binary>>, st, pos, ls, end_tag), do: script(st, pos, ls, end_tag)
  defp double_escaped_dashes(<<_, rest::binary>>, st, pos, ls, end_tag), do: double_escaped(rest, st, pos + 1, ls, end_tag)
  defp double_escaped_dashes(<<>>, st, _pos, ls, _end_tag), do: finish(st, ls, st.size)

  @spec double_escaped_lt(rest :: binary(), state(), pos(), text_start :: pos(), end_tag()) :: binary()
  defp double_escaped_lt(<<?/, _::binary-size(6), c, rest::binary>> = all, st, pos, ls, end_tag) when ends_name(c) do
    if script?(st.bin, pos + 1), do: escaped(rest, st, pos + 8, ls, end_tag), else: double_escaped(all, st, pos, ls, end_tag)
  end

  defp double_escaped_lt(rest, st, pos, ls, end_tag), do: double_escaped(rest, st, pos, ls, end_tag)

  @spec text(state(), from :: pos(), to :: pos()) :: state()
  defp text(%{codes: codes, bin: bin} = st, from, to) when codes > 0 and to > from do
    case :binary.match(bin, ["{", "}"], scope: {from, to - from}) do
      :nomatch ->
        st

      _ ->
        escaped = bin |> binary_part(from, to - from) |> escape_braces(<<>>)
        %{st | out: [st.out, binary_part(bin, st.copied, from - st.copied), escaped], copied: to}
    end
  end

  defp text(st, _from, _to), do: st

  @spec escape_braces(binary(), acc :: binary()) :: binary()
  defp escape_braces(<<?{, rest::binary>>, acc), do: escape_braces(rest, <<acc::binary, "&lbrace;">>)
  defp escape_braces(<<?}, rest::binary>>, acc), do: escape_braces(rest, <<acc::binary, "&rbrace;">>)
  defp escape_braces(<<byte, rest::binary>>, acc), do: escape_braces(rest, <<acc::binary, byte>>)
  defp escape_braces(<<>>, acc), do: acc

  @spec finish(state(), text_start :: pos(), text_end :: pos()) :: binary()
  defp finish(st, ls, text_end), do: st |> text(ls, text_end) |> done()

  @spec done(state()) :: binary()
  defp done(%{copied: 0, bin: bin}), do: bin
  defp done(%{out: out, bin: bin, copied: copied, size: size}), do: IO.iodata_to_binary([out | binary_part(bin, copied, size - copied)])
end
