defmodule MDExPure.Parser.Math do
  @moduledoc false

  import MDExPure.Strings, only: [isspace: 1, isdigit: 1]

  @doc """
  comrak's `is_math_block_fence`: whether `line` is `$$` and then only spaces,
  tabs and a line ending.
  """
  def block_fence?(<<?$, ?$, rest::binary>>), do: blank?(rest)
  def block_fence?(_line), do: false

  defp blank?(<<byte, rest::binary>>) when isspace(byte), do: blank?(rest)
  defp blank?(rest), do: rest == <<>>

  @doc """
  comrak's `scan_to_closing_dollar`: the offset after the `$` or `$$` that
  closes the math opened by `open` dollars that end at `pos`, or `nil`.

  A `$` opener is not followed by a space, its closer is not after a space and
  not before a digit, and a `$` after an odd run of backslashes closes nothing.
  """
  def closing_dollar(input, pos, open) when open == 1 or open == 2 do
    case input do
      <<_::binary-size(pos), byte, _::binary>> when open == 1 and isspace(byte) -> nil
      _ -> closing_dollar(input, pos, pos, open)
    end
  end

  def closing_dollar(_input, _pos, _open), do: nil

  defp closing_dollar(input, content_start, pos, open) do
    case :binary.match(input, "$", scope: {pos, byte_size(input) - pos}) do
      :nomatch -> nil
      {found, 1} -> closing_dollar_at(input, content_start, found, open, :binary.at(input, found - 1))
    end
  end

  defp closing_dollar_at(_input, _content_start, _found, 1, before) when isspace(before), do: nil

  defp closing_dollar_at(input, content_start, found, open, _before) do
    if odd_backslashes?(input, content_start, found, false) do
      closing_dollar(input, content_start, found + 1, open)
    else
      case input do
        <<_::binary-size(found), ?$, byte, _::binary>> when open == 1 and isdigit(byte) -> nil
        <<_::binary-size(found), ?$, _::binary>> when open == 1 -> found + 1
        <<_::binary-size(found), ?$, ?$, _::binary>> -> found + 2
        _ -> closing_dollar(input, content_start, found + 1, open)
      end
    end
  end

  defp odd_backslashes?(_input, start, pos, odd) when pos <= start, do: odd

  defp odd_backslashes?(input, start, pos, odd) do
    case :binary.at(input, pos - 1) do
      ?\\ -> odd_backslashes?(input, start, pos - 1, not odd)
      _ -> odd
    end
  end

  @doc """
  The scan of comrak's `scan_to_closing_latex_math`: the offset of the first
  backslash at or after `pos` that is not escaped by the one before it and is
  followed by `closing`, or `nil`.
  """
  def closing_latex(input, pos, _closing) when pos >= byte_size(input), do: nil

  def closing_latex(input, pos, closing) do
    case :binary.match(input, "\\", scope: {pos, byte_size(input) - pos}) do
      :nomatch ->
        nil

      {found, 1} ->
        case input do
          <<_::binary-size(found), ?\\, ^closing, _::binary>> -> found
          _ -> closing_latex(input, found + 2, closing)
        end
    end
  end
end
