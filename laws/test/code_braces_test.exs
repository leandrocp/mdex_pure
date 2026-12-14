defmodule MDExPureLaws.CodeBracesTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.CodeBraces

  def brace_free?(<<byte, _rest::binary>>) when byte in [?{, ?}], do: false
  def brace_free?(<<_byte, rest::binary>>), do: brace_free?(rest)
  def brace_free?(<<>>), do: true

  laws "escape" do
    cutoff &CodeBraces.data/3

    law escape_keeps_brace_free_html(html),
      requires: is_binary(html) and brace_free?(html),
      ensures: CodeBraces.escape(html) == html,
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have absent (high : Nat) : ∀ (bytes : List UInt8) (offset : Nat),
          (∀ b ∈ bytes, b ≠ 123 ∧ b ≠ 125) → Lynx.Binary.find [[123], [125]] 0 high bytes offset = none := by
        intro bytes
        induction bytes with
        | nil => intro offset _; simp [Lynx.Binary.find]
        | cons b rest ih =>
          intro offset free
          have head := free b (by simp)
          have later := ih (offset + 1) (fun c mem => free c (by simp [mem]))
          rw [Lynx.Binary.find]
          have none : Lynx.Binary.longest [[123], [125]] (b :: rest) (high - offset) = none := by
            simp [Lynx.Binary.longest, Ne.symm head.1, Ne.symm head.2]
          simp [none, later]
      have free : ∀ bytes : List UInt8,
          «brace_free?/1» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true →
            ∀ b ∈ bytes, b ≠ 123 ∧ b ≠ 125 := by
        intro bytes
        induction bytes with
        | nil => intro _ b mem; simp at mem
        | cons b rest ih =>
          intro holds
          rw [«brace_free?/1».eq_def] at holds
          simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail] at holds
          rw [Lynx.Except.guard_ok] at holds
          by_cases opening : b = 123
          · subst opening
            simp [pure, Except.pure, Lynx.Term.true] at holds
          · by_cases closing : b = 125
            · subst closing
              simp [pure, Except.pure, Lynx.Term.true] at holds
            · have opens : ¬ ((b.toNat : Int) = 123) := by
                intro same
                exact opening (UInt8.toNat_inj.mp (by simp; omega))
              have closes : ¬ ((b.toNat : Int) = 125) := by
                intro same
                exact closing (UInt8.toNat_inj.mp (by simp; omega))
              simp [opens, closes] at holds
              have restFree := ih holds
              intro c mem
              rcases List.mem_cons.mp mem with rfl | mem
              · exact ⟨opening, closing⟩
              · exact restFree c mem
      cases html <;> simp [«escape_keeps_brace_free_html:requires/1», Lynx.Except.andAlso] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «escape_keeps_brace_free_html:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        have holds : «brace_free?/1» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok Lynx.Term.true := by
          simpa [Erlang.erlang.«is_binary/1», Lynx.Term.true, bind, Except.bind] using requires
        have none := absent bytes.length bytes 0 (free bytes holds)
        have unmatched : Erlang.binary.«match/2» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
            (Lynx.Term.list
              [Lynx.Term.bitstring ⟨#[123]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _),
                Lynx.Term.bitstring ⟨#[125]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)]) =
              .ok (.atom "nomatch") := by
          simp [Erlang.binary.«match/2», Erlang.binary.«match/3», Lynx.Binary.bytes?, Lynx.Binary.patterns?,
            Lynx.Binary.patternList?, Lynx.Term.properList?, Lynx.Binary.matchScope?, none]
        simp [«escape_keeps_brace_free_html:ensures/1», Elixir.MDExPure.CodeBraces.«escape/1», unmatched, pure,
          Except.pure]
      """
  end
end
