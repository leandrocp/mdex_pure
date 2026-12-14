defmodule MDExPureLaws.GridTableTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Parser.GridTable.Layout
  alias MDExPure.Unicode

  def no_longer?(output, input), do: is_binary(output) and byte_size(output) <= byte_size(input)

  def column_count?(width), do: is_integer(width) and width >= 0 and width <= 3

  laws "trim_end" do
    termination_suffix &Layout.trim_end/2, ~LEAN"partial_fixpoint"

    law trim_end_is_no_longer(input),
      requires: is_binary(input),
      ensures: no_longer?(Layout.trim_end(input), input),
      proof: ~LEAN"""
      have right (bytes : List UInt8) (size : Nat) (within : size ≤ bytes.length) : ∃ out : ByteArray,
          Elixir.MDExPure.Parser.GridTable.Layout.«trim_end/2»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer size) =
            .ok (.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
          out.size ≤ bytes.length := by
        induction size with
        | zero =>
          refine ⟨⟨#[]⟩, ?_, by simp [ByteArray.size]⟩
          rw [Elixir.MDExPure.Parser.GridTable.Layout.«trim_end/2».eq_def]
          simp [pure, Except.pure]
        | succ size ih =>
          obtain ⟨out, returned, shorter⟩ := ih (by omega)
          have previous : ((size + 1 : Nat) : Int) - 1 = size := by omega
          have byte := Erlang.binary.at_binary bytes size (by omega)
          rw [Elixir.MDExPure.Parser.GridTable.Layout.«trim_end/2».eq_def]
          split
          · rename_i zero
            simp at zero
            omega
          · simp only [Erlang.erlang.«-/2_integers», previous, byte, bind, Except.bind]
            have kept : ∃ kept : ByteArray,
                Erlang.erlang.«binary_part/3» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                    (.integer 0) (.integer ((size : Int) + 1)) =
                  .ok (.bitstring kept 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
                kept.size ≤ bytes.length := by
              refine ⟨(ByteArray.mk bytes.toArray).extract 0 (size + 1), ?_, ?_⟩
              · have fits : (size : Int) + 1 ≤ bytes.length := by omega
                have positive : ¬ ((size : Int) + 1 < 0) := by omega
                have start : (0 : Int) ≤ (size : Int) + 1 := by omega
                simp [Erlang.erlang.«binary_part/3», fits, positive, start, ByteArray.size]
              · simp [ByteArray.size]
                omega
            obtain ⟨kept, keptReturned, keptShorter⟩ := kept
            by_cases space : (bytes[size].toNat : Int) = 32
            · exact ⟨out, by simp [space, returned, Lynx.Except.orElse], shorter⟩
            · by_cases tab : (bytes[size].toNat : Int) = 9
              · exact ⟨out, by simp [tab, returned, Lynx.Except.orElse], shorter⟩
              · exact ⟨kept, by simp [space, tab, keptReturned, Lynx.Except.orElse], keptShorter⟩
      cases input <;> simp [«trim_end_is_no_longer:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «trim_end_is_no_longer:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        obtain ⟨out, trimmed, outShorter⟩ := right bytes bytes.length (by omega)
        have inputSize : (ByteArray.mk bytes.toArray).size = bytes.length := by simp [ByteArray.size]
        simp [«trim_end_is_no_longer:ensures/1», Elixir.MDExPure.Parser.GridTable.Layout.«trim_end/1»,
          Erlang.erlang.«byte_size/1», inputSize, trimmed, «no_longer?/2», Erlang.erlang.«is_binary/1»]
        omega
      """
  end

  laws "rule?" do
    termination_suffix &Layout.segments?/2, ~LEAN"partial_fixpoint"
    termination_suffix &Layout.filled?/4, ~LEAN"partial_fixpoint"

    law rule_returns_boolean(text, fill),
      requires: is_binary(text) and is_integer(fill),
      ensures: is_boolean(Layout.rule?(text, fill)),
      proof: ~LEAN"""
      have filled (subject : Lynx.Term) (fuel : Nat) : ∀ pos stop : Int, stop - pos ≤ fuel →
          Elixir.MDExPure.Parser.GridTable.Layout.«filled?/4» subject (.integer pos) (.integer stop) fill =
              .ok (.atom "true") ∨
            Elixir.MDExPure.Parser.GridTable.Layout.«filled?/4» subject (.integer pos) (.integer stop) fill =
              .ok (.atom "false") := by
        induction fuel with
        | zero =>
          intro pos stop measure
          left
          rw [Elixir.MDExPure.Parser.GridTable.Layout.«filled?/4».eq_def]
          simp [show stop ≤ pos by omega]
        | succ fuel ih =>
          intro pos stop measure
          by_cases done : stop ≤ pos
          · left
            rw [Elixir.MDExPure.Parser.GridTable.Layout.«filled?/4».eq_def]
            simp [done]
          · have next := ih (pos + 1) stop (by omega)
            rw [Elixir.MDExPure.Parser.GridTable.Layout.«filled?/4».eq_def]
            cases skipped : Lynx.Term.Bitstring.matchBinary subject (.integer pos) 8 with
            | none => simp [done, skipped, Lynx.Term.Bitstring.extract]
            | some pair =>
              obtain ⟨before, rest⟩ := pair
              cases read : Lynx.Term.Bitstring.matchInteger rest (.integer 8) 1 Bool.false Bool.false with
              | none => simp [done, skipped, read, Lynx.Term.Bitstring.extract]
              | some pair =>
                obtain ⟨byte, after⟩ := pair
                cases whole : Lynx.Term.Bitstring.matchTail after (.atom "all") 8 with
                | false => simp [done, skipped, read, whole, Lynx.Term.Bitstring.extract]
                | true =>
                  by_cases same : Lynx.Term.compareExact (Lynx.Term.fuel byte fill) byte fill = Ordering.eq
                  · simp [done, skipped, read, whole, Lynx.Term.Bitstring.extract, Erlang.erlang.«=:=/2», same]
                    exact next
                  · simp [done, skipped, read, whole, Lynx.Term.Bitstring.extract, Erlang.erlang.«=:=/2», same]
      have segment (bytes : List UInt8) (stop : Nat) (within : stop ≤ bytes.length) :
          Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer stop) fill =
              .ok (.atom "true") ∨
            Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer stop) fill =
              .ok (.atom "false") := by
        cases stop with
        | zero =>
          right
          simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso]
        | succ n =>
          have first : Erlang.binary.«at/2» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (.integer 0) =
              .ok (.integer bytes[0].toNat) := by
            simpa using Erlang.binary.at_binary bytes 0 (by omega)
          have last := Erlang.binary.at_binary bytes n (by omega)
          have positive : (0 : Int) < (n : Int) + 1 := by omega
          by_cases opens : (bytes[0].toNat : Int) = 58
          · by_cases single : n = 0
            · subst single
              right
              simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, opens]
            · have longer : (1 : Int) < (n : Int) + 1 := by omega
              by_cases closes : (bytes[n].toNat : Int) = 58
              · by_cases room : (1 : Int) < n
                rcases filled (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (n + 2) 1 n
                    (by omega) with result | result
                · left
                  simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, last,
                    opens, closes, positive, longer, room, result]
                · right
                  simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, last,
                    opens, closes, positive, longer, room, result]
                · right
                  simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, last, opens,
                    closes, positive, longer, room]
              rcases filled (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (n + 2) 1
                  ((n : Int) + 1)
                  (by omega) with result | result
              · left
                simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, last, opens,
                  closes, positive, longer, result]
              · right
                simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, last, opens,
                  closes, positive, longer, result]
          · by_cases closes : (bytes[n].toNat : Int) = 58
            · by_cases room : 0 < n
              rcases filled (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (n + 2) 0 n
                  (by omega) with result | result
              · left
                simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, last, opens,
                  closes, positive, room, result]
              · right
                simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, last, opens,
                  closes, positive, room, result]
              · right
                simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, last, opens,
                  closes, positive, room]
            rcases filled (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (n + 2) 0 ((n : Int) + 1)
                (by omega) with result | result
            · left
              simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, last, opens,
                closes, positive, result]
            · right
              simp [Elixir.MDExPure.Parser.GridTable.Layout.«segment?/3», Lynx.Except.andAlso, first, last, opens,
                closes, positive, result]
      have suffix (before after : List UInt8) :
          Erlang.erlang.«binary_part/3» (.bitstring ⟨(before ++ 43 :: after).toArray⟩ 0
              (Lynx.Term.Bitstring.valid_aligned _))
              (.integer ((before.length : Int) + 1)) (.integer after.length) =
            .ok (.bitstring ⟨after.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        have positive : ¬ ((after.length : Int) < 0) := by omega
        have start : ((before.length : Int) + 1).toNat = before.length + 1 := by omega
        have stop : ((before.length : Int) + 1 + after.length).toNat = before.length + 1 + after.length := by
          omega
        have extracted : (ByteArray.mk (before ++ 43 :: after).toArray).extract (before.length + 1)
            (before.length + 1 + after.length) = ⟨after.toArray⟩ := by
          apply ByteArray.ext
          simp
        simp [Erlang.erlang.«binary_part/3», positive, ByteArray.size, start, stop, extracted]
        omega
      have segments (size : Nat) : ∀ bytes : List UInt8, bytes.length ≤ size →
          Elixir.MDExPure.Parser.GridTable.Layout.«segments?/2» (.bitstring ⟨bytes.toArray⟩ 0
              (Lynx.Term.Bitstring.valid_aligned _)) fill = .ok (.atom "true") ∨
            Elixir.MDExPure.Parser.GridTable.Layout.«segments?/2» (.bitstring ⟨bytes.toArray⟩ 0
                (Lynx.Term.Bitstring.valid_aligned _)) fill = .ok (.atom "false") := by
        induction size with
        | zero =>
          intro bytes short
          obtain rfl : bytes = [] := by simpa using short
          left
          rw [Elixir.MDExPure.Parser.GridTable.Layout.«segments?/2».eq_def]
          simp
        | succ size ih =>
          intro bytes short
          by_cases present : (43 : UInt8) ∈ bytes
          · obtain ⟨before, after, rfl, absent⟩ := List.eq_append_cons_of_mem present
            have found := Erlang.binary.match_first 43 before after absent
            have inputSize : (ByteArray.mk (before ++ 43 :: after).toArray).size =
                before.length + (after.length + 1) := by
              simp [ByteArray.size]
            have remaining : (before.length : Int) + ((after.length : Int) + 1) - before.length - 1 =
                after.length := by
              omega
            have rest := suffix before after
            rw [Elixir.MDExPure.Parser.GridTable.Layout.«segments?/2».eq_def]
            split
            · rename_i empty
              simp at empty
            · rcases segment (before ++ 43 :: after) before.length (by simp) with yes | no
              · rcases ih after (by simp at short; omega) with more | more
                · left
                  simp [found, yes, Lynx.Except.andAlso, Erlang.erlang.«byte_size/1», inputSize, remaining, rest,
                    more]
                · right
                  simp [found, yes, Lynx.Except.andAlso, Erlang.erlang.«byte_size/1», inputSize, remaining, rest,
                    more]
              · right
                simp [found, no, Lynx.Except.andAlso]
          · have missing := Erlang.binary.match_absent 43 bytes present
            rw [Elixir.MDExPure.Parser.GridTable.Layout.«segments?/2».eq_def]
            split
            · left
              rfl
            · right
              simp [missing]
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      cases text <;> simp [«rule_returns_boolean:requires/2»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «rule_returns_boolean:ensures/2» (.bitstring ⟨bytes.toArray⟩ 0
            (Lynx.Term.Bitstring.valid_aligned _)) fill = .ok Lynx.Term.true
        cases bytes with
        | nil =>
          simp [«rule_returns_boolean:ensures/2», Elixir.MDExPure.Parser.GridTable.Layout.«rule?/2»,
            Lynx.Term.Bitstring.matchInteger_byte_nil,
            Erlang.erlang.«is_boolean/1»]
        | cons b rest =>
          by_cases plus : (b.toNat : Int) = 43
          · rcases segments rest.length rest (by omega) with result | result <;>
              simp [«rule_returns_boolean:ensures/2», Elixir.MDExPure.Parser.GridTable.Layout.«rule?/2»,
                Lynx.Term.Bitstring.matchInteger_byte, tail,
                plus, result, Erlang.erlang.«is_boolean/1»]
          · simp [«rule_returns_boolean:ensures/2», Elixir.MDExPure.Parser.GridTable.Layout.«rule?/2»,
              Lynx.Term.Bitstring.matchInteger_byte, plus, Erlang.erlang.«is_boolean/1»]
      """
  end

  laws "width", options: [maxRecDepth: 100_000] do
    termination_suffix &Unicode.width/3, ~LEAN"partial_fixpoint"

    law width_is_a_column_count(char),
      requires: is_integer(char),
      ensures: column_count?(Unicode.width(char)),
      proof: ~LEAN"""
      cases char <;> simp [«width_is_a_column_count:requires/1»] at requires
      rename_i n
      have table : ∀ i : Nat, i < 531 →
          (match Erlang.erlang.«element/2» (.integer ((i : Int) + 1))
              Elixir.MDExPure.Unicode.lynx_literal_zxdswmhc with
            | .ok (.tuple ⟨[.integer _, .integer _, .integer columns]⟩) => decide (0 ≤ columns ∧ columns ≤ 3)
            | _ => false) = true := by
        decide +kernel
      have search (fuel : Nat) : ∀ low high : Int, 0 ≤ low → high ≤ 530 → high + 1 - low ≤ fuel →
          ∃ columns : Int,
            Elixir.MDExPure.Unicode.«width/3» (.integer n) (.integer low) (.integer high) =
                .ok (.integer columns) ∧
              0 ≤ columns ∧ columns ≤ 3 := by
        induction fuel with
        | zero =>
          intro low high lowValid highValid measure
          have empty : high < low := by omega
          refine ⟨1, ?_, by omega, by omega⟩
          rw [Elixir.MDExPure.Unicode.«width/3».eq_def]
          simp [empty]
        | succ fuel ih =>
          intro low high lowValid highValid measure
          by_cases empty : high < low
          · refine ⟨1, ?_, by omega, by omega⟩
            rw [Elixir.MDExPure.Unicode.«width/3».eq_def]
            simp [empty]
          · have entry := table ((low + high) / 2).toNat (by omega)
            split at entry
            · rename_i first last columns returned
              have middle : ((((low + high) / 2).toNat : Nat) : Int) = (low + high) / 2 := by omega
              rw [middle] at returned
              simp at entry
              obtain ⟨lower, lowerReturned, lowerBounds⟩ :=
                ih low ((low + high) / 2 - 1) lowValid (by omega) (by omega)
              obtain ⟨upper, upperReturned, upperBounds⟩ :=
                ih ((low + high) / 2 + 1) high (by omega) highValid (by omega)
              rw [Elixir.MDExPure.Unicode.«width/3».eq_def]
              by_cases before : n < first
              · exact ⟨lower, by
                  simp [empty, show (0 : Int) ≤ low + high by omega, returned, before, lowerReturned],
                  lowerBounds⟩
              · by_cases after : last < n
                · exact ⟨upper, by
                    simp [empty, show (0 : Int) ≤ low + high by omega, returned, before, after, upperReturned],
                    upperBounds⟩
                · exact ⟨columns, by
                    simp [empty, show (0 : Int) ≤ low + high by omega, returned, before, after],
                    entry⟩
            · simp at entry
      obtain ⟨columns, found, atLeast, atMost⟩ := search 531 0 530 (by omega) (by omega) (by omega)
      by_cases low : 32 ≤ n <;> by_cases high : n < 127 <;>
        simp [«width_is_a_column_count:ensures/1», Elixir.MDExPure.Unicode.«width/1», low, high, found,
          «column_count?/1», Erlang.erlang.«is_integer/1», atLeast, atMost]
      """
  end
end
