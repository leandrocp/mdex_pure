defmodule MDExPureLaws.WikilinkTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Parser.Wikilink

  def nil_or_after?(output, pos), do: output == nil or (is_integer(output) and output > pos)

  def inside?(range, start, stop), do: start <= elem(range, 0) and elem(range, 0) <= elem(range, 1) and elem(range, 1) <= stop

  laws "component" do
    termination_suffix &Wikilink.component_end/3, ~LEAN"partial_fixpoint"

    law component_ends_after_its_start(input, pos),
      requires: is_binary(input) and is_integer(pos) and pos >= 0,
      ensures: nil_or_after?(Wikilink.component(input, pos), pos),
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have ending (pos : Nat) (length : Int) :
          Elixir.MDExPure.Parser.Wikilink.«component_end/3»
              (.bitstring ⟨([] : List UInt8).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos)
              (.integer length) =
            .ok (.atom "nil") ∨
          ∃ found : Nat, pos ≤ found ∧
            Elixir.MDExPure.Parser.Wikilink.«component_end/3»
                (.bitstring ⟨([] : List UInt8).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos)
                (.integer length) =
              .ok (.integer found) := by
        have here : (Except.ok (Lynx.Term.integer (pos : Int)) : Except Lynx.Exception Lynx.Term) =
            .ok (.atom "nil") ∨ ∃ found : Nat, pos ≤ found ∧
            (Except.ok (Lynx.Term.integer (pos : Int)) : Except Lynx.Exception Lynx.Term) =
              .ok (.integer found) := .inr ⟨pos, by omega, rfl⟩
        rw [Elixir.MDExPure.Parser.Wikilink.«component_end/3».eq_def]
        simp only [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.extract_none,
          Lynx.Term.Bitstring.matchEnd_byte_nil]
        repeat' first
          | (simp only [Lynx.Except.guard_eq, Lynx.Except.tryWith_ok, Erlang.erlang.«=</2», Lynx.Term.true,
              Lynx.Term.false, pure, Except.pure])
          | split
          | (with_reducible exact .inl rfl)
          | (with_reducible exact .inl trivial)
          | (with_reducible exact here)
      have loop (fuel : Nat) : ∀ (rest : List UInt8) (pos : Nat) (length : Int), rest.length ≤ fuel →
          (Elixir.MDExPure.Parser.Wikilink.«component_end/3»
              (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos) (.integer length) =
            .ok (.atom "nil") ∨
          ∃ found : Nat, pos ≤ found ∧
            Elixir.MDExPure.Parser.Wikilink.«component_end/3»
                (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos) (.integer length) =
              .ok (.integer found)) := by
        induction fuel with
        | zero =>
          intro rest pos length short
          have empty : rest = [] := List.eq_nil_of_length_eq_zero (by omega)
          subst empty
          exact ending pos length
        | succ fuel ih =>
          intro rest pos length short
          cases rest with
          | nil => exact ending pos length
          | cons b rest =>
            have here : (Except.ok (Lynx.Term.integer (pos : Int)) : Except Lynx.Exception Lynx.Term) =
                .ok (.atom "nil") ∨ ∃ found : Nat, pos ≤ found ∧
                (Except.ok (Lynx.Term.integer (pos : Int)) : Except Lynx.Exception Lynx.Term) =
                  .ok (.integer found) := .inr ⟨pos, by omega, rfl⟩
            have step : ((pos + 1 : Nat) : Int) = (pos : Int) + 1 := by omega
            have next := ih rest (pos + 1) (length + 1) (by simp at short; omega)
            rw [step] at next
            have one :
                Elixir.MDExPure.Parser.Wikilink.«component_end/3»
                    (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                    (Lynx.Term.integer ((pos : Int) + 1)) (Lynx.Term.integer (length + 1)) =
                  .ok (.atom "nil") ∨
                ∃ found : Nat, pos ≤ found ∧
                  Elixir.MDExPure.Parser.Wikilink.«component_end/3»
                      (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                      (Lynx.Term.integer ((pos : Int) + 1)) (Lynx.Term.integer (length + 1)) =
                    .ok (.integer found) := by
              rcases next with none | ⟨f, fl, fr⟩
              · exact .inl none
              · exact .inr ⟨f, by omega, fr⟩
            rw [Elixir.MDExPure.Parser.Wikilink.«component_end/3».eq_def]
            cases rest with
            | nil =>
              simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.matchInteger_byte_nil,
                Lynx.Term.Bitstring.extract_some, Lynx.Term.Bitstring.extract_none, tail,
                Lynx.Term.Bitstring.matchEnd_byte]
              repeat' first
                | (simp only [Lynx.Except.guard_eq, Lynx.Except.tryWith_ok, Lynx.Except.andAlso_ite,
                    Lynx.Except.orElse_ite, Erlang.erlang.«==/2», Erlang.erlang.«=</2»,
                    Erlang.erlang.«+/2_integers», Lynx.Term.true, Lynx.Term.false, pure, Except.pure, bind,
                    Except.bind])
                | (unfold Erlang.erlang.«is_integer/1»)
                | split
                | (with_reducible exact .inl rfl)
                | (with_reducible exact .inl trivial)
                | (with_reducible exact here)
                | (with_reducible exact one)
            | cons c rest =>
              have skip : ((pos + 2 : Nat) : Int) = (pos : Int) + 2 := by omega
              have escaped := ih rest (pos + 2) (length + 2) (by simp at short; omega)
              rw [skip] at escaped
              have two :
                  Elixir.MDExPure.Parser.Wikilink.«component_end/3»
                      (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                      (Lynx.Term.integer ((pos : Int) + 2)) (Lynx.Term.integer (length + 2)) =
                    .ok (.atom "nil") ∨
                  ∃ found : Nat, pos ≤ found ∧
                    Elixir.MDExPure.Parser.Wikilink.«component_end/3»
                        (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                        (Lynx.Term.integer ((pos : Int) + 2)) (Lynx.Term.integer (length + 2)) =
                      .ok (.integer found) := by
                rcases escaped with none | ⟨f, fl, fr⟩
                · exact .inl none
                · exact .inr ⟨f, by omega, fr⟩
              simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail,
                Lynx.Term.Bitstring.matchEnd_byte]
              repeat' first
                | (simp only [Lynx.Except.guard_eq, Lynx.Except.tryWith_ok, Lynx.Except.andAlso_true,
                    Lynx.Except.andAlso_ite, Lynx.Except.orElse_false, Lynx.Except.orElse_ite, Erlang.erlang.«==/2», Erlang.erlang.«>=/2»,
                    Erlang.erlang.«=</2», Erlang.erlang.«+/2_integers», Lynx.Term.true, Lynx.Term.false, pure,
                    Except.pure, bind, Except.bind])
                | (unfold Erlang.erlang.«is_integer/1»)
                | split
                | (with_reducible exact .inl rfl)
                | (with_reducible exact .inl trivial)
                | (with_reducible exact here)
                | (with_reducible exact one)
                | (with_reducible exact two)
      cases input <;> simp [«component_ends_after_its_start:requires/2», Lynx.Except.andAlso] at requires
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
        change «component_ends_after_its_start:ensures/2»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) = .ok Lynx.Term.true
        have result :
            Elixir.MDExPure.Parser.Wikilink.«component/2»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) =
              .ok (.atom "nil") ∨
            ∃ found : Nat, start < found ∧
              Elixir.MDExPure.Parser.Wikilink.«component/2»
                  (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer start) =
                .ok (.integer found) := by
          unfold Elixir.MDExPure.Parser.Wikilink.«component/2»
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
            simp only [Lynx.Term.Bitstring.extract_some]
            cases remaining : bytes.drop start with
            | nil =>
              left
              simp [Lynx.Term.Bitstring.matchInteger_byte_nil, pure, Except.pure]
            | cons b rest =>
              have step : ((start + 1 : Nat) : Int) = (start : Int) + 1 := by omega
              have main := loop rest.length rest (start + 1) 0 (by omega)
              rw [step] at main
              have after :
                  Elixir.MDExPure.Parser.Wikilink.«component_end/3»
                      (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                      (Lynx.Term.integer ((start : Int) + 1)) (Lynx.Term.integer 0) =
                    .ok (.atom "nil") ∨
                  ∃ found : Nat, start < found ∧
                    Elixir.MDExPure.Parser.Wikilink.«component_end/3»
                        (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                        (Lynx.Term.integer ((start : Int) + 1)) (Lynx.Term.integer 0) =
                      .ok (.integer found) := by
                rcases main with none | ⟨f, fl, fr⟩
                · exact .inl none
                · exact .inr ⟨f, by omega, fr⟩
              simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
              repeat' first
                | (simp only [Lynx.Except.guard_eq, Lynx.Except.tryWith_ok, Lynx.Except.orElse_ite,
                    Erlang.erlang.«==/2», Erlang.erlang.«+/2_integers», Lynx.Term.true, Lynx.Term.false, pure,
                    Except.pure, bind, Except.bind])
                | split
                | (with_reducible exact .inl rfl)
                | (with_reducible exact .inl trivial)
                | (with_reducible exact after)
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
        · simp [«component_ends_after_its_start:ensures/2», none, «nil_or_after?/2», Lynx.Except.orElse,
            Erlang.erlang.«==/2», Lynx.Term.true]
        · have ordered : compare (found : Int) (start : Int) = .gt := Int.compare_eq_gt.mpr (by omega)
          simp [«component_ends_after_its_start:ensures/2», returned, «nil_or_after?/2», Lynx.Except.orElse,
            Lynx.Except.andAlso, Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», ordered,
            Lynx.Term.true]
      """
  end

  laws "trimmed_range" do
    termination_suffix &MDExPure.Strings.rtrim_slice/2, ~LEAN"partial_fixpoint"

    law trimmed_range_stays_inside(input, start, stop),
      requires: is_binary(input) and is_integer(start) and is_integer(stop) and 0 <= start and start <= stop and stop <= byte_size(input),
      ensures: inside?(Wikilink.trimmed_range(input, start, stop), start, stop),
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
      have left (bytes : List UInt8) : ∃ rest : List UInt8,
          Elixir.MDExPure.Strings.«ltrim_slice/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
          rest.length ≤ bytes.length := by
        induction bytes with
        | nil =>
          refine ⟨[], ?_, by simp⟩
          rw [Elixir.MDExPure.Strings.«ltrim_slice/1».eq_def]
          simp [Lynx.Term.Bitstring.matchInteger_byte_nil]
        | cons b bytes ih =>
          obtain ⟨rest, returned, shorter⟩ := ih
          rw [Elixir.MDExPure.Strings.«ltrim_slice/1».eq_def]
          simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
          rcases member (.integer b.toNat) [.integer 32, .integer 9, .integer 10, .integer 13] with
            space | other
          · exact ⟨rest, by simp [space, returned], by simp; omega⟩
          · exact ⟨b :: bytes, by simp [other, pure, Except.pure], by simp⟩
      have right (bytes : List UInt8) (size : Nat) (within : size ≤ bytes.length) : ∃ out : ByteArray,
          Elixir.MDExPure.Strings.«rtrim_slice/2»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer size) =
            .ok (.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
          out.size ≤ bytes.length := by
        induction size with
        | zero =>
          refine ⟨⟨#[]⟩, ?_, by simp [ByteArray.size]⟩
          rw [Elixir.MDExPure.Strings.«rtrim_slice/2».eq_def]
          simp [pure, Except.pure]
        | succ size ih =>
          obtain ⟨out, returned, shorter⟩ := ih (by omega)
          have previous : ((size + 1 : Nat) : Int) - 1 = size := by omega
          have byte := Erlang.binary.at_binary bytes size (by omega)
          rw [Elixir.MDExPure.Strings.«rtrim_slice/2».eq_def]
          split
          · rename_i zero
            simp at zero
            omega
          · simp only [Erlang.erlang.«-/2_integers», previous, byte, bind, Except.bind]
            rcases member (.integer bytes[size].toNat)
              [.integer 32, .integer 9, .integer 10, .integer 13] with space | other
            · exact ⟨out, by simp [space, returned], shorter⟩
            · simp only [other]
              refine ⟨(ByteArray.mk bytes.toArray).extract 0 (size + 1), ?_, ?_⟩
              · have fits : (size : Int) + 1 ≤ bytes.length := by omega
                have positive : ¬ ((size : Int) + 1 < 0) := by omega
                have start : (0 : Int) ≤ (size : Int) + 1 := by omega
                simp [Erlang.erlang.«binary_part/3», fits, positive, start, ByteArray.size]
              · simp [ByteArray.size]
                omega
      cases input <;> simp [«trimmed_range_stays_inside:requires/3», Lynx.Except.andAlso] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        cases start <;> simp at requires
        cases stop <;> simp at requires
        rename_i first second
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        by_cases nonneg : 0 ≤ first
        · by_cases ordered : first ≤ second
          · simp [nonneg, ordered, Erlang.erlang.«byte_size/1», Erlang.erlang.«=</2», ByteArray.size] at requires
            have fits : second ≤ bytes.length := by
              apply Int.not_lt.mp
              intro beyond
              exact requires (Int.compare_eq_gt.mpr beyond)
            obtain ⟨a, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
            obtain ⟨b, rfl⟩ := Int.eq_ofNat_of_zero_le (by omega : 0 ≤ second)
            change «trimmed_range_stays_inside:ensures/3»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer a) (.integer b) =
                .ok Lynx.Term.true
            have part : ∃ slice : List UInt8, slice.length = b - a ∧
                Erlang.erlang.«binary_part/3» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                    (.integer a) (.integer ((b : Int) - a)) =
                  .ok (.bitstring ⟨slice.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
              refine ⟨((ByteArray.mk bytes.toArray).extract a b).data.toList, ?_, ?_⟩
              · simp
                omega
              · have positive : ¬ ((b : Int) - a < 0) := by omega
                have sum : (a : Int) + ((b : Int) - a) = b := by omega
                have low : (a : Int) ≤ b := by omega
                have high : (b : Int) ≤ bytes.length := by omega
                simp [Erlang.erlang.«binary_part/3», positive, ByteArray.size, sum, low, high]
                apply ByteArray.ext
                simp
            obtain ⟨slice, sliceLength, sliced⟩ := part
            obtain ⟨rest, trimmedLeft, restShorter⟩ := left slice
            obtain ⟨out, trimmedRight, outShorter⟩ := right rest rest.length (by omega)
            have sliceSize : (ByteArray.mk slice.toArray).size = slice.length := by simp [ByteArray.size]
            have restSize : (ByteArray.mk rest.toArray).size = rest.length := by simp [ByteArray.size]
            have le (x y : Int) (holds : x ≤ y) : (compare x y).isLE = true := by
              cases order : compare x y with
              | lt => rfl
              | eq => rfl
              | gt => exact absurd (Int.compare_eq_gt.mp order) (by omega)
            have first := le a ((a : Int) + slice.length - rest.length) (by omega)
            have second := le ((a : Int) + slice.length - rest.length)
              ((a : Int) + slice.length - rest.length + out.size) (by omega)
            have third := le ((a : Int) + slice.length - rest.length + out.size) b (by omega)
            simp [«trimmed_range_stays_inside:ensures/3», Elixir.MDExPure.Parser.Wikilink.«trimmed_range/3», sliced,
              Erlang.erlang.«byte_size/1», sliceSize, restSize, trimmedLeft, Elixir.MDExPure.Strings.«trim_slice/1»,
              Elixir.MDExPure.Strings.«rtrim_slice/1», trimmedRight, «inside?/3», Erlang.erlang.«element/2»,
              Lynx.Except.andAlso, Erlang.erlang.«=</2», first, second, third]
          · simp [nonneg, ordered] at requires
        · simp [nonneg] at requires
      """
  end
end
