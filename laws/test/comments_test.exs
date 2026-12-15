defmodule MDExPureLaws.CommentsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Parser.Comments

  def nil_or_after?(output, pos), do: output == nil or (is_integer(output) and output > pos)

  def nil_or_closer_inside?(output, line, offset),
    do: output == nil or (is_integer(output) and output >= offset and output + 2 <= byte_size(line))

  laws "inline_end" do
    termination_suffix &Comments.closer/2, ~LEAN"partial_fixpoint"

    law inline_end_is_after_its_start(input, pos),
      requires: is_binary(input) and is_integer(pos) and pos >= 0,
      ensures: nil_or_after?(Comments.inline_end(input, pos), pos),
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have ending (pos : Nat) :
          Elixir.MDExPure.Parser.Comments.«closer/2»
              (.bitstring ⟨([] : List UInt8).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos) =
            .ok (.atom "nil") ∨
          ∃ found : Nat, pos < found ∧
            Elixir.MDExPure.Parser.Comments.«closer/2»
                (.bitstring ⟨([] : List UInt8).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos) =
              .ok (.integer found) := by
        rw [Elixir.MDExPure.Parser.Comments.«closer/2».eq_def]
        simp only [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.extract_none,
          Lynx.Term.Bitstring.matchEnd_byte_nil]
        repeat' first
          | (simp only [Lynx.Except.guard_eq, Lynx.Except.tryWith_ok, Lynx.Term.true, Lynx.Term.false, pure,
              Except.pure])
          | split
          | (with_reducible exact .inl rfl)
          | (with_reducible exact .inl trivial)
      have loop (fuel : Nat) : ∀ (rest : List UInt8) (pos : Nat), rest.length ≤ fuel →
          (Elixir.MDExPure.Parser.Comments.«closer/2»
              (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos) =
            .ok (.atom "nil") ∨
          ∃ found : Nat, pos < found ∧
            Elixir.MDExPure.Parser.Comments.«closer/2»
                (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos) =
              .ok (.integer found)) := by
        induction fuel with
        | zero =>
          intro rest pos short
          have empty : rest = [] := List.eq_nil_of_length_eq_zero (by omega)
          subst empty
          exact ending pos
        | succ fuel ih =>
          intro rest pos short
          cases rest with
          | nil => exact ending pos
          | cons b rest =>
            have step : ((pos + 1 : Nat) : Int) = (pos : Int) + 1 := by omega
            have here : (Except.ok (Lynx.Term.integer ((pos : Int) + 1)) : Except Lynx.Exception Lynx.Term) =
                .ok (.atom "nil") ∨ ∃ found : Nat, pos < found ∧
                (Except.ok (Lynx.Term.integer ((pos : Int) + 1)) : Except Lynx.Exception Lynx.Term) =
                  .ok (.integer found) := .inr ⟨pos + 1, by omega, by rw [step]⟩
            have next := ih rest (pos + 1) (by simp at short; omega)
            rw [step] at next
            have one :
                Elixir.MDExPure.Parser.Comments.«closer/2»
                    (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                    (Lynx.Term.integer ((pos : Int) + 1)) =
                  .ok (.atom "nil") ∨
                ∃ found : Nat, pos < found ∧
                  Elixir.MDExPure.Parser.Comments.«closer/2»
                      (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                      (Lynx.Term.integer ((pos : Int) + 1)) =
                    .ok (.integer found) := by
              rcases next with none | ⟨f, fl, fr⟩
              · exact .inl none
              · exact .inr ⟨f, by omega, fr⟩
            rw [Elixir.MDExPure.Parser.Comments.«closer/2».eq_def]
            cases rest with
            | nil =>
              simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.matchInteger_byte_nil,
                Lynx.Term.Bitstring.extract_some, Lynx.Term.Bitstring.extract_none, tail,
                Lynx.Term.Bitstring.matchEnd_byte]
              repeat' first
                | (simp only [Lynx.Except.guard_eq, Lynx.Except.tryWith_ok, Lynx.Except.andAlso_ite,
                    Lynx.Except.orElse_ite, Erlang.erlang.«==/2», Erlang.erlang.«+/2_integers», Lynx.Term.true,
                    Lynx.Term.false, pure, Except.pure, bind, Except.bind])
                | split
                | (with_reducible exact .inl rfl)
                | (with_reducible exact .inl trivial)
                | (with_reducible exact here)
                | (with_reducible exact one)
            | cons c rest =>
              simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail,
                Lynx.Term.Bitstring.matchEnd_byte]
              repeat' first
                | (simp only [Lynx.Except.guard_eq, Lynx.Except.tryWith_ok, Lynx.Except.andAlso_true,
                    Lynx.Except.andAlso_ite, Lynx.Except.orElse_false, Lynx.Except.orElse_ite, Erlang.erlang.«==/2»,
                    Erlang.erlang.«+/2_integers», Lynx.Term.true, Lynx.Term.false, pure, Except.pure, bind,
                    Except.bind])
                | split
                | (with_reducible exact .inl rfl)
                | (with_reducible exact .inl trivial)
                | (with_reducible exact here)
                | (with_reducible exact one)
      cases input <;> simp [«inline_end_is_after_its_start:requires/2», Lynx.Except.andAlso] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        cases pos <;> simp at requires
        rename_i n
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        obtain ⟨start, rfl⟩ := Int.eq_ofNat_of_zero_le requires
        change «inline_end_is_after_its_start:ensures/2»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) = .ok Lynx.Term.true
        have result :
            Elixir.MDExPure.Parser.Comments.«inline_end/2»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) =
              .ok (.atom "nil") ∨
            ∃ found : Nat, start < found ∧
              Elixir.MDExPure.Parser.Comments.«inline_end/2»
                  (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) =
                .ok (.integer found) := by
          unfold Elixir.MDExPure.Parser.Comments.«inline_end/2»
          by_cases inside : start ≤ bytes.length
          · have skipped : Lynx.Term.Bitstring.matchBinary
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) 8 =
                  some (.bitstring ⟨(bytes.take start).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _),
                    .bitstring ⟨(bytes.drop start).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
              simp [Lynx.Term.Bitstring.matchBinary, Lynx.Term.Bitstring.bitSize, ByteArray.size]
              split
              · rename_i empty
                subst empty
                simp at inside
                omega
              · omega
            rw [skipped]
            have main := loop (bytes.drop start).length (bytes.drop start) start (by omega)
            simp only [Lynx.Term.Bitstring.extract_some, tail]
            repeat' first
              | (simp only [Lynx.Except.guard_eq, Lynx.Except.tryWith_ok, Lynx.Term.true, Lynx.Term.false, pure,
                  Except.pure, bind, Except.bind])
              | split
              | (with_reducible exact .inl rfl)
              | (with_reducible exact .inl trivial)
              | (with_reducible exact main)
          · have skipped : Lynx.Term.Bitstring.matchBinary
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) 8 = none := by
              simp [Lynx.Term.Bitstring.matchBinary, Lynx.Term.Bitstring.bitSize, ByteArray.size]
              split
              · rename_i empty
                subst empty
                simp at inside
                omega
              · omega
            left
            simp [skipped, pure, Except.pure]
        rcases result with none | ⟨found, after, returned⟩
        · simp [«inline_end_is_after_its_start:ensures/2», none, «nil_or_after?/2», Lynx.Except.orElse,
            Erlang.erlang.«==/2», Lynx.Term.true]
        · have ordered : compare (found : Int) (start : Int) = .gt := Int.compare_eq_gt.mpr (by omega)
          simp [«inline_end_is_after_its_start:ensures/2», returned, «nil_or_after?/2», Lynx.Except.orElse,
            Lynx.Except.andAlso, Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», ordered,
            Lynx.Term.true]
      """
  end

  laws "block_end" do
    law block_end_leaves_the_closer_inside(line, offset),
      requires: is_binary(line) and is_integer(offset) and offset >= 0,
      ensures: nil_or_closer_inside?(Comments.block_end(line, offset), line, offset),
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have single (bytes : List UInt8) (limit length : Nat)
          (found : Lynx.Binary.longest [[37, 37]] bytes limit = some length) : length = 2 ∧ 2 ≤ limit := by
        simp only [Lynx.Binary.longest, List.foldl] at found
        split at found
        · rename_i fits
          exact ⟨by simpa using found.symm, by simpa using fits.1⟩
        · simp at found
      have bounds (high : Nat) : ∀ (bytes : List UInt8) (offset index length : Nat),
          Lynx.Binary.find [[37, 37]] 0 high bytes offset = some (index, length) →
            index + 2 ≤ high ∧ length = 2 := by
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
                obtain ⟨two, fits⟩ := single _ _ _ matched
                exact ⟨by omega, two⟩
              · exact ih _ _ _ found
      have whole (bytes : List UInt8) :
          Erlang.binary.«match/2» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (Lynx.Term.bitstring ⟨#[37, 37]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok (.atom "nomatch") ∨
          ∃ index : Nat, index + 2 ≤ bytes.length ∧
            Erlang.binary.«match/2» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                (Lynx.Term.bitstring ⟨#[37, 37]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
              .ok (.tuple #[.integer index, .integer 2]) := by
        cases found : Lynx.Binary.find [[37, 37]] 0 bytes.length bytes 0 with
        | none =>
          left
          simp [Erlang.binary.«match/2», Erlang.binary.«match/3», Lynx.Binary.bytes?, Lynx.Binary.patterns?,
            Lynx.Term.properList?, Lynx.Binary.matchScope?, found]
        | some result =>
          obtain ⟨index, length⟩ := result
          obtain ⟨fits, rfl⟩ := bounds _ _ _ _ _ found
          right
          refine ⟨index, fits, ?_⟩
          simp [Erlang.binary.«match/2», Erlang.binary.«match/3», Lynx.Binary.bytes?, Lynx.Binary.patterns?,
            Lynx.Term.properList?, Lynx.Binary.matchScope?, found]
      cases line <;> simp [«block_end_leaves_the_closer_inside:requires/2», Lynx.Except.andAlso] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        cases offset <;> simp at requires
        rename_i n
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        obtain ⟨start, rfl⟩ := Int.eq_ofNat_of_zero_le requires
        change «block_end_leaves_the_closer_inside:ensures/2»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) = .ok Lynx.Term.true
        have result :
            Elixir.MDExPure.Parser.Comments.«block_end/2»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) =
              .ok (.atom "nil") ∨
            ∃ found : Nat, start ≤ found ∧ found + 2 ≤ bytes.length ∧
              Elixir.MDExPure.Parser.Comments.«block_end/2»
                  (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) =
                .ok (.integer found) := by
          unfold Elixir.MDExPure.Parser.Comments.«block_end/2»
          by_cases inside : start ≤ bytes.length
          · have skipped : Lynx.Term.Bitstring.matchBinary
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) 8 =
                  some (.bitstring ⟨(bytes.take start).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _),
                    .bitstring ⟨(bytes.drop start).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
              simp [Lynx.Term.Bitstring.matchBinary, Lynx.Term.Bitstring.bitSize, ByteArray.size]
              split
              · rename_i empty
                subst empty
                simp at inside
                omega
              · omega
            rw [skipped]
            simp only [Lynx.Term.Bitstring.extract_some, tail]
            rcases whole (bytes.drop start) with absent | ⟨index, fits, found⟩
            · left
              simp [absent, pure, Except.pure]
            · right
              refine ⟨start + index, by omega, by simp at fits; omega, ?_⟩
              simp [found, pure, Except.pure, Erlang.erlang.«+/2_integers»]
          · have skipped : Lynx.Term.Bitstring.matchBinary
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) 8 = none := by
              simp [Lynx.Term.Bitstring.matchBinary, Lynx.Term.Bitstring.bitSize, ByteArray.size]
              split
              · rename_i empty
                subst empty
                simp at inside
                omega
              · omega
            left
            simp [skipped, pure, Except.pure]
        rcases result with none | ⟨found, from_start, fits, returned⟩
        · simp [«block_end_leaves_the_closer_inside:ensures/2», none, «nil_or_closer_inside?/3», Lynx.Except.orElse,
            Erlang.erlang.«==/2», Lynx.Term.true]
        · have lower : (compare (found : Int) (start : Int)).isGE = true := by
            rcases Nat.lt_or_ge start found with lt | ge
            · rw [Int.compare_eq_gt.mpr (by omega)]
              rfl
            · have same : (found : Int) = start := by omega
              rw [same]
              simp
          have upper : (compare ((found : Int) + 2) (bytes.length : Int)).isLE = true := by
            rcases Nat.lt_or_ge (found + 2) bytes.length with lt | ge
            · rw [Int.compare_eq_lt.mpr (by omega)]
              rfl
            · have same : (found : Int) + 2 = bytes.length := by omega
              rw [same]
              simp
          simp [«block_end_leaves_the_closer_inside:ensures/2», returned, «nil_or_closer_inside?/3», Lynx.Except.orElse,
            Lynx.Except.andAlso, Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
            Erlang.erlang.«=</2», Erlang.erlang.«+/2_integers», Erlang.erlang.«byte_size/1», ByteArray.size,
            Lynx.Term.true, lower, upper]
      """
  end
end
