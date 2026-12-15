defmodule MDExPureLaws.BlockIdsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Parser.BlockIds

  def at_most?(output, pos), do: is_integer(output) and output >= 0 and output <= pos

  laws "name_start" do
    termination_suffix &BlockIds.name_start/2, ~LEAN"partial_fixpoint"

    law name_start_is_at_most_pos(content, pos),
      requires: is_binary(content) and is_integer(pos) and pos >= 0 and pos <= byte_size(content),
      ensures: at_most?(BlockIds.name_start(content, pos), pos),
      proof: ~LEAN"""
      have guarded (check : Except Lynx.Exception Lynx.Term)
          (body next : Unit → Except Lynx.Exception Lynx.Term)
          (holds : Except Lynx.Exception Lynx.Term → Prop) (returned : ∃ value, check = .ok value)
          (taken : holds (body ())) (skipped : holds (next ())) :
          holds (Lynx.Except.guard check body next) := by
        obtain ⟨value, rfl⟩ := returned
        rw [Lynx.Except.guard_ok]
        split
        · exact taken
        · exact skipped
      have loop (bytes : List UInt8) (fuel : Nat) : ∀ (pos : Nat), pos ≤ fuel → pos ≤ bytes.length →
          ∃ found : Nat, found ≤ pos ∧
            Elixir.MDExPure.Parser.BlockIds.«name_start/2»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos) =
              .ok (.integer found) := by
        induction fuel with
        | zero =>
          intro pos small within
          have zero : pos = 0 := by omega
          subst zero
          exact ⟨0, by omega, by rw [Elixir.MDExPure.Parser.BlockIds.«name_start/2».eq_def]; rfl⟩
        | succ fuel ih =>
          intro pos small within
          cases pos with
          | zero => exact ⟨0, by omega, by rw [Elixir.MDExPure.Parser.BlockIds.«name_start/2».eq_def]; rfl⟩
          | succ p =>
            have inside : p < bytes.length := by omega
            have read := Erlang.binary.at_binary bytes p inside
            have back : ((p + 1 : Nat) : Int) - 1 = (p : Int) := by omega
            rw [Elixir.MDExPure.Parser.BlockIds.«name_start/2».eq_def]
            split
            · rename_i zero
              have impossible := Lynx.Term.integer.inj zero
              omega
            · simp only [Erlang.erlang.«-/2_integers», back, read, bind, Except.bind]
              apply guarded _ _ _ (fun result => ∃ found : Nat, found ≤ p + 1 ∧ result = .ok (.integer found))
              · generalize ((bytes[p].toNat : Nat) : Int) = n
                by_cases dash : n = 45
                · subst dash
                  exact ⟨.atom "true", by
                    simp (decide := true) [Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=:=/2»,
                      Lynx.Except.andAlso, Lynx.Except.orElse, pure, Except.pure]⟩
                · by_cases d0 : (compare n 48).isGE = true <;>
                    by_cases d9 : (compare n 57).isLE = true <;>
                    by_cases la : (compare n 97).isGE = true <;>
                    by_cases lz : (compare n 122).isLE = true <;>
                    by_cases ua : (compare n 65).isGE = true <;>
                    by_cases uz : (compare n 90).isLE = true <;>
                    simp [d0, d9, la, lz, ua, uz, dash, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
                      Erlang.erlang.«=</2», Erlang.erlang.«=:=/2», Lynx.Except.andAlso, Lynx.Except.orElse, pure,
                      Except.pure]
              · obtain ⟨found, below, returned⟩ := ih p (by omega) (by omega)
                exact ⟨found, by omega, returned⟩
              · exact ⟨p + 1, by omega, rfl⟩
      cases content <;> simp [«name_start_is_at_most_pos:requires/2», Lynx.Except.andAlso] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        cases pos <;> simp at requires
        rename_i n
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        by_cases nonneg : 0 ≤ n
        · simp [nonneg, Erlang.erlang.«byte_size/1», ByteArray.size, Erlang.erlang.«=</2», Lynx.Term.true] at requires
          obtain ⟨start, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
          have within : start ≤ bytes.length := by
            rcases Nat.lt_or_ge bytes.length start with over | fits
            · exact absurd (Int.compare_eq_gt.mpr (by omega)) requires
            · exact fits
          obtain ⟨found, below, returned⟩ := loop bytes start start (by omega) within
          change «name_start_is_at_most_pos:ensures/2»
            (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) = .ok Lynx.Term.true
          have lower : (compare (found : Int) 0).isGE = true := by
            rcases Nat.eq_zero_or_pos found with none | some
            · subst none
              simp
            · rw [Int.compare_eq_gt.mpr (by omega)]
              rfl
          have upper : (compare (found : Int) (start : Int)).isLE = true := by
            rcases Nat.lt_or_ge found start with lt | ge
            · rw [Int.compare_eq_lt.mpr (by omega)]
              rfl
            · have same : (found : Int) = start := by omega
              rw [same]
              simp
          simp [«name_start_is_at_most_pos:ensures/2», returned, «at_most?/2», Lynx.Except.andAlso,
            Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Lynx.Term.true, lower, upper]
        · simp [nonneg] at requires
      """
  end
end
