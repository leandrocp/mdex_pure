defmodule MDExPure.Parser.Budget do
  @moduledoc false

  @clock_interval 256

  @enforce_keys [:parse_memory, :parse_time, :deadline]
  defstruct [:parse_memory, :parse_time, :deadline, held: 0, steps_left: 0]

  @typedoc """
  The limits of `budget:` and what the parse has used of them.

  `held` is the estimated size in bytes of the document built so far, and
  `steps_left` the steps until the clock is read again.
  """
  @type t :: %__MODULE__{
          parse_memory: pos_integer() | nil,
          parse_time: pos_integer() | nil,
          deadline: integer() | nil,
          held: non_neg_integer(),
          steps_left: non_neg_integer()
        }

  @type error :: MDEx.ParseMemoryExceededError.t() | MDEx.ParseTimeExceededError.t()

  @doc """
  Runs `parse` with the budget of `options`, which is `nil` without a limit.

  `parse` returns the document and the budget it charged. A `charge/3` over a
  limit stops it, and `run/2` then returns the error.
  """
  @spec run(MDEx.Options.t(), (t() | nil -> {MDExPure.Document.t(), t() | nil})) :: {:ok, MDExPure.Document.t()} | {:error, error()}
  def run(options, parse) do
    {document, budget} = options |> new() |> parse.()
    check_clock(budget)
    {:ok, document}
  catch
    {__MODULE__, error} -> {:error, error}
  end

  @doc """
  Adds `bytes` to what the parse holds, and `steps` to the work it has done.
  """
  @spec charge(t(), non_neg_integer(), non_neg_integer()) :: t()
  def charge(%__MODULE__{parse_memory: parse_memory, held: held, steps_left: steps_left} = budget, bytes, steps) do
    held = held + bytes

    if parse_memory != nil and held > parse_memory do
      throw({__MODULE__, %MDEx.ParseMemoryExceededError{parse_memory: parse_memory}})
    end

    if steps >= steps_left do
      check_clock(budget)
      %{budget | held: held, steps_left: @clock_interval}
    else
      %{budget | held: held, steps_left: steps_left - steps}
    end
  end

  @spec new(MDEx.Options.t()) :: t() | nil
  defp new(%MDEx.Options{budget: budget}) do
    limits = Map.new(budget)

    case {limit(limits[:parse_memory]), limit(limits[:parse_time])} do
      {nil, nil} ->
        nil

      {parse_memory, parse_time} ->
        deadline = if parse_time, do: System.monotonic_time() + System.convert_time_unit(parse_time, :millisecond, :native)
        %__MODULE__{parse_memory: parse_memory, parse_time: parse_time, deadline: deadline}
    end
  end

  @spec limit(non_neg_integer() | nil) :: pos_integer() | nil
  defp limit(0), do: nil
  defp limit(limit), do: limit

  @spec check_clock(t() | nil) :: :ok
  defp check_clock(%__MODULE__{deadline: deadline, parse_time: parse_time}) when deadline != nil do
    if System.monotonic_time() >= deadline, do: throw({__MODULE__, %MDEx.ParseTimeExceededError{parse_time: parse_time}}), else: :ok
  end

  defp check_clock(_budget), do: :ok
end
