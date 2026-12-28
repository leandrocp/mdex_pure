defmodule MDExPure.Parser.Math do
  @moduledoc false

  import MDExPure.Strings, only: [isspace: 1, isdigit: 1]

  alias MDExPure.Strings

  @typedoc "A byte offset into the input of an inline parse."
  @type offset :: non_neg_integer()

  @typedoc "How many `$` open a math span: one or two."
  @type dollars :: 1 | 2

  @doc """
  The lines that open and close a math block, with LaTeX delimiters or with dollars.
  """
  @spec block_fences(latex :: boolean()) :: {open :: binary(), close :: binary()}
  def block_fences(true), do: {"\\[", "\\]"}
  def block_fences(false), do: {"$$", "$$"}

  @doc """
  comrak's `is_math_block_fence`: whether `line` is the two bytes of `fence`
  and then only spaces, tabs and a line ending.
  """
  @spec block_fence?(binary(), binary()) :: boolean()
  def block_fence?(<<first, second, rest::binary>>, <<first, second>>), do: Strings.blank?(rest)
  def block_fence?(_line, _fence), do: false

  @doc """
  comrak's `scan_to_closing_dollar`: the offset after the `$` or `$$` that
  closes the math opened by `open` dollars that end at `pos`, or `nil`.

  A `$` opener is not followed by a space, its closer is not after a space and
  not before a digit, and a `$` after an odd run of backslashes closes nothing.
  """
  @spec closing_dollar(binary(), offset(), pos_integer()) :: offset() | nil
  def closing_dollar(input, pos, open) when open == 1 or open == 2 do
    case input do
      <<_::binary-size(^pos), byte, _::binary>> when open == 1 and isspace(byte) -> nil
      _ -> closing_dollar(input, pos, pos, open)
    end
  end

  def closing_dollar(_input, _pos, _open), do: nil

  @spec closing_dollar(binary(), offset(), offset(), dollars()) :: offset() | nil
  defp closing_dollar(input, content_start, pos, open) do
    case :binary.match(input, "$", scope: {pos, byte_size(input) - pos}) do
      :nomatch -> nil
      {found, 1} -> closing_dollar_at(input, content_start, found, open, :binary.at(input, found - 1))
    end
  end

  @spec closing_dollar_at(binary(), offset(), offset(), dollars(), byte()) :: offset() | nil
  defp closing_dollar_at(_input, _content_start, _found, 1, before) when isspace(before), do: nil

  defp closing_dollar_at(input, content_start, found, open, _before) do
    if odd_backslashes?(input, content_start, found, false) do
      closing_dollar(input, content_start, found + 1, open)
    else
      case input do
        <<_::binary-size(^found), ?$, byte, _::binary>> when open == 1 and isdigit(byte) -> nil
        <<_::binary-size(^found), ?$, _::binary>> when open == 1 -> found + 1
        <<_::binary-size(^found), ?$, ?$, _::binary>> -> found + 2
        _ -> closing_dollar(input, content_start, found + 1, open)
      end
    end
  end

  @spec odd_backslashes?(binary(), offset(), offset(), boolean()) :: boolean()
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
  @spec closing_latex(binary(), offset(), byte()) :: offset() | nil
  def closing_latex(input, pos, _closing) when pos >= byte_size(input), do: nil

  def closing_latex(input, pos, closing) do
    case :binary.match(input, "\\", scope: {pos, byte_size(input) - pos}) do
      :nomatch ->
        nil

      {found, 1} ->
        case input do
          <<_::binary-size(^found), ?\\, ^closing, _::binary>> -> found
          _ -> closing_latex(input, found + 2, closing)
        end
    end
  end
end
