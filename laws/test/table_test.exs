defmodule MDExPureLaws.TableTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Parser.Table

  def no_longer?({output, pipes}, input), do: is_binary(output) and byte_size(output) <= byte_size(input) and is_list(pipes)

  laws "unescape_pipes" do
    termination_suffix &Table.unescape_pipes/7, ~LEAN"partial_fixpoint"

    law unescape_pipes_is_no_longer(input),
      requires: is_binary(input),
      ensures: no_longer?(Table.unescape_pipes(input), input),
      proof: ~LEAN"""
      have single (bytes : List UInt8) (limit length : Nat)
          (found : Lynx.Binary.longest [[92]] bytes limit = some length) : length = 1 := by
        simp only [Lynx.Binary.longest, List.foldl] at found
        split at found
        · simpa using found.symm
        · simp at found
      have bounds (low high : Nat) : ∀ (bytes : List UInt8) (offset index length : Nat),
          Lynx.Binary.find [[92]] low high bytes offset = some (index, length) →
            low ≤ index ∧ index < high ∧ length = 1 := by
        intro bytes
        induction bytes with
        | nil =>
          intro offset index length found
          simp [Lynx.Binary.find] at found
        | cons b rest ih =>
          intro offset index length found
          rw [Lynx.Binary.find] at found
          split at found
          · simp at found
          · split at found
            · exact ih _ _ _ found
            · split at found
              · rename_i matched
                simp only [Option.some.injEq, Prod.mk.injEq] at found
                obtain ⟨rfl, rfl⟩ := found
                exact ⟨by omega, by omega, single _ _ _ matched⟩
              · exact ih _ _ _ found
      have inScope (bytes : List UInt8) (pos : Nat) (inside : pos < bytes.length) :
          Erlang.binary.«match/3» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (Lynx.Term.bitstring ⟨#[92]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (Lynx.Term.list [Lynx.Term.tuple #[Lynx.Term.atom "scope",
                Lynx.Term.tuple #[.integer pos, .integer ((bytes.length : Int) - pos)]]]) =
            .ok (.atom "nomatch") ∨
          ∃ index : Nat, pos ≤ index ∧ index < bytes.length ∧
            Erlang.binary.«match/3» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                (Lynx.Term.bitstring ⟨#[92]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                (Lynx.Term.list [Lynx.Term.tuple #[Lynx.Term.atom "scope",
                  Lynx.Term.tuple #[.integer pos, .integer ((bytes.length : Int) - pos)]]]) =
              .ok (.tuple #[.integer index, .integer 1]) := by
        have sum : (pos : Int) + ((bytes.length : Int) - pos) = bytes.length := by omega
        have low : min (pos : Int) bytes.length = pos := by omega
        have high : max (pos : Int) bytes.length = bytes.length := by omega
        have nonneg : (0 : Int) ≤ pos := by omega
        cases found : Lynx.Binary.find [[92]] pos bytes.length bytes 0 with
        | none =>
          left
          simp [Erlang.binary.«match/3», Lynx.Binary.bytes?, Lynx.Binary.patterns?, Lynx.Term.properList?,
            Lynx.Binary.matchScope?, Lynx.Binary.scope?, sum, low, high, nonneg, found]
        | some result =>
          obtain ⟨index, length⟩ := result
          obtain ⟨lower, upper, rfl⟩ := bounds _ _ _ _ _ _ found
          right
          refine ⟨index, lower, upper, ?_⟩
          simp [Erlang.binary.«match/3», Lynx.Binary.bytes?, Lynx.Binary.patterns?, Lynx.Term.properList?,
            Lynx.Binary.matchScope?, Lynx.Binary.scope?, sum, low, high, nonneg, found]
      have reversed (pipes : List Lynx.Term) : ∃ result : List Lynx.Term,
          Erlang.lists.«reverse/1» (Lynx.Term.list pipes) = .ok (Lynx.Term.list result) := by
        match pipes with
        | [] => exact ⟨[], by simp [Erlang.lists.«reverse/1», pure, Except.pure]⟩
        | [a] => exact ⟨[a], by simp [Erlang.lists.«reverse/1», pure, Except.pure]⟩
        | [a, b] => exact ⟨[b, a], by simp [Erlang.lists.«reverse/1», pure, Except.pure]⟩
        | a :: b :: c :: rest =>
          refine ⟨(c :: rest).reverse ++ [b, a], ?_⟩
          have := Erlang.lists.«reverse/2_lists» (c :: rest) [b, a]
          simpa [Erlang.lists.«reverse/1»] using this
      have part (bytes : List UInt8) (start stop : Nat) (ordered : start ≤ stop) (within : stop ≤ bytes.length) :
          Erlang.erlang.«binary_part/3» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (.integer start) (.integer ((stop : Int) - start)) =
            .ok (.bitstring ((ByteArray.mk bytes.toArray).extract start stop) 0
              (Lynx.Term.Bitstring.valid_aligned _)) := by
        have nonneg : ¬ ((stop : Int) - start < 0) := by omega
        have first : (0 : Int) ≤ start := by omega
        have sum : (start : Int) + ((stop : Int) - start) = stop := by omega
        have fits : (stop : Int) ≤ bytes.length := by omega
        have increasing : (start : Int) ≤ stop := by omega
        simp [Erlang.erlang.«binary_part/3», ByteArray.size, nonneg, first, sum, fits, increasing]
      have remainder (bytes : List UInt8) (offset : Nat) (within : offset ≤ bytes.length) : ∃ out : ByteArray,
          Elixir.MDExPure.Parser.Table.«rest/2»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer offset) =
            .ok (.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
          out.size = bytes.length - offset := by
        by_cases atEnd : bytes.length ≤ offset
        · refine ⟨⟨#[]⟩, ?_, by simp [ByteArray.size]; omega⟩
          have past : (bytes.length : Int) ≤ offset := by omega
          simp [Elixir.MDExPure.Parser.Table.«rest/2», Erlang.erlang.«byte_size/1», ByteArray.size, past, pure,
            Except.pure, Lynx.Term.true]
        · refine ⟨(ByteArray.mk bytes.toArray).extract offset bytes.length, ?_, by simp [ByteArray.size]⟩
          have before : ¬ (bytes.length : Int) ≤ offset := by omega
          have whole := part bytes offset bytes.length (by omega) (by omega)
          simp [Elixir.MDExPure.Parser.Table.«rest/2», Erlang.erlang.«byte_size/1», ByteArray.size, before, pure,
            Except.pure, Lynx.Term.false, whole]
      have finish (bytes : List UInt8) (pos offset : Nat) (acc : Lynx.Term) (flat : ByteArray) (size : Int)
          (pipes : List Lynx.Term) (done : bytes.length ≤ pos) (within : offset ≤ bytes.length)
          (flattened : Erlang.erlang.«iolist_to_binary/1» acc =
            .ok (.bitstring flat 0 (Lynx.Term.Bitstring.valid_aligned _)))
          (bounded : flat.size ≤ offset) : ∃ (out : ByteArray) (result : List Lynx.Term),
          Elixir.MDExPure.Parser.Table.«unescape_pipes/7»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer bytes.length)
              (.integer pos) (.integer offset) acc (.integer size) (Lynx.Term.list pipes) =
            .ok (.tuple #[.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _), Lynx.Term.list result]) ∧
          out.size ≤ bytes.length := by
        obtain ⟨tailBytes, restReturned, restSize⟩ := remainder bytes offset within
        obtain ⟨result, reversedReturned⟩ := reversed pipes
        have joined := Erlang.erlang.iolist_to_binary_join acc _ flat tailBytes flattened
          (Erlang.erlang.iolist_to_binary_binary tailBytes)
        refine ⟨flat ++ tailBytes, result, ?_, by rw [ByteArray.size_append]; omega⟩
        rw [Elixir.MDExPure.Parser.Table.«unescape_pipes/7».eq_def]
        have notLess : ¬ ((pos : Int) < bytes.length) := by omega
        simp [notLess, restReturned, joined, reversedReturned, pure, Except.pure, Lynx.Term.false]
      have loop (bytes : List UInt8) (fuel : Nat) : ∀ (pos offset : Nat) (acc : Lynx.Term) (flat : ByteArray)
          (size : Int) (pipes : List Lynx.Term),
          bytes.length + 1 - pos ≤ fuel → offset ≤ pos → offset ≤ bytes.length →
          Erlang.erlang.«iolist_to_binary/1» acc =
            .ok (.bitstring flat 0 (Lynx.Term.Bitstring.valid_aligned _)) →
          flat.size ≤ offset →
          ∃ (out : ByteArray) (result : List Lynx.Term),
            Elixir.MDExPure.Parser.Table.«unescape_pipes/7»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer bytes.length)
                (.integer pos) (.integer offset) acc (.integer size) (Lynx.Term.list pipes) =
              .ok (.tuple #[.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _), Lynx.Term.list result]) ∧
            out.size ≤ bytes.length := by
        induction fuel with
        | zero =>
          intro pos offset acc flat size pipes short _ within flattened bounded
          exact finish bytes pos offset acc flat size pipes (by omega) within flattened bounded
        | succ fuel ih =>
          intro pos offset acc flat size pipes short behind within flattened bounded
          by_cases done : bytes.length ≤ pos
          · exact finish bytes pos offset acc flat size pipes done within flattened bounded
          · have less : (pos : Int) < bytes.length := by omega
            rw [Elixir.MDExPure.Parser.Table.«unescape_pipes/7».eq_def]
            rcases inScope bytes pos (by omega) with absent | ⟨index, lower, upper, found⟩
            · simpa [less, absent, Lynx.Term.true, bind, Except.bind] using
                ih bytes.length offset acc flat size pipes (by omega) (by omega) within flattened bounded
            · by_cases next : index + 1 < bytes.length
              · have nextLess : (index : Int) + 1 < bytes.length := by omega
                have atNext := Erlang.binary.at_binary bytes (index + 1) next
                push_cast at atNext
                by_cases pipe : ((bytes[index + 1].toNat : Nat) : Int) = 124
                · have piece := part bytes offset index (by omega) (by omega)
                  have joined := Erlang.erlang.iolist_to_binary_join acc _ flat _ flattened
                    (Erlang.erlang.iolist_to_binary_binary ((ByteArray.mk bytes.toArray).extract offset index))
                  have grown : (flat ++ (ByteArray.mk bytes.toArray).extract offset index).size ≤ index + 1 := by
                    have whole : (ByteArray.mk bytes.toArray).size = bytes.length := by simp [ByteArray.size]
                    rw [ByteArray.size_append, ByteArray.size_extract, whole]
                    omega
                  simpa [less, found, nextLess, atNext, pipe, piece, Lynx.Term.true, Lynx.Term.false, bind,
                    Except.bind, Lynx.Except.andAlso] using
                    ih (index + 2) (index + 1) _ _ (size + index - offset)
                      (.integer (size + index - offset) :: pipes) (by omega) (by omega) (by omega) joined grown
                · simpa [less, found, nextLess, atNext, pipe, Lynx.Term.true, Lynx.Term.false, bind, Except.bind,
                    Lynx.Except.andAlso] using
                    ih (index + 2) offset acc flat size pipes (by omega) (by omega) within flattened bounded
              · have notNext : ¬ ((index : Int) + 1 < bytes.length) := by omega
                simpa [less, found, notNext, Lynx.Term.true, Lynx.Term.false, bind, Except.bind,
                  Lynx.Except.andAlso] using
                  ih (index + 2) offset acc flat size pipes (by omega) (by omega) within flattened bounded
      cases input <;> simp [«unescape_pipes_is_no_longer:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «unescape_pipes_is_no_longer:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        have inputSize : (ByteArray.mk bytes.toArray).size = bytes.length := by simp [ByteArray.size]
        have judged (out : ByteArray) (result : List Lynx.Term) (short : out.size ≤ bytes.length) :
            «no_longer?/2» (.tuple #[.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _), Lynx.Term.list result])
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true := by
          have shorter : (out.size : Int) ≤ bytes.length := by omega
          cases result <;>
            simp [«no_longer?/2», Erlang.erlang.«is_binary/1», Erlang.erlang.«byte_size/1», inputSize, shorter,
              Lynx.Except.andAlso, Erlang.erlang.«is_list/1», Lynx.Term.true]
        obtain ⟨found, matched⟩ : ∃ found : Lynx.Term,
            Erlang.binary.«match/2» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (Lynx.Term.bitstring ⟨#[92, 124]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok found := by
          simp only [Erlang.binary.«match/2», Erlang.binary.«match/3», Lynx.Binary.bytes?,
            Lynx.Binary.patterns?, Lynx.Term.properList?, Lynx.Binary.matchScope?]
          split <;> exact ⟨_, rfl⟩
        suffices returned : ∃ (out : ByteArray) (result : List Lynx.Term),
            Elixir.MDExPure.Parser.Table.«unescape_pipes/1»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
              .ok (.tuple #[.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _), Lynx.Term.list result]) ∧
            out.size ≤ bytes.length by
          obtain ⟨out, result, returned, short⟩ := returned
          simp only [«unescape_pipes_is_no_longer:ensures/1», returned, bind, Except.bind]
          exact judged out result short
        simp only [Elixir.MDExPure.Parser.Table.«unescape_pipes/1», matched, bind, Except.bind]
        split
        · refine ⟨ByteArray.mk bytes.toArray, [], ?_, by omega⟩
          simp [pure, Except.pure]
        · simp only [Erlang.erlang.«byte_size/1», inputSize]
          simpa using loop bytes (bytes.length + 1) 0 0 .nil ⟨#[]⟩ 0 [] (by omega) (by omega) (by omega)
            Erlang.erlang.iolist_to_binary_nil (by simp [ByteArray.size])
      """
  end
end
