defmodule MDExPureLaws.StringsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Strings

  def no_longer?(output, input), do: is_binary(output) and byte_size(output) <= byte_size(input)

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
end
