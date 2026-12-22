defmodule MDExPure.Sanitizer.Css.Parser do
  @moduledoc false

  alias MDExPure.Sanitizer.Css.Tokenizer

  @type block :: ?) | ?] | ?}
  @type kind :: :end_of_input | :unexpected_token
  @type result(value) :: {:ok, value, t()} | {:error, kind(), t()}
  @opaque t :: {rest :: binary(), at_start_of :: block() | nil, current_block_depth :: 0..75}

  @nested_block_limit 75

  @spec new(String.t()) :: t()
  def new(input), do: {input, nil, 0}

  @spec slice(t(), t()) :: binary()
  def slice({from, _, _}, {to, _, _}), do: binary_part(from, 0, byte_size(from) - byte_size(to))

  @spec next(t(), block() | nil) :: {:ok, Tokenizer.token(), t()} | {:eof, t()}
  def next({rest, at_start_of, depth}, stop) do
    rest = if at_start_of, do: consume_until_end_of_block(rest, [at_start_of]), else: rest
    rest = Tokenizer.skip_whitespace(rest)

    case rest do
      <<c, _::binary>> when c == stop ->
        {:eof, {rest, nil, depth}}

      _ ->
        case Tokenizer.next_token(rest) do
          {token, rest} -> {:ok, token, {rest, opening(token), depth}}
          :eof -> {:eof, {rest, nil, depth}}
        end
    end
  end

  @spec parse_nested_block(t(), (t(), block() -> result(value))) :: result(value) when value: String.t()
  def parse_nested_block({rest, block, @nested_block_limit}, _parse) when block != nil,
    do: {:error, :unexpected_token, {rest, nil, @nested_block_limit}}

  def parse_nested_block({rest, block, depth}, parse) when block != nil do
    {result, {rest, at_start_of, _}} =
      case parse.({rest, nil, depth + 1}, block) do
        {:ok, value, nested} ->
          case next(nested, block) do
            {:eof, _} -> {{:ok, value}, nested}
            {:ok, _token, _} -> {{:error, :unexpected_token}, nested}
          end

        {:error, kind, nested} ->
          {{:error, kind}, nested}
      end

    rest = if at_start_of, do: consume_until_end_of_block(rest, [at_start_of]), else: rest
    p = {consume_until_end_of_block(rest, [block]), nil, depth}

    case result do
      {:ok, value} -> {:ok, value, p}
      {:error, kind} -> {:error, kind, p}
    end
  end

  @spec consume_until_end_of_block(binary(), [block(), ...]) :: binary()
  defp consume_until_end_of_block(rest, [top | below] = stack) do
    case Tokenizer.next_token(rest) do
      :eof ->
        rest

      {token, rest} ->
        case {closing(token), below, opening(token)} do
          {^top, [], _} -> rest
          {^top, below, _} -> consume_until_end_of_block(rest, below)
          {_, _, nil} -> consume_until_end_of_block(rest, stack)
          {_, _, block} -> consume_until_end_of_block(rest, [block | stack])
        end
    end
  end

  @spec opening(Tokenizer.token()) :: block() | nil
  defp opening({:function, _}), do: ?)
  defp opening(:parenthesis_block), do: ?)
  defp opening(:square_bracket_block), do: ?]
  defp opening(:curly_bracket_block), do: ?}
  defp opening(_token), do: nil

  @spec closing(Tokenizer.token()) :: block() | nil
  defp closing(:close_parenthesis), do: ?)
  defp closing(:close_square_bracket), do: ?]
  defp closing(:close_curly_bracket), do: ?}
  defp closing(_token), do: nil
end
