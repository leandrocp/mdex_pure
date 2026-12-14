defmodule MDExPureLaws.HtmlTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Html

  def markup_free?(<<byte, _rest::binary>>) when byte in [?<, ?>, ?", 0], do: false
  def markup_free?(<<_byte, rest::binary>>), do: markup_free?(rest)
  def markup_free?(<<>>), do: true
  def markup_free?([head | tail]), do: markup_free?(head) and markup_free?(tail)
  def markup_free?([]), do: true

  laws "escape" do
    law escape_is_markup_free(text),
      requires: is_binary(text),
      ensures: markup_free?(Html.escape(text)),
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have free (bytes : List UInt8)
          (safe : ∀ b ∈ bytes, b.toNat ≠ 60 ∧ b.toNat ≠ 62 ∧ b.toNat ≠ 34 ∧ b.toNat ≠ 0) :
          «markup_free?/1» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok Lynx.Term.true := by
        induction bytes with
        | nil =>
          rw [«markup_free?/1».eq_def]
          simp [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.matchEnd_byte_nil, pure,
            Except.pure]
        | cons b bytes ih =>
          have head := safe b List.mem_cons_self
          have rest := ih fun c member => safe c (List.mem_cons_of_mem _ member)
          rw [«markup_free?/1».eq_def]
          simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
          have h60 : (b.toNat : Int) ≠ 60 := by omega
          have h62 : (b.toNat : Int) ≠ 62 := by omega
          have h34 : (b.toNat : Int) ≠ 34 := by omega
          simp [h60, h62, h34, head.2.2.2, rest]
      have joined (head tail : Lynx.Term) (headFree : «markup_free?/1» head = .ok Lynx.Term.true)
          (tailFree : «markup_free?/1» tail = .ok Lynx.Term.true) :
          «markup_free?/1» (.cons head tail) = .ok Lynx.Term.true := by
        rw [«markup_free?/1».eq_def]
        simp [Lynx.Term.Bitstring.matchInteger, Lynx.Term.Bitstring.matchEnd, headFree, tailFree]
      have empty : «markup_free?/1» .nil = .ok Lynx.Term.true := by
        rw [«markup_free?/1».eq_def]
        simp [Lynx.Term.Bitstring.matchInteger, Lynx.Term.Bitstring.matchEnd, pure, Except.pure]
      have middle (before inside after : List UInt8) :
          Erlang.erlang.«binary_part/3»
              (.bitstring ⟨(before ++ inside ++ after).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (.integer before.length) (.integer inside.length) =
            .ok (.bitstring ⟨inside.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        have positive : ¬ ((inside.length : Int) < 0) := by omega
        have fits : (inside.length : Int) ≤ inside.length + after.length := by omega
        have stop : ((before.length : Int) + inside.length).toNat = before.length + inside.length := by
          omega
        have extracted : (ByteArray.mk (before ++ (inside ++ after)).toArray).extract before.length
            (before.length + inside.length) = ⟨inside.toArray⟩ := by
          apply ByteArray.ext
          simp
        simp [Erlang.erlang.«binary_part/3», positive, ByteArray.size, fits, stop, extracted]
        omega
      have unmatched (high : Nat) : ∀ (bytes : List UInt8) (offset : Nat), offset + bytes.length ≤ high →
          Lynx.Binary.find [[34], [38], [60], [62], [0]] 0 high bytes offset = none →
          ∀ b ∈ bytes, b.toNat ≠ 60 ∧ b.toNat ≠ 62 ∧ b.toNat ≠ 34 ∧ b.toNat ≠ 0 := by
        intro bytes
        induction bytes with
        | nil => intro offset within missing b member; simp at member
        | cons first bytes ih =>
          intro offset within missing b member
          simp at within
          rw [Lynx.Binary.find] at missing
          simp only [show ¬ high ≤ offset by omega, Nat.not_lt_zero, ↓reduceIte] at missing
          have room : 1 ≤ high - offset := by omega
          by_cases h34 : first.toNat = 34
          · have same : first = 34 := UInt8.toNat_inj.mp h34
            simp [Lynx.Binary.longest, same, room] at missing
          · by_cases h38 : first.toNat = 38
            · have same : first = 38 := UInt8.toNat_inj.mp h38
              simp [Lynx.Binary.longest, same, room] at missing
            · by_cases h60 : first.toNat = 60
              · have same : first = 60 := UInt8.toNat_inj.mp h60
                simp [Lynx.Binary.longest, same, room] at missing
              · by_cases h62 : first.toNat = 62
                · have same : first = 62 := UInt8.toNat_inj.mp h62
                  simp [Lynx.Binary.longest, same, room] at missing
                · by_cases h0 : first.toNat = 0
                  · have same : first = 0 := UInt8.toNat_inj.mp h0
                    simp [Lynx.Binary.longest, same, room] at missing
                  · have d34 : ¬ (34 : UInt8) = first := fun same => h34 (by rw [← same]; rfl)
                    have d38 : ¬ (38 : UInt8) = first := fun same => h38 (by rw [← same]; rfl)
                    have d60 : ¬ (60 : UInt8) = first := fun same => h60 (by rw [← same]; rfl)
                    have d62 : ¬ (62 : UInt8) = first := fun same => h62 (by rw [← same]; rfl)
                    have d0 : ¬ (0 : UInt8) = first := fun same => h0 (by rw [← same]; rfl)
                    simp [Lynx.Binary.longest, d34, d38, d60, d62, d0] at missing
                    rcases List.mem_cons.mp member with rfl | later
                    · exact ⟨h60, h62, h34, h0⟩
                    · exact ih (offset + 1) (by omega) missing b later
      have loop : ∀ (rest before inside : List UInt8) (whole : List UInt8) (acc : Lynx.Term),
          whole = before ++ inside ++ rest →
          (∀ b ∈ inside, b.toNat ≠ 60 ∧ b.toNat ≠ 62 ∧ b.toNat ≠ 34 ∧ b.toNat ≠ 0) →
          «markup_free?/1» acc = .ok Lynx.Term.true →
          ∃ out, Elixir.MDExPure.Html.«escape/5»
                (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                (.bitstring ⟨whole.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                (.integer before.length) (.integer inside.length) acc = .ok out ∧
              «markup_free?/1» out = .ok Lynx.Term.true := by
        intro rest
        induction rest with
        | nil =>
          intro before inside whole acc split safe accFree
          subst split
          refine ⟨.cons acc (.bitstring ⟨inside.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)), ?_,
            joined _ _ accFree (free inside safe)⟩
          have part := middle before inside []
          rw [List.append_nil] at part ⊢
          rw [Elixir.MDExPure.Html.«escape/5».eq_def]
          simp [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.matchEnd_byte_nil, part,
            pure, Except.pure]
        | cons b rest ih =>
          intro before inside whole acc split safe accFree
          have part := middle before inside (b :: rest)
          rw [← split] at part
          have escaped (replacement : List UInt8)
              (replacementSafe : ∀ c ∈ replacement, c.toNat ≠ 60 ∧ c.toNat ≠ 62 ∧ c.toNat ≠ 34 ∧ c.toNat ≠ 0) :
              ∃ out, Elixir.MDExPure.Html.«escape/5»
                  (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                  (.bitstring ⟨whole.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                  (.integer ((before.length : Int) + inside.length + 1)) (.integer 0)
                  (.cons acc (.cons (.bitstring ⟨inside.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                    (.bitstring ⟨replacement.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)))) = .ok out ∧
                «markup_free?/1» out = .ok Lynx.Term.true := by
            have next := ih (before ++ inside ++ [b]) [] whole _ (by simp [split]) (by simp)
              (joined _ _ accFree (joined _ _ (free inside safe) (free replacement replacementSafe)))
            simpa [Int.add_assoc] using next
          rw [Elixir.MDExPure.Html.«escape/5».eq_def]
          simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
          by_cases h34 : b.toNat = 34
          · obtain ⟨out, returned, outFree⟩ := escaped [38, 113, 117, 111, 116, 59] (by decide)
            exact ⟨out, by simpa [h34, part] using returned, outFree⟩
          by_cases h38 : b.toNat = 38
          · obtain ⟨out, returned, outFree⟩ := escaped [38, 97, 109, 112, 59] (by decide)
            exact ⟨out, by simpa [h38, part] using returned, outFree⟩
          by_cases h60 : b.toNat = 60
          · obtain ⟨out, returned, outFree⟩ := escaped [38, 108, 116, 59] (by decide)
            exact ⟨out, by simpa [h60, part] using returned, outFree⟩
          by_cases h62 : b.toNat = 62
          · obtain ⟨out, returned, outFree⟩ := escaped [38, 103, 116, 59] (by decide)
            exact ⟨out, by simpa [h62, part] using returned, outFree⟩
          by_cases h0 : b.toNat = 0
          · obtain ⟨out, returned, outFree⟩ := escaped [239, 191, 189] (by decide)
            exact ⟨out, by simpa [h0, part] using returned, outFree⟩
          have i34 : (b.toNat : Int) ≠ 34 := by omega
          have i38 : (b.toNat : Int) ≠ 38 := by omega
          have i60 : (b.toNat : Int) ≠ 60 := by omega
          have i62 : (b.toNat : Int) ≠ 62 := by omega
          have keptSafe : ∀ c ∈ inside ++ [b],
              c.toNat ≠ 60 ∧ c.toNat ≠ 62 ∧ c.toNat ≠ 34 ∧ c.toNat ≠ 0 := by
            intro c member
            rcases List.mem_append.mp member with earlier | last
            · exact safe c earlier
            · have same : c = b := by simpa using last
              subst same
              exact ⟨h60, h62, h34, h0⟩
          obtain ⟨out, returned, outFree⟩ :=
            ih before (inside ++ [b]) whole acc (by simp [split]) keptSafe accFree
          refine ⟨out, ?_, outFree⟩
          simp [i34, i38, i60, i62, h0]
          simpa using returned
      cases text <;> simp [«escape_is_markup_free:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «escape_is_markup_free:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        have searched : Erlang.binary.«match/2»
            (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
            (Lynx.Term.list
              [.bitstring ⟨#[34]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _),
                .bitstring ⟨#[38]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _),
                .bitstring ⟨#[60]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _),
                .bitstring ⟨#[62]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _),
                .bitstring ⟨#[0]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)]) =
            match Lynx.Binary.find [[34], [38], [60], [62], [0]] 0 bytes.length bytes 0 with
            | some (position, length) => .ok (.tuple #[.integer position, .integer length])
            | none => .ok (.atom "nomatch") := by
          simp [Erlang.binary.«match/2», Erlang.binary.«match/3», Lynx.Binary.bytes?,
            Lynx.Binary.patterns?, Lynx.Binary.patternList?, Lynx.Term.properList?,
            Lynx.Binary.matchScope?]
          cases Lynx.Binary.find [[34], [38], [60], [62], [0]] 0 bytes.length bytes 0 <;> rfl
        simp only [«escape_is_markup_free:ensures/1», Elixir.MDExPure.Html.«escape/1», searched]
        cases found : Lynx.Binary.find [[34], [38], [60], [62], [0]] 0 bytes.length bytes 0 with
        | none =>
          have safe := unmatched bytes.length bytes 0 (by omega) found
          simp [pure, Except.pure, free bytes safe]
        | some range =>
          obtain ⟨out, returned, outFree⟩ := loop bytes [] [] bytes .nil (by simp) (by simp) empty
          simp at returned
          simp [returned, outFree]
      """
  end
end
