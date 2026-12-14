defmodule MDExPureLaws.StringsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Strings

  def no_longer?(output, input), do: is_binary(output) and byte_size(output) <= byte_size(input)

  def keeps_or_drops_two_bytes?(output, input) do
    is_binary(output) and (byte_size(output) == byte_size(input) or byte_size(output) == byte_size(input) - 2)
  end

  laws "trim_slice" do
    termination_suffix &Strings.rtrim_slice/2, ~LEAN"partial_fixpoint"

    law trim_slice_is_no_longer(input),
      requires: is_binary(input),
      ensures: no_longer?(Strings.trim_slice(input), input),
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
      cases input <;> simp [«trim_slice_is_no_longer:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «trim_slice_is_no_longer:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        obtain ⟨rest, trimmedLeft, restShorter⟩ := left bytes
        obtain ⟨out, trimmedRight, outShorter⟩ := right rest rest.length (by omega)
        have restSize : (ByteArray.mk rest.toArray).size = rest.length := by simp [ByteArray.size]
        simp [«trim_slice_is_no_longer:ensures/1», Elixir.MDExPure.Strings.«trim_slice/1»,
          Elixir.MDExPure.Strings.«rtrim_slice/1», trimmedLeft, Erlang.erlang.«byte_size/1», restSize,
          trimmedRight, «no_longer?/2», Erlang.erlang.«is_binary/1»]
        have inputSize : (ByteArray.mk bytes.toArray).size = bytes.length := by simp [ByteArray.size]
        omega
      """
  end

  laws "unescape" do
    law unescape_is_no_longer(input),
      requires: is_binary(input),
      ensures: no_longer?(Strings.unescape(input), input),
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have push (acc : List UInt8) (b : UInt8) :
          Except.bind
              (Lynx.Term.Bitstring.binarySegment
                (.bitstring ⟨acc.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8)
              (fun segment =>
                Except.bind
                  (Lynx.Term.Bitstring.integerSegment (.integer b.toNat) (.integer 8) 1 Bool.false)
                  (fun byte => Lynx.Term.Bitstring.append segment byte)) =
            .ok (.bitstring ⟨(acc ++ [b]).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        rw [Lynx.Term.Bitstring.binarySegment_aligned, Lynx.Term.Bitstring.integerSegment_byte]
        exact Lynx.Term.Bitstring.append_bytes acc [b]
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
      have loop (fuel : Nat) : ∀ rest acc : List UInt8, rest.length ≤ fuel → ∃ out : List UInt8,
          Elixir.MDExPure.Strings.«unescape/2»
              (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (.bitstring ⟨acc.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok (.bitstring ⟨out.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
          out.length ≤ acc.length + rest.length := by
        induction fuel with
        | zero =>
          intro rest acc short
          have empty : rest = [] := List.eq_nil_of_length_eq_zero (by omega)
          subst empty
          refine ⟨acc, ?_, by simp⟩
          rw [Elixir.MDExPure.Strings.«unescape/2».eq_def]
          simp [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.matchEnd_byte_nil, pure,
            Except.pure]
        | succ fuel ih =>
          intro rest acc short
          cases rest with
          | nil =>
            refine ⟨acc, ?_, by simp⟩
            rw [Elixir.MDExPure.Strings.«unescape/2».eq_def]
            simp [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.matchEnd_byte_nil, pure,
              Except.pure]
          | cons b rest =>
            obtain ⟨kept, keptReturned, keptShort⟩ := ih rest (acc ++ [b]) (by simp at short; omega)
            have keep : ∃ out : List UInt8,
                (do
                  let pushed ← Except.bind
                    (Lynx.Term.Bitstring.binarySegment
                      (.bitstring ⟨acc.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8)
                    (fun segment =>
                      Except.bind
                        (Lynx.Term.Bitstring.integerSegment (.integer b.toNat) (.integer 8) 1 Bool.false)
                        (fun byte => Lynx.Term.Bitstring.append segment byte))
                  Elixir.MDExPure.Strings.«unescape/2»
                    (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) pushed) =
                  .ok (.bitstring ⟨out.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
                out.length ≤ acc.length + (b :: rest).length := by
              refine ⟨kept, ?_, by simp at keptShort ⊢; omega⟩
              rw [push]
              exact keptReturned
            rw [Elixir.MDExPure.Strings.«unescape/2».eq_def]
            simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
            split
            · cases rest with
              | nil =>
                simp only [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.extract_none]
                exact keep
              | cons c rest =>
                obtain ⟨escaped, escapedReturned, escapedShort⟩ :=
                  ih rest (acc ++ [c]) (by simp at short; omega)
                simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
                refine guarded _ _ _
                  (fun result => ∃ out : List UInt8,
                    result = .ok (.bitstring ⟨out.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
                      out.length ≤ acc.length + (b :: c :: rest).length) ?_ ?_ keep
                · simp only [Erlang.erlang.«is_integer/1»]
                  have comparisons (low high : Int) : ∃ flag : Bool,
                      Lynx.Except.andAlso (Erlang.erlang.«>=/2» (.integer c.toNat) (.integer low))
                          (Erlang.erlang.«=</2» (.integer c.toNat) (.integer high)) =
                        .ok (if flag then .atom "true" else .atom "false") := by
                    by_cases above : low ≤ (c.toNat : Int) <;> by_cases below : (c.toNat : Int) ≤ high
                    · exact ⟨true, by simp [above, below]⟩
                    · exact ⟨false, by simp [above, below]⟩
                    · exact ⟨false, by simp [above]⟩
                    · exact ⟨false, by simp [above]⟩
                  obtain ⟨first, firstReturned⟩ := comparisons 33 47
                  obtain ⟨second, secondReturned⟩ := comparisons 58 64
                  obtain ⟨third, thirdReturned⟩ := comparisons 91 96
                  obtain ⟨fourth, fourthReturned⟩ := comparisons 123 126
                  rw [firstReturned, secondReturned, thirdReturned, fourthReturned]
                  cases first <;> cases second <;> cases third <;> cases fourth <;>
                    exact ⟨_, rfl⟩
                · refine ⟨escaped, ?_, by simp at escapedShort ⊢; omega⟩
                  simp only [bind, push]
                  exact escapedReturned
            · exact keep
      have suffix (before after : List UInt8) :
          Erlang.erlang.«binary_part/3»
              (.bitstring ⟨(before ++ after).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (.integer before.length) (.integer after.length) =
            .ok (.bitstring ⟨after.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        have positive : ¬ ((after.length : Int) < 0) := by omega
        have fits : (before.length : Int) ≤ before.length + after.length := by omega
        have stop : ((before.length : Int) + after.length).toNat = before.length + after.length := by
          omega
        have extracted : (ByteArray.mk (before ++ after).toArray).extract before.length
            (before.length + after.length) = ⟨after.toArray⟩ := by
          apply ByteArray.ext
          simp
        simp [Erlang.erlang.«binary_part/3», positive, ByteArray.size, fits, stop, extracted]
      have «prefix» (before after : List UInt8) :
          Erlang.erlang.«binary_part/3»
              (.bitstring ⟨(before ++ after).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (.integer 0) (.integer before.length) =
            .ok (.bitstring ⟨before.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        have positive : ¬ ((before.length : Int) < 0) := by omega
        have fits : (before.length : Int) ≤ before.length + after.length := by omega
        have extracted : (ByteArray.mk (before ++ after).toArray).extract 0 before.length =
            ⟨before.toArray⟩ := by
          apply ByteArray.ext
          simp
        simp [Erlang.erlang.«binary_part/3», positive, ByteArray.size, fits, extracted]
      cases input <;> simp [«unescape_is_no_longer:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «unescape_is_no_longer:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        by_cases present : (92 : UInt8) ∈ bytes
        · obtain ⟨before, after, rfl, absent⟩ := List.eq_append_cons_of_mem present
          obtain ⟨out, returned, short⟩ := loop (92 :: after).length (92 :: after) before (by omega)
          have found := Erlang.binary.match_first 92 before after absent
          have inputSize : (ByteArray.mk (before ++ 92 :: after).toArray).size =
              before.length + (92 :: after).length := by
            simp [ByteArray.size]
          have outSize : (ByteArray.mk out.toArray).size = out.length := by simp [ByteArray.size]
          have remaining : ((before.length + (92 :: after).length : Nat) : Int) - before.length =
              ((92 :: after).length : Nat) := by
            omega
          simp only [«unescape_is_no_longer:ensures/1», Elixir.MDExPure.Strings.«unescape/1», found,
            Erlang.erlang.«byte_size/1», inputSize, bind, Except.bind, Erlang.erlang.«-/2_integers»,
            remaining, suffix, «prefix», returned, «no_longer?/2», outSize]
          simp [Erlang.erlang.«is_binary/1»]
          simp at short
          omega
        · have missing := Erlang.binary.match_absent 92 bytes present
          simp [«unescape_is_no_longer:ensures/1», Elixir.MDExPure.Strings.«unescape/1», missing,
            «no_longer?/2», Erlang.erlang.«is_binary/1», Erlang.erlang.«byte_size/1», pure, Except.pure]
      """
  end

  laws "normalize_code" do
    law normalize_code_keeps_or_drops_two_bytes(input),
      requires: is_binary(input),
      ensures: keeps_or_drops_two_bytes?(Strings.normalize_code(input), input),
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have judged (bytes : List UInt8) (out : ByteArray)
          (sized : out.size = bytes.length ∨ (out.size : Int) = (bytes.length : Int) - 2) :
          «keeps_or_drops_two_bytes?/2» (.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _))
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true := by
        have inputSize : (ByteArray.mk bytes.toArray).size = bytes.length := by simp [ByteArray.size]
        rcases sized with same | shorter
        · simp [«keeps_or_drops_two_bytes?/2», Erlang.erlang.«is_binary/1», Erlang.erlang.«byte_size/1»,
            inputSize, same]
        · by_cases same : out.size = bytes.length
          · simp [«keeps_or_drops_two_bytes?/2», Erlang.erlang.«is_binary/1», Erlang.erlang.«byte_size/1»,
              inputSize, same]
          · simp [«keeps_or_drops_two_bytes?/2», Erlang.erlang.«is_binary/1», Erlang.erlang.«byte_size/1»,
              inputSize, shorter]
      have spaces (bytes : List UInt8) :
          Elixir.MDExPure.Strings.«only_spaces?/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.atom "true") ∨
            Elixir.MDExPure.Strings.«only_spaces?/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.atom "false") := by
        induction bytes with
        | nil =>
          rw [Elixir.MDExPure.Strings.«only_spaces?/1».eq_def]
          simp [Lynx.Term.Bitstring.matchInteger_byte_nil, Erlang.erlang.«==/2»]
        | cons b bytes ih =>
          rw [Elixir.MDExPure.Strings.«only_spaces?/1».eq_def]
          simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
          split
          · exact ih
          · simp only [Erlang.erlang.«==/2»]
            split
            · exact .inl rfl
            · exact .inr rfl
      have strip (bytes : List UInt8) : ∃ out : ByteArray,
          Elixir.MDExPure.Strings.«strip_code/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok (.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
          (out.size = bytes.length ∨ (out.size : Int) = (bytes.length : Int) - 2) := by
        cases bytes with
        | nil =>
          refine ⟨⟨#[]⟩, ?_, .inl (by simp [ByteArray.size])⟩
          simp [Elixir.MDExPure.Strings.«strip_code/1», Lynx.Term.Bitstring.matchInteger_byte_nil, pure,
            Except.pure]
        | cons b bs =>
          simp only [Elixir.MDExPure.Strings.«strip_code/1», Lynx.Term.Bitstring.matchInteger_byte,
            Lynx.Term.Bitstring.extract_some, tail]
          split
          · cases bs with
            | nil =>
              refine ⟨⟨#[b]⟩, ?_, .inl (by simp [ByteArray.size])⟩
              have short : (compare (1 : Int) 2).isGE = false := by decide
              simp [Erlang.erlang.«byte_size/1», ByteArray.size, pure, Except.pure, Erlang.erlang.«>=/2», short]
            | cons c cs =>
              have lastByte := Erlang.binary.last_binary (b :: c :: cs) (by simp)
              have long : Lynx.Except.tryWith
                  (do
                    let _1 ← Erlang.erlang.«byte_size/1»
                      (Lynx.Term.bitstring ⟨(b :: c :: cs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                    Erlang.erlang.«>=/2» _1 (Lynx.Term.integer 2))
                  (fun vTry => pure vTry) (fun _ => pure (Lynx.Term.atom "false")) =
                    .ok (Lynx.Term.atom "true") := by
                have atLeast : ¬ compare ((cs.length : Int) + 1 + 1) 2 = Ordering.lt := by
                  intro less
                  have := Int.compare_eq_lt.mp less
                  omega
                simp [Erlang.erlang.«byte_size/1», ByteArray.size, pure, Except.pure, Erlang.erlang.«>=/2», atLeast]
              rw [long, Lynx.Except.guard_ok]
              have inner : ∃ out : ByteArray,
                  (do
                    let _6 ← Erlang.erlang.«byte_size/1»
                      (Lynx.Term.bitstring ⟨(b :: c :: cs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                    let _7 ← Erlang.erlang.«-/2» _6 (Lynx.Term.integer 2)
                    Erlang.erlang.«binary_part/3»
                      (Lynx.Term.bitstring ⟨(b :: c :: cs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                      (Lynx.Term.integer 1) _7) =
                    Except.ok (Lynx.Term.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
                  (out.size = (b :: c :: cs).length ∨ (out.size : Int) = ((b :: c :: cs).length : Int) - 2) := by
                refine ⟨(ByteArray.mk (b :: c :: cs).toArray).extract 1 (cs.length + 1), ?_, .inr ?_⟩
                · have same : (cs.length : Int) + 1 + 1 - 2 = cs.length := by omega
                  have nonneg : ¬ ((cs.length : Int) < 0) := by omega
                  have fits : (1 : Int) + cs.length ≤ cs.length + 1 + 1 := by omega
                  have ordered : (1 : Int) ≤ 1 + cs.length := by omega
                  have stop : ((1 : Int) + cs.length).toNat = cs.length + 1 := by omega
                  simp [Erlang.erlang.«byte_size/1», ByteArray.size, Erlang.erlang.«-/2_integers»,
                    Erlang.erlang.«binary_part/3», same, nonneg, fits, ordered, stop]
                · simp [ByteArray.size]
                  omega
              have kept : ∃ out : ByteArray,
                  (Except.ok (Lynx.Term.bitstring ⟨(b :: c :: cs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) :
                      Except Lynx.Exception Lynx.Term) =
                    Except.ok (Lynx.Term.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
                  (out.size = (b :: c :: cs).length ∨ (out.size : Int) = ((b :: c :: cs).length : Int) - 2) :=
                ⟨_, rfl, .inl (by simp [ByteArray.size])⟩
              rw [lastByte]
              by_cases lastSpace : (((c :: cs).getLast (by simp)).toNat : Int) = 32
              · rcases spaces (b :: c :: cs) with all | some
                · simpa [Lynx.Except.andAlso, lastSpace, all, Erlang.erlang.«not/1», Lynx.Term.true,
                    Lynx.Term.false, pure, Except.pure, bind, Except.bind] using kept
                · simpa [Lynx.Except.andAlso, lastSpace, some, Erlang.erlang.«not/1», Lynx.Term.true,
                    Lynx.Term.false, pure, Except.pure, bind, Except.bind] using inner
              · simpa [Lynx.Except.andAlso, lastSpace, Lynx.Term.true, Lynx.Term.false, pure, Except.pure, bind,
                  Except.bind] using kept
          · exact ⟨_, rfl, .inl (by simp [ByteArray.size])⟩
      have decompose (bytes : List UInt8) : ∃ (p : List UInt8) (ps : List (List UInt8)),
          List.intercalate [10] (p :: ps) = bytes ∧ ∀ part ∈ p :: ps, (10 : UInt8) ∉ part := by
        induction bytes with
        | nil => exact ⟨[], [], by simp, by simp⟩
        | cons b rest ih =>
          obtain ⟨p, ps, join, absent⟩ := ih
          by_cases e : b = 10
          · refine ⟨[], p :: ps, ?_, ?_⟩
            · simp [List.intercalate_cons_cons, join, e]
            · intro part mem
              rcases List.mem_cons.mp mem with rfl | mem
              · simp
              · exact absent part mem
          · refine ⟨b :: p, ps, ?_, ?_⟩
            · cases ps with
              | nil => simpa using join
              | cons q qs => simpa [List.intercalate_cons_cons] using join
            · intro part mem
              rcases List.mem_cons.mp mem with rfl | mem
              · have := absent p (by simp)
                simp only [List.mem_cons, not_or]
                exact ⟨fun h => e h.symm, this⟩
              · exact absent part (by simp [mem])
      have total (ps : List (List UInt8)) : ∀ p : List UInt8,
          (List.intercalate [(10 : UInt8)] (p :: ps)).length = p.length + (ps.map (·.length + 1)).sum := by
        induction ps with
        | nil => intro p; simp
        | cons q qs ih =>
          intro p
          simp [List.intercalate_cons_cons, ih q]
          omega
      have spacedParts (parts : List (List UInt8)) : ∃ (joined : Lynx.Term) (rest : ByteArray),
          Elixir.MDExPure.Strings.«spaced/1»
              (Lynx.Term.list (parts.map fun part =>
                .bitstring ⟨part.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))) = .ok joined ∧
            Lynx.Conversions.iodataBytes joined = some rest ∧
            rest.size = (parts.map (·.length + 1)).sum := by
        induction parts with
        | nil =>
          refine ⟨.nil, ⟨#[]⟩, ?_, ?_, ?_⟩
          · rw [Elixir.MDExPure.Strings.«spaced/1».eq_def]
            simp [pure, Except.pure]
          · simp [Lynx.Conversions.iodataBytes]
          · simp [ByteArray.size]
        | cons part parts ih =>
          obtain ⟨joined, rest, returned, flat, sized⟩ := ih
          refine ⟨.cons (.integer 32) (.cons (.bitstring ⟨part.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) joined),
            ByteArray.mk #[32] ++ (ByteArray.mk part.toArray ++ rest), ?_, ?_, ?_⟩
          · rw [Elixir.MDExPure.Strings.«spaced/1».eq_def]
            simp [returned, pure, Except.pure]
          · simp [Lynx.Conversions.iodataBytes, flat]
          · rw [ByteArray.size_append, ByteArray.size_append, sized]
            simp [ByteArray.size]
            omega
      cases input <;> simp [«normalize_code_keeps_or_drops_two_bytes:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «normalize_code_keeps_or_drops_two_bytes:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        suffices returned : ∃ out : ByteArray,
            Elixir.MDExPure.Strings.«normalize_code/1»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
              .ok (.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
            (out.size = bytes.length ∨ (out.size : Int) = (bytes.length : Int) - 2) by
          obtain ⟨out, returned, sized⟩ := returned
          simp only [«normalize_code_keeps_or_drops_two_bytes:ensures/1», returned, bind, Except.bind]
          exact judged bytes out sized
        obtain ⟨p, ps, join, absent⟩ := decompose bytes
        have split := Erlang.binary.split_global_intercalate 10 (p :: ps) (by simp) absent
        rw [join] at split
        have length := total ps p
        rw [join] at length
        simp only [Elixir.MDExPure.Strings.«normalize_code/1», split, bind, Except.bind]
        cases ps with
        | nil =>
          simpa using strip bytes
        | cons q qs =>
          obtain ⟨joined, rest, returned, flat, sized⟩ := spacedParts (q :: qs)
          have flattened : Erlang.erlang.«iolist_to_binary/1»
              (.cons (.bitstring ⟨p.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) joined) =
                .ok (.bitstring (ByteArray.mk p.toArray ++ rest) 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
            simp [Erlang.erlang.«iolist_to_binary/1», Lynx.Conversions.iodataBytes, flat]
          have stripAny (whole : ByteArray) : ∃ out : ByteArray,
              Elixir.MDExPure.Strings.«strip_code/1» (.bitstring whole 0 (Lynx.Term.Bitstring.valid_aligned _)) =
                .ok (.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
              (out.size = whole.size ∨ (out.size : Int) = (whole.size : Int) - 2) := by
            obtain ⟨list, rfl⟩ : ∃ list : List UInt8, whole = ⟨list.toArray⟩ := ⟨whole.data.toList, by simp⟩
            have listSize : (ByteArray.mk list.toArray).size = list.length := by simp [ByteArray.size]
            rw [listSize]
            exact strip list
          obtain ⟨out, stripped, sizedOut⟩ := stripAny (ByteArray.mk p.toArray ++ rest)
          have size : (ByteArray.mk p.toArray ++ rest).size = bytes.length := by
            rw [ByteArray.size_append, sized, length]
            simp [ByteArray.size]
          rw [size] at sizedOut
          simp only [List.map_cons] at returned ⊢
          simp only [returned, flattened]
          exact ⟨out, stripped, sizedOut⟩
      """
  end

  laws "unquote_title" do
    law unquote_title_keeps_or_drops_two_bytes(input),
      requires: is_binary(input),
      ensures: keeps_or_drops_two_bytes?(Strings.unquote_title(input), input),
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have judged (bytes : List UInt8) (out : ByteArray)
          (sized : out.size = bytes.length ∨ (out.size : Int) = (bytes.length : Int) - 2) :
          «keeps_or_drops_two_bytes?/2» (.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _))
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true := by
        have inputSize : (ByteArray.mk bytes.toArray).size = bytes.length := by simp [ByteArray.size]
        rcases sized with same | shorter
        · simp [«keeps_or_drops_two_bytes?/2», Erlang.erlang.«is_binary/1», Erlang.erlang.«byte_size/1»,
            inputSize, same]
        · by_cases same : out.size = bytes.length
          · simp [«keeps_or_drops_two_bytes?/2», Erlang.erlang.«is_binary/1», Erlang.erlang.«byte_size/1»,
              inputSize, same]
          · simp [«keeps_or_drops_two_bytes?/2», Erlang.erlang.«is_binary/1», Erlang.erlang.«byte_size/1»,
              inputSize, shorter]
      cases input <;> simp [«unquote_title_keeps_or_drops_two_bytes:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «unquote_title_keeps_or_drops_two_bytes:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        have size : (ByteArray.mk bytes.toArray).size = bytes.length := by simp [ByteArray.size]
        suffices returned : ∃ out : ByteArray,
            Elixir.MDExPure.Strings.«unquote_title/1»
                (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
              .ok (.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
            (out.size = bytes.length ∨ (out.size : Int) = (bytes.length : Int) - 2) by
          obtain ⟨out, returned, sized⟩ := returned
          simp only [«unquote_title_keeps_or_drops_two_bytes:ensures/1», returned, bind, Except.bind]
          exact judged bytes out sized
        cases bytes with
        | nil =>
          refine ⟨⟨#[]⟩, ?_, .inl (by simp [ByteArray.size])⟩
          simp [Elixir.MDExPure.Strings.«unquote_title/1», Lynx.Term.Bitstring.matchInteger_byte_nil, pure,
            Except.pure]
        | cons b bs =>
          simp only [Elixir.MDExPure.Strings.«unquote_title/1», Lynx.Term.Bitstring.matchInteger_byte,
            Lynx.Term.Bitstring.extract_some, tail]
          cases bs with
          | nil =>
            refine ⟨⟨#[b]⟩, ?_, .inl (by simp [ByteArray.size])⟩
            have short : (compare (1 : Int) 2).isGE = false := by decide
            simp [Erlang.erlang.«byte_size/1», ByteArray.size, pure, Except.pure, Erlang.erlang.«>=/2», short]
          | cons c cs =>
            have lastByte := Erlang.binary.last_binary (b :: c :: cs) (by simp)
            have long : Lynx.Except.tryWith
                (do
                  let _1 ← Erlang.erlang.«byte_size/1»
                    (Lynx.Term.bitstring ⟨(b :: c :: cs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                  Erlang.erlang.«>=/2» _1 (Lynx.Term.integer 2))
                (fun vTry => pure vTry) (fun _ => pure (Lynx.Term.atom "false")) =
                  .ok (Lynx.Term.atom "true") := by
              have atLeast : ¬ compare ((cs.length : Int) + 1 + 1) 2 = Ordering.lt := by
                intro less
                have := Int.compare_eq_lt.mp less
                omega
              simp [Erlang.erlang.«byte_size/1», ByteArray.size, pure, Except.pure, Erlang.erlang.«>=/2», atLeast]
            rw [long, Lynx.Except.guard_ok]
            simp only [lastByte, bind, Except.bind]
            have inner : ∃ out : ByteArray,
                (match Erlang.erlang.«byte_size/1»
                    (Lynx.Term.bitstring ⟨(b :: c :: cs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) with
                  | Except.error err => Except.error err
                  | Except.ok v =>
                    match Erlang.erlang.«-/2» v (Lynx.Term.integer 2) with
                    | Except.error err => Except.error err
                    | Except.ok v =>
                      Erlang.erlang.«binary_part/3»
                        (Lynx.Term.bitstring ⟨(b :: c :: cs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                        (Lynx.Term.integer 1) v) =
                  Except.ok (Lynx.Term.bitstring out 0 (Lynx.Term.Bitstring.valid_aligned _)) ∧
                (out.size = (b :: c :: cs).length ∨ (out.size : Int) = ((b :: c :: cs).length : Int) - 2) := by
              refine ⟨(ByteArray.mk (b :: c :: cs).toArray).extract 1 (cs.length + 1), ?_, .inr ?_⟩
              · have same : (cs.length : Int) + 1 + 1 - 2 = cs.length := by omega
                have nonneg : ¬ ((cs.length : Int) < 0) := by omega
                have fits : (1 : Int) + cs.length ≤ cs.length + 1 + 1 := by omega
                have ordered : (1 : Int) ≤ 1 + cs.length := by omega
                have stop : ((1 : Int) + cs.length).toNat = cs.length + 1 := by omega
                simp [Erlang.erlang.«byte_size/1», ByteArray.size, Erlang.erlang.«-/2_integers»,
                  Erlang.erlang.«binary_part/3», same, nonneg, fits, ordered, stop]
              · simp [ByteArray.size]
                omega
            split
            · exact inner
            · exact inner
            · exact inner
            · exact ⟨_, rfl, .inl (by simp [ByteArray.size])⟩
      """
  end
end
