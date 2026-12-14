defmodule MDExPureLaws.UnicodeTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Unicode

  laws "punctuation?", options: [maxRecDepth: 100_000] do
    termination_suffix &Unicode.in_ranges?/4, ~LEAN"partial_fixpoint"

    law punctuation_returns_boolean(char),
      requires: is_integer(char),
      ensures: is_boolean(Unicode.punctuation?(char)),
      proof: ~LEAN"""
      cases char <;> simp [«punctuation_returns_boolean:requires/1»] at requires
      rename_i n
      have table : ∀ i : Nat, i < 355 →
          (match Erlang.erlang.«element/2» (.integer ((i : Int) + 1))
              Elixir.MDExPure.Unicode.lynx_literal_awe24dnn with
            | .ok (.tuple ⟨[.integer _, .integer _]⟩) => true
            | _ => false) = true := by
        decide +kernel
      have search (fuel : Nat) : ∀ low high : Int, 0 ≤ low → high ≤ 354 → high + 1 - low ≤ fuel →
          Elixir.MDExPure.Unicode.«in_ranges?/4» (.integer n) Elixir.MDExPure.Unicode.lynx_literal_awe24dnn
                (.integer low) (.integer high) =
              .ok Lynx.Term.true ∨
            Elixir.MDExPure.Unicode.«in_ranges?/4» (.integer n) Elixir.MDExPure.Unicode.lynx_literal_awe24dnn
                (.integer low) (.integer high) =
              .ok Lynx.Term.false := by
        induction fuel with
        | zero =>
          intro low high lowValid highValid measure
          have empty : high < low := by omega
          right
          rw [Elixir.MDExPure.Unicode.«in_ranges?/4».eq_def]
          simp [empty]
        | succ fuel ih =>
          intro low high lowValid highValid measure
          by_cases empty : high < low
          · right
            rw [Elixir.MDExPure.Unicode.«in_ranges?/4».eq_def]
            simp [empty]
          · have entry := table ((low + high) / 2).toNat (by omega)
            split at entry
            · rename_i first last returned
              have middle : ((((low + high) / 2).toNat : Nat) : Int) = (low + high) / 2 := by omega
              rw [middle] at returned
              have lower := ih low ((low + high) / 2 - 1) lowValid (by omega) (by omega)
              have upper := ih ((low + high) / 2 + 1) high (by omega) highValid (by omega)
              rw [Elixir.MDExPure.Unicode.«in_ranges?/4».eq_def]
              simp only [Lynx.Term.true, Lynx.Term.false] at lower upper ⊢
              by_cases before : n < first <;> by_cases after : last < n <;>
                simp [empty, show (0 : Int) ≤ low + high by omega, returned, before, after, lower, upper]
            · simp at entry
      have found := search 355 0 354 (by omega) (by omega) (by omega)
      simp only [Lynx.Term.true, Lynx.Term.false] at found
      rcases found with found | found <;>
        simp [«punctuation_returns_boolean:ensures/1», Elixir.MDExPure.Unicode.«punctuation?/1», found,
          Erlang.erlang.«is_boolean/1»]
      """
  end
end
