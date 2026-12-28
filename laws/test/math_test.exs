defmodule MDExPureLaws.MathTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Parser.Math
  alias MDExPure.Strings

  def boolean_and_two_bytes_when_true?(fence, line), do: fence == false or (fence == true and byte_size(line) >= 2)

  def nil_or_from?(found, pos), do: found == nil or (is_integer(found) and found >= pos)

  def nil_or_after?(found, pos), do: found == nil or (is_integer(found) and found > pos)

  laws "block_fence?" do
    termination_suffix &Strings.blank?/1, ~LEAN"partial_fixpoint"

    law block_fence_is_boolean_and_two_bytes_when_true(line, fence),
      requires: is_binary(line) and is_binary(fence),
      ensures: boolean_and_two_bytes_when_true?(Math.block_fence?(line, fence), line),
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have member (value : Lynx.Term) (candidates : List Lynx.Term) :
          value.isMember candidates = .atom "true" ∨ value.isMember candidates = .atom "false" := by
        induction candidates with
        | nil => simp
        | cons candidate candidates ih =>
          simp only [Lynx.Term.isMember]
          split
          · exact .inl rfl
          · exact ih
      have blank (bytes : List UInt8) :
          Elixir.MDExPure.Strings.«blank?/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.atom "true") ∨
          Elixir.MDExPure.Strings.«blank?/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.atom "false") := by
        induction bytes with
        | nil =>
          rw [Elixir.MDExPure.Strings.«blank?/1».eq_def]
          simp only [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.extract_none,
            Erlang.erlang.«==/2», Lynx.Term.true, Lynx.Term.false]
          split
          · exact .inl rfl
          · exact .inr rfl
        | cons b bytes ih =>
          rw [Elixir.MDExPure.Strings.«blank?/1».eq_def]
          simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
          rcases member (.integer b.toNat) [.integer 32, .integer 9, .integer 10, .integer 13] with
            space | other
          · simpa [space] using ih
          · simp only [other, Erlang.erlang.«==/2», Lynx.Term.true, Lynx.Term.false]
            simp
            exact Classical.em _
      cases line <;> simp [«block_fence_is_boolean_and_two_bytes_when_true:requires/2»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «block_fence_is_boolean_and_two_bytes_when_true:ensures/2»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) fence = .ok Lynx.Term.true
        have refused (term : Lynx.Term) :
            «boolean_and_two_bytes_when_true?/2» (.atom "false") term = .ok Lynx.Term.true := by
          simp [«boolean_and_two_bytes_when_true?/2», Lynx.Except.orElse, Erlang.erlang.«==/2», Lynx.Term.true]
        match bytes with
        | [] =>
          simp [«block_fence_is_boolean_and_two_bytes_when_true:ensures/2»,
            Elixir.MDExPure.Parser.Math.«block_fence?/2», Lynx.Term.Bitstring.matchInteger_byte_nil, pure,
            Except.pure, refused]
        | [a] =>
          simp [«block_fence_is_boolean_and_two_bytes_when_true:ensures/2»,
            Elixir.MDExPure.Parser.Math.«block_fence?/2», Lynx.Term.Bitstring.matchInteger_byte,
            Lynx.Term.Bitstring.matchInteger_byte_nil, pure, Except.pure, refused]
        | a :: b :: rest =>
          simp only [«block_fence_is_boolean_and_two_bytes_when_true:ensures/2»,
            Elixir.MDExPure.Parser.Math.«block_fence?/2», Lynx.Term.Bitstring.matchInteger_byte,
            Lynx.Term.Bitstring.extract_some, tail]
          have accepted : (do
              let found ← Elixir.MDExPure.Strings.«blank?/1»
                (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              «boolean_and_two_bytes_when_true?/2» found
                (.bitstring ⟨(a :: b :: rest).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))) =
              .ok Lynx.Term.true := by
            rcases blank rest with yes | no
            · have size : (2 : Int) ≤ (rest.length : Int) + 1 + 1 := by omega
              simp [yes, «boolean_and_two_bytes_when_true?/2», Lynx.Except.orElse, Lynx.Except.andAlso,
                Erlang.erlang.«==/2», Erlang.erlang.«byte_size/1», ByteArray.size, size, Lynx.Term.true]
            · simp [no, refused]
          obtain ⟨_, binary⟩ := requires
          cases fence <;> simp [Erlang.erlang.«is_binary/1»] at binary
          rename_i storage last valid
          rcases last with ⟨last, lastLt⟩
          cases last with
          | succ last => simp at binary
          | zero =>
            obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
              ⟨storage.data.toList, by simp⟩
            match bytes with
            | [] => simp [Lynx.Term.Bitstring.matchInteger_byte_nil, pure, Except.pure, refused]
            | [c] =>
              simp [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.matchInteger_byte_nil, pure,
                Except.pure, refused]
            | [c, d] =>
              simp [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.matchEnd_byte_nil,
                Erlang.erlang.«=:=/2», Erlang.erlang.«and/2», Lynx.Except.guard, pure, Except.pure]
              by_cases first : (c.toNat : Int) = a.toNat <;> by_cases second : (d.toNat : Int) = b.toNat <;>
                simp only [first, second] <;> simp [refused, accepted]
            | c :: d :: e :: more =>
              simp [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.matchEnd_byte, pure, Except.pure,
                refused]
      """
  end

  laws "closing_latex" do
    termination_suffix &Math.closing_latex/3, ~LEAN"partial_fixpoint"

    law closing_latex_is_nil_or_from_pos(input, pos, closing),
      requires: is_binary(input) and is_integer(pos) and pos >= 0,
      ensures: nil_or_from?(Math.closing_latex(input, pos, closing), pos),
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
      have loop (bytes : List UInt8) (closing : Lynx.Term) (fuel : Nat) : ∀ pos : Nat,
          bytes.length + 2 - pos ≤ fuel →
          Elixir.MDExPure.Parser.Math.«closing_latex/3»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos) closing =
            .ok (.atom "nil") ∨
          ∃ found : Nat, pos ≤ found ∧
            Elixir.MDExPure.Parser.Math.«closing_latex/3»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos) closing =
              .ok (.integer found) := by
        induction fuel with
        | zero =>
          intro pos short
          left
          rw [Elixir.MDExPure.Parser.Math.«closing_latex/3».eq_def]
          have past : (bytes.length : Int) ≤ pos := by omega
          simp [Erlang.erlang.«byte_size/1», ByteArray.size, past, pure, Except.pure, Lynx.Term.true]
        | succ fuel ih =>
          intro pos short
          by_cases done : bytes.length ≤ pos
          · left
            rw [Elixir.MDExPure.Parser.Math.«closing_latex/3».eq_def]
            have past : (bytes.length : Int) ≤ pos := by omega
            simp [Erlang.erlang.«byte_size/1», ByteArray.size, past, pure, Except.pure, Lynx.Term.true]
          · have before : ¬ (bytes.length : Int) ≤ pos := by omega
            rw [Elixir.MDExPure.Parser.Math.«closing_latex/3».eq_def]
            rcases inScope bytes pos (by omega) with absent | ⟨index, lower, upper, found⟩
            · left
              simp [Erlang.erlang.«byte_size/1», ByteArray.size, before, absent, pure, Except.pure, Lynx.Term.false]
            · simp [Erlang.erlang.«byte_size/1», ByteArray.size, before, found, pure, Except.pure, Lynx.Term.false]
              have next := ih (index + 2) (by omega)
              have step : ((index + 2 : Nat) : Int) = (index : Int) + 2 := by omega
              rw [step] at next
              generalize Elixir.MDExPure.Parser.Math.«closing_latex/3» _ (Lynx.Term.integer ((index : Int) + 2)) closing =
                later at next ⊢
              have here : (Except.ok (Lynx.Term.integer (index : Int)) : Except Lynx.Exception Lynx.Term) =
                  .ok (.atom "nil") ∨ ∃ found : Nat, pos ≤ found ∧
                  (Except.ok (Lynx.Term.integer (index : Int)) : Except Lynx.Exception Lynx.Term) =
                    .ok (.integer found) := .inr ⟨index, lower, rfl⟩
              have there : later = .ok (.atom "nil") ∨ ∃ found : Nat, pos ≤ found ∧ later = .ok (.integer found) := by
                rcases next with none | ⟨f, fl, fr⟩
                · exact .inl none
                · exact .inr ⟨f, by omega, fr⟩
              unfold Lynx.Term.Bitstring.extract
              simp only [Erlang.erlang.«=:=/2», Lynx.Except.tryWith_ok]
              repeat' split
              all_goals first | exact here | exact there
      cases input <;> simp [«closing_latex_is_nil_or_from_pos:requires/3», Lynx.Except.andAlso] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        cases pos <;> simp at requires
        rename_i n
        by_cases nonneg : 0 ≤ n
        · obtain ⟨start, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
          obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
            ⟨storage.data.toList, by simp⟩
          change «closing_latex_is_nil_or_from_pos:ensures/3»
            (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) closing =
              .ok Lynx.Term.true
          rcases loop bytes closing (bytes.length + 2) start (by omega) with none | ⟨found, from_start, returned⟩
          · simp [«closing_latex_is_nil_or_from_pos:ensures/3», none, «nil_or_from?/2», Lynx.Except.orElse,
              Erlang.erlang.«==/2», Lynx.Term.true]
          · have ordered : (start : Int) ≤ found := by omega
            simp [«closing_latex_is_nil_or_from_pos:ensures/3», returned, «nil_or_from?/2», Lynx.Except.orElse,
              Lynx.Except.andAlso, Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1», ordered, Lynx.Term.true]
        · simp [nonneg] at requires
      """
  end

  laws "closing_dollar" do
    termination_suffix &Math.closing_dollar/4, ~LEAN"partial_fixpoint"
    termination_suffix &Math.closing_dollar_at/5, ~LEAN"partial_fixpoint"
    termination_suffix &Math.odd_backslashes?/4, ~LEAN"partial_fixpoint"

    law closing_dollar_is_nil_or_after_pos(input, pos, open),
      requires: is_binary(input) and is_integer(pos) and pos >= 1 and pos <= byte_size(input),
      ensures: nil_or_after?(Math.closing_dollar(input, pos, open), pos),
      proof: ~LEAN"""
      have single (bytes : List UInt8) (limit length : Nat)
          (found : Lynx.Binary.longest [[36]] bytes limit = some length) : length = 1 := by
        simp only [Lynx.Binary.longest, List.foldl] at found
        split at found
        · simpa using found.symm
        · simp at found
      have bounds (low high : Nat) : ∀ (bytes : List UInt8) (offset index length : Nat),
          Lynx.Binary.find [[36]] low high bytes offset = some (index, length) →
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
      have inScope (bytes : List UInt8) (pos : Nat) (inside : pos ≤ bytes.length) :
          Erlang.binary.«match/3» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (Lynx.Term.bitstring ⟨#[36]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (Lynx.Term.list [Lynx.Term.tuple #[Lynx.Term.atom "scope",
                Lynx.Term.tuple #[.integer pos, .integer ((bytes.length : Int) - pos)]]]) =
            .ok (.atom "nomatch") ∨
          ∃ index : Nat, pos ≤ index ∧ index < bytes.length ∧
            Erlang.binary.«match/3» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                (Lynx.Term.bitstring ⟨#[36]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                (Lynx.Term.list [Lynx.Term.tuple #[Lynx.Term.atom "scope",
                  Lynx.Term.tuple #[.integer pos, .integer ((bytes.length : Int) - pos)]]]) =
              .ok (.tuple #[.integer index, .integer 1]) := by
        have sum : (pos : Int) + ((bytes.length : Int) - pos) = bytes.length := by omega
        have low : min (pos : Int) bytes.length = pos := by omega
        have high : max (pos : Int) bytes.length = bytes.length := by omega
        have nonneg : (0 : Int) ≤ pos := by omega
        cases found : Lynx.Binary.find [[36]] pos bytes.length bytes 0 with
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
      have odd (bytes : List UInt8) (start : Nat) : ∀ (pos : Nat) (flag : Lynx.Term), pos ≤ bytes.length →
          (flag = .atom "true" ∨ flag = .atom "false") →
          (Elixir.MDExPure.Parser.Math.«odd_backslashes?/4»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) (.integer pos) flag =
            .ok (.atom "true") ∨
          Elixir.MDExPure.Parser.Math.«odd_backslashes?/4»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) (.integer pos) flag =
            .ok (.atom "false")) := by
        intro pos
        induction pos with
        | zero =>
          intro flag _ boolean
          rw [Elixir.MDExPure.Parser.Math.«odd_backslashes?/4».eq_def]
          have le : (0 : Int) ≤ start := by omega
          rcases boolean with rfl | rfl <;> simp [le, pure, Except.pure, Lynx.Term.true]
        | succ pos ih =>
          intro flag within boolean
          rw [Elixir.MDExPure.Parser.Math.«odd_backslashes?/4».eq_def]
          by_cases le : pos + 1 ≤ start
          · have le' : ((pos : Int) + 1) ≤ start := by omega
            rcases boolean with rfl | rfl <;> simp [le', pure, Except.pure, Lynx.Term.true]
          · have gt : ¬ ((pos : Int) + 1) ≤ start := by omega
            have previous : ((pos : Int) + 1) - 1 = pos := by omega
            have byte := Erlang.binary.at_binary bytes pos (by omega)
            simp [gt, previous, byte, Lynx.Term.false, pure, Except.pure]
            split
            · rcases boolean with rfl | rfl
              · simpa [Erlang.erlang.«not/1», Lynx.Term.false] using ih (.atom "false") (by omega) (.inr rfl)
              · simpa [Erlang.erlang.«not/1», Lynx.Term.true] using ih (.atom "true") (by omega) (.inl rfl)
            · rcases boolean with rfl | rfl <;> simp
      have loop (bytes : List UInt8) (start : Nat) (opened : Lynx.Term) (fuel : Nat) : ∀ pos : Nat,
          bytes.length + 1 - pos ≤ fuel → 1 ≤ pos → pos ≤ bytes.length →
          (Elixir.MDExPure.Parser.Math.«closing_dollar/4»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) (.integer pos) opened =
            .ok (.atom "nil") ∨
          ∃ found : Nat, pos < found ∧
            Elixir.MDExPure.Parser.Math.«closing_dollar/4»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) (.integer pos) opened =
              .ok (.integer found)) := by
        induction fuel with
        | zero =>
          intro pos short _ within
          omega
        | succ fuel ih =>
          intro pos short positive within
          rw [Elixir.MDExPure.Parser.Math.«closing_dollar/4».eq_def]
          rcases inScope bytes pos within with absent | ⟨index, lower, upper, found⟩
          · left
            simp [Erlang.erlang.«byte_size/1», ByteArray.size, absent, pure, Except.pure]
          · have previous : (index : Int) - 1 = ((index - 1 : Nat) : Int) := by omega
            have byte := Erlang.binary.at_binary bytes (index - 1) (by omega)
            simp only [Erlang.erlang.«byte_size/1», ByteArray.size, List.size_toArray, found, bind, Except.bind,
              Erlang.erlang.«-/2_integers», previous, byte]
            rw [Elixir.MDExPure.Parser.Math.«closing_dollar_at/5».eq_def]
            have next := ih (index + 1) (by omega) (by omega) (by omega)
            have step : ((index + 1 : Nat) : Int) = (index : Int) + 1 := by omega
            rw [step] at next
            have one : (Except.ok (Lynx.Term.integer ((index : Int) + 1)) : Except Lynx.Exception Lynx.Term) =
                .ok (.atom "nil") ∨ ∃ found : Nat, pos < found ∧
                (Except.ok (Lynx.Term.integer ((index : Int) + 1)) : Except Lynx.Exception Lynx.Term) =
                  .ok (.integer found) := .inr ⟨index + 1, by omega, by simp⟩
            have two : (Except.ok (Lynx.Term.integer ((index : Int) + 2)) : Except Lynx.Exception Lynx.Term) =
                .ok (.atom "nil") ∨ ∃ found : Nat, pos < found ∧
                (Except.ok (Lynx.Term.integer ((index : Int) + 2)) : Except Lynx.Exception Lynx.Term) =
                  .ok (.integer found) := .inr ⟨index + 2, by omega, by simp⟩
            rcases odd bytes start index (.atom "false") (by omega) (.inr rfl) with escaped | free
            · simp [escaped, pure, Except.pure]
              generalize Elixir.MDExPure.Parser.Math.«closing_dollar/4» _ _ (Lynx.Term.integer ((index : Int) + 1)) opened =
                later at next ⊢
              have there : later = .ok (.atom "nil") ∨ ∃ found : Nat, pos < found ∧ later = .ok (.integer found) := by
                rcases next with none | ⟨f, fl, fr⟩
                · exact .inl none
                · exact .inr ⟨f, by omega, fr⟩
              repeat' first
                | (with_reducible exact .inl rfl)
                | (with_reducible exact there)
                | split
            · simp [free, pure, Except.pure]
              generalize Elixir.MDExPure.Parser.Math.«closing_dollar/4» _ _ (Lynx.Term.integer ((index : Int) + 1)) opened =
                later at next ⊢
              have there : later = .ok (.atom "nil") ∨ ∃ found : Nat, pos < found ∧ later = .ok (.integer found) := by
                rcases next with none | ⟨f, fl, fr⟩
                · exact .inl none
                · exact .inr ⟨f, by omega, fr⟩
              unfold Lynx.Term.Bitstring.extract
              repeat' first
                | (simp only [Lynx.Except.tryWith_ok, Lynx.Except.andAlso_true, Lynx.Except.andAlso_false,
                    Lynx.Except.andAlso_ite, Erlang.erlang.«==/2», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
                    Lynx.Term.true, Lynx.Term.false])
                | (unfold Erlang.erlang.«is_integer/1»)
                | split
                | (with_reducible exact .inl rfl)
                | (with_reducible exact .inl trivial)
                | (with_reducible exact there)
                | (with_reducible exact one)
                | (with_reducible exact two)
      cases input <;> simp [«closing_dollar_is_nil_or_after_pos:requires/3», Lynx.Except.andAlso] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        cases pos <;> simp at requires
        rename_i n
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        by_cases positive : 1 ≤ n
        · obtain ⟨start, rfl⟩ := Int.eq_ofNat_of_zero_le (by omega : 0 ≤ n)
          simp [positive, Erlang.erlang.«byte_size/1», Erlang.erlang.«=</2», ByteArray.size] at requires
          have within : start ≤ bytes.length := by
            apply Nat.le_of_not_lt
            intro beyond
            exact requires (Int.compare_eq_gt.mpr (by omega))
          change «closing_dollar_is_nil_or_after_pos:ensures/3»
            (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) «open» =
              .ok Lynx.Term.true
          have main := loop bytes start «open» (bytes.length + 1) start (by omega) (by omega) (by omega)
          have result :
              Elixir.MDExPure.Parser.Math.«closing_dollar/3»
                  (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) «open» =
                .ok (.atom "nil") ∨
              ∃ found : Nat, start < found ∧
                Elixir.MDExPure.Parser.Math.«closing_dollar/3»
                    (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) «open» =
                  .ok (.integer found) := by
            unfold Elixir.MDExPure.Parser.Math.«closing_dollar/3»
            unfold Lynx.Term.Bitstring.extract
            repeat' first
              | (simp only [Lynx.Except.tryWith_ok, Lynx.Except.andAlso_ite, Lynx.Except.orElse_ite,
                  Lynx.Except.guard_eq, Erlang.erlang.«==/2», Lynx.Term.true, Lynx.Term.false,
                  pure, Except.pure])
              | split
              | (with_reducible exact .inl rfl)
              | (with_reducible exact .inl trivial)
              | (with_reducible exact main)
          rcases result with none | ⟨found, after, returned⟩
          · simp [«closing_dollar_is_nil_or_after_pos:ensures/3», none, «nil_or_after?/2», Lynx.Except.orElse,
              Erlang.erlang.«==/2», Lynx.Term.true]
          · have ordered : compare (found : Int) (start : Int) = .gt := Int.compare_eq_gt.mpr (by omega)
            simp [«closing_dollar_is_nil_or_after_pos:ensures/3», returned, «nil_or_after?/2», Lynx.Except.orElse,
              Lynx.Except.andAlso, Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», ordered,
              Lynx.Term.true]
        · simp [positive] at requires
      """
  end
end
