defmodule MDExPureLaws.CjkTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Parser.Cjk

  laws "cjk?" do
    termination_suffix &Cjk.in_ranges?/3, ~LEAN"partial_fixpoint"

    law below_hangul_is_not_cjk(char),
      requires: is_integer(char) and char < 0x1100,
      ensures: Cjk.cjk?(char) == false,
      proof: ~LEAN"""
      cases char <;> simp [«below_hangul_is_not_cjk:requires/1»] at requires
      rename_i n
      have below : n < 0x1100 := by
        by_cases h : n < 0x1100 <;> simp [h] at requires <;> omega
      simp [«below_hangul_is_not_cjk:ensures/1», Elixir.MDExPure.Parser.Cjk.«cjk?/1», below,
        Erlang.erlang.«==/2»]
      """

    law cjk_returns_boolean(char),
      requires: is_integer(char),
      ensures: is_boolean(Cjk.cjk?(char)),
      proof: ~LEAN"""
      cases char <;> simp [«cjk_returns_boolean:requires/1»] at requires
      rename_i n
      have table : ∀ i : Nat, i < 64 →
          (match Erlang.erlang.«element/2» (.integer ((i : Int) + 1))
              Elixir.MDExPure.Parser.Cjk.lynx_literal_xegctyzp with
            | .ok (.tuple ⟨[.integer _, .integer _]⟩) => true
            | _ => false) = true := by
        decide +kernel
      have search (fuel : Nat) : ∀ low high : Int, 0 ≤ low → high ≤ 63 → high + 1 - low ≤ fuel →
          Elixir.MDExPure.Parser.Cjk.«in_ranges?/3» (.integer n) (.integer low) (.integer high) =
              .ok Lynx.Term.true ∨
            Elixir.MDExPure.Parser.Cjk.«in_ranges?/3» (.integer n) (.integer low) (.integer high) =
              .ok Lynx.Term.false := by
        induction fuel with
        | zero =>
          intro low high lowValid highValid measure
          have empty : high < low := by omega
          right
          rw [Elixir.MDExPure.Parser.Cjk.«in_ranges?/3».eq_def]
          simp [empty]
        | succ fuel ih =>
          intro low high lowValid highValid measure
          by_cases empty : high < low
          · right
            rw [Elixir.MDExPure.Parser.Cjk.«in_ranges?/3».eq_def]
            simp [empty]
          · have entry := table ((low + high) / 2).toNat (by omega)
            split at entry
            · rename_i first last returned
              have middle : ((((low + high) / 2).toNat : Nat) : Int) = (low + high) / 2 := by omega
              rw [middle] at returned
              have lower := ih low ((low + high) / 2 - 1) lowValid (by omega) (by omega)
              have upper := ih ((low + high) / 2 + 1) high (by omega) highValid (by omega)
              rw [Elixir.MDExPure.Parser.Cjk.«in_ranges?/3».eq_def]
              simp only [Lynx.Term.true, Lynx.Term.false] at lower upper ⊢
              by_cases before : n < first <;> by_cases after : last < n <;>
                simp [empty, show (0 : Int) ≤ low + high by omega, returned, before, after, lower, upper]
            · simp at entry
      have found := search 64 0 63 (by omega) (by omega) (by omega)
      simp only [Lynx.Term.true, Lynx.Term.false] at found
      by_cases below : n < 4352
      · simp [«cjk_returns_boolean:ensures/1», Elixir.MDExPure.Parser.Cjk.«cjk?/1», below,
          Erlang.erlang.«is_boolean/1»]
      · rcases found with found | found <;>
          simp [«cjk_returns_boolean:ensures/1», Elixir.MDExPure.Parser.Cjk.«cjk?/1», below, found,
            Erlang.erlang.«is_boolean/1»]
      """
  end
end
