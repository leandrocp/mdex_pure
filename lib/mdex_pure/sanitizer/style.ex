defmodule MDExPure.Sanitizer.Style do
  @moduledoc false

  alias MDExPure.Sanitizer.Css.Parser
  alias MDExPure.Sanitizer.Css.Serializer
  alias MDExPure.Sanitizer.Css.Tokenizer
  alias MDExPure.Sanitizer.Url

  @typep parser :: Parser.t()
  @typep block :: Parser.block()
  @typep result(value) :: Parser.result(value)
  @typep context :: {names :: MapSet.t(String.t()), url_relative :: :passthrough | :deny, url_schemes :: MapSet.t(String.t())}
  @typep declaration :: {name :: String.t(), value :: String.t()}

  @white_space [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000] ++ Enum.to_list(0x2000..0x200A)

  @spec filter_style_attribute(String.t(), MapSet.t(String.t()), :passthrough | :deny, MapSet.t(String.t())) :: String.t()
  def filter_style_attribute(style, names, url_relative, url_schemes) do
    style |> Parser.new() |> declarations({names, url_relative, url_schemes}, []) |> Enum.reverse() |> Enum.join(";")
  end

  @spec declarations(parser(), context(), [String.t()]) :: [String.t()]
  defp declarations(before, c, out) do
    case parse_one_declaration(before, c) do
      {:ok, {"", _}, p} ->
        declarations(p, c, out)

      {:ok, {name, value}, p} ->
        declarations(p, c, [name <> ":" <> value | out])

      {:error, :end_of_input, _} ->
        out

      {:error, :unexpected_token, p} ->
        p = if before |> Parser.slice(p) |> trim_end() |> String.ends_with?(";"), do: p, else: advance(p)
        declarations(p, c, out)
    end
  end

  @spec parse_one_declaration(parser(), context()) :: result(declaration())
  defp parse_one_declaration(p, {names, _, _} = c) do
    case Parser.next(p, nil) do
      {:ok, {:ident, name}, p} ->
        if MapSet.member?(names, name), do: expect_colon(name, p, c), else: {:ok, {"", ""}, advance(p)}

      {:ok, _token, p} ->
        {:error, :unexpected_token, p}

      {:eof, p} ->
        {:error, :end_of_input, p}
    end
  end

  @spec expect_colon(String.t(), parser(), context()) :: result(declaration())
  defp expect_colon(name, p, c) do
    case Parser.next(p, nil) do
      {:ok, :colon, p} -> parse_value(name, p, c, "")
      {:ok, _token, p} -> {:error, :unexpected_token, p}
      {:eof, p} -> {:error, :end_of_input, p}
    end
  end

  @spec parse_value(String.t(), parser(), context(), String.t()) :: result(declaration())
  defp parse_value(name, p, c, value) do
    case Parser.next(p, nil) do
      {:eof, p} ->
        {:ok, declaration(name, value), p}

      {:ok, :semicolon, p} ->
        {:ok, declaration(name, value), p}

      {:ok, token, p} when token in [:bad_string, :bad_url] ->
        {:error, :unexpected_token, p}

      {:ok, token, p} ->
        with {:ok, value, p} <- component(token, p, c, space(value)), do: parse_value(name, p, c, value)
    end
  end

  @spec declaration(String.t(), String.t()) :: declaration()
  defp declaration(name, value), do: if(white_space?(value), do: {"", ""}, else: {name, value})

  @spec space(String.t()) :: String.t()
  defp space(""), do: ""
  defp space(value), do: if(:binary.last(value) == ?\s, do: value, else: value <> " ")

  @spec component(Tokenizer.token(), parser(), context(), String.t()) :: result(String.t())
  defp component({:unquoted_url, url}, p, c, value) do
    case sanitize_unquoted_url(value, url, c) do
      {:ok, value} -> {:ok, value, p}
      :error -> {:error, :unexpected_token, p}
    end
  end

  defp component({:function, name} = token, p, c, value) do
    if String.downcase(name, :ascii) == "url",
      do: sanitize_function_url(p, value, c),
      else: sanitize_function(p, value <> Serializer.to_css(token), c)
  end

  defp component(token, p, _c, value), do: {:ok, value <> Serializer.to_css(token), p}

  @spec sanitize_unquoted_url(String.t(), String.t(), context()) :: {:ok, String.t()} | :error
  defp sanitize_unquoted_url(value, url_value, {_, url_relative, url_schemes}) do
    url =
      case Url.classify(url_value) do
        {:ok, scheme} -> if MapSet.member?(url_schemes, scheme), do: url_value
        :relative -> Url.evaluate(url_relative, url_value)
      end

    if url, do: {:ok, value <> "url(" <> Serializer.serialize_string(url) <> ")"}, else: :error
  end

  @spec sanitize_function_url(parser(), String.t(), context()) :: result(String.t())
  defp sanitize_function_url(p, value, c) do
    with {:ok, url_value, p} <- Parser.parse_nested_block(p, &quoted_url/2) do
      case sanitize_unquoted_url(value, url_value, c) do
        {:ok, value} -> {:ok, value, p}
        :error -> {:error, :unexpected_token, p}
      end
    end
  end

  @spec quoted_url(parser(), block()) :: result(String.t())
  defp quoted_url(p, stop) do
    case Parser.next(p, stop) do
      {:ok, {:quoted_string, url_value}, p} ->
        case Parser.next(p, stop) do
          {:eof, p} -> {:ok, url_value, p}
          {:ok, _token, p} -> {:error, :unexpected_token, p}
        end

      {:ok, _token, p} ->
        {:error, :unexpected_token, p}

      {:eof, p} ->
        {:error, :unexpected_token, p}
    end
  end

  @spec sanitize_function(parser(), String.t(), context()) :: result(String.t())
  defp sanitize_function(p, value, c) do
    with {:ok, value, p} <- Parser.parse_nested_block(p, &arguments(&1, &2, c, value, true)), do: {:ok, value <> ")", p}
  end

  @spec arguments(parser(), block(), context(), String.t(), boolean()) :: result(String.t())
  defp arguments(p, stop, c, value, first) do
    case Parser.next(p, stop) do
      {:eof, p} ->
        {:ok, value, p}

      {:ok, token, p} when token in [:bad_url, :bad_string, :close_parenthesis, :close_square_bracket, :close_curly_bracket] ->
        {:error, :unexpected_token, p}

      {:ok, token, p} ->
        value = if first or token == :comma, do: value, else: value <> " "
        with {:ok, value, p} <- component(token, p, c, value), do: arguments(p, stop, c, value, false)
    end
  end

  @spec advance(parser()) :: parser()
  defp advance(p) do
    case Parser.next(p, nil) do
      {:ok, token, p} when token in [:semicolon, :curly_bracket_block] -> p
      {:ok, _token, p} -> advance(p)
      {:eof, p} -> p
    end
  end

  @spec white_space?(String.t()) :: boolean()
  defp white_space?(<<c::utf8, rest::binary>>) when c in @white_space, do: white_space?(rest)
  defp white_space?(value), do: value == ""

  @spec trim_end(binary()) :: binary()
  defp trim_end(value) do
    case Enum.find(@white_space, &String.ends_with?(value, <<&1::utf8>>)) do
      nil -> value
      c -> trim_end(binary_part(value, 0, byte_size(value) - byte_size(<<c::utf8>>)))
    end
  end
end
