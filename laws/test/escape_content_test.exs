defmodule MDExPureLaws.EscapeContentTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Html

  def content_free?(<<byte, _rest::binary>>) when byte in [?<, ?>, ?", ?', ?/], do: false
  def content_free?(<<_byte, rest::binary>>), do: content_free?(rest)
  def content_free?(<<>>), do: true
  def content_free?(byte) when is_integer(byte), do: byte not in [?<, ?>, ?", ?', ?/]
  def content_free?([head | tail]), do: content_free?(head) and content_free?(tail)
  def content_free?([]), do: true

  laws "escape_content" do
    law escape_content_is_content_free(html),
      requires: is_binary(html),
      ensures: content_free?(Html.escape_content(html)),
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have free (bytes : List UInt8)
          (safe : ∀ b ∈ bytes, b.toNat ≠ 60 ∧ b.toNat ≠ 62 ∧ b.toNat ≠ 34 ∧ b.toNat ≠ 39 ∧ b.toNat ≠ 47) :
          «content_free?/1» (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok Lynx.Term.true := by
        induction bytes with
        | nil =>
          rw [«content_free?/1».eq_def]
          simp [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.matchEnd_byte_nil, pure,
            Except.pure]
        | cons b bytes ih =>
          have head := safe b List.mem_cons_self
          have rest := ih fun c member => safe c (List.mem_cons_of_mem _ member)
          rw [«content_free?/1».eq_def]
          simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
          have h60 : (b.toNat : Int) ≠ 60 := by omega
          have h62 : (b.toNat : Int) ≠ 62 := by omega
          have h34 : (b.toNat : Int) ≠ 34 := by omega
          have h39 : (b.toNat : Int) ≠ 39 := by omega
          have h47 : (b.toNat : Int) ≠ 47 := by omega
          simp [h60, h62, h34, h39, h47, rest]
      have joined (head tail : Lynx.Term) (headFree : «content_free?/1» head = .ok Lynx.Term.true)
          (tailFree : «content_free?/1» tail = .ok Lynx.Term.true) :
          «content_free?/1» (.cons head tail) = .ok Lynx.Term.true := by
        rw [«content_free?/1».eq_def]
        simp [Lynx.Term.Bitstring.matchInteger, Lynx.Term.Bitstring.matchEnd, headFree, tailFree]
      have empty : «content_free?/1» .nil = .ok Lynx.Term.true := by
        rw [«content_free?/1».eq_def]
        simp [Lynx.Term.Bitstring.matchInteger, Lynx.Term.Bitstring.matchEnd, pure, Except.pure]
      have byte (b : UInt8) (safe : b.toNat ≠ 60 ∧ b.toNat ≠ 62 ∧ b.toNat ≠ 34 ∧ b.toNat ≠ 39 ∧ b.toNat ≠ 47) :
          «content_free?/1» (.integer b.toNat) = .ok Lynx.Term.true := by
        have h60 : (b.toNat : Int) ≠ 60 := by omega
        have h62 : (b.toNat : Int) ≠ 62 := by omega
        have h34 : (b.toNat : Int) ≠ 34 := by omega
        have h39 : (b.toNat : Int) ≠ 39 := by omega
        have h47 : (b.toNat : Int) ≠ 47 := by omega
        rw [«content_free?/1».eq_def]
        simp [Lynx.Term.Bitstring.matchInteger, Lynx.Term.Bitstring.matchEnd, Erlang.erlang.«=:=/2»,
          Erlang.erlang.«=/=/2», h60, h62, h34, h39, h47, pure, Except.pure]
      have loop : ∀ (rest : List UInt8) (acc : Lynx.Term), «content_free?/1» acc = .ok Lynx.Term.true →
          ∃ out, Elixir.MDExPure.Html.«escape_content/2»
                (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) acc = .ok out ∧
              «content_free?/1» out = .ok Lynx.Term.true := by
        intro rest
        induction rest with
        | nil =>
          intro acc accFree
          refine ⟨acc, ?_, accFree⟩
          rw [Elixir.MDExPure.Html.«escape_content/2».eq_def]
          simp [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.matchEnd_byte_nil, pure,
            Except.pure]
        | cons b rest ih =>
          intro acc accFree
          have escaped (replacement : List UInt8)
              (replacementSafe : ∀ c ∈ replacement,
                c.toNat ≠ 60 ∧ c.toNat ≠ 62 ∧ c.toNat ≠ 34 ∧ c.toNat ≠ 39 ∧ c.toNat ≠ 47) :=
            ih (.cons acc (.bitstring ⟨replacement.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)))
              (joined _ _ accFree (free replacement replacementSafe))
          rw [Elixir.MDExPure.Html.«escape_content/2».eq_def]
          simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
          by_cases h34 : b.toNat = 34
          · obtain ⟨out, returned, outFree⟩ := escaped [38, 113, 117, 111, 116, 59] (by decide)
            exact ⟨out, by simpa [h34] using returned, outFree⟩
          by_cases h38 : b.toNat = 38
          · obtain ⟨out, returned, outFree⟩ := escaped [38, 97, 109, 112, 59] (by decide)
            exact ⟨out, by simpa [h38] using returned, outFree⟩
          by_cases h39 : b.toNat = 39
          · obtain ⟨out, returned, outFree⟩ := escaped [38, 35, 120, 50, 55, 59] (by decide)
            exact ⟨out, by simpa [h39] using returned, outFree⟩
          by_cases h47 : b.toNat = 47
          · obtain ⟨out, returned, outFree⟩ := escaped [38, 35, 120, 50, 102, 59] (by decide)
            exact ⟨out, by simpa [h47] using returned, outFree⟩
          by_cases h60 : b.toNat = 60
          · obtain ⟨out, returned, outFree⟩ := escaped [38, 108, 116, 59] (by decide)
            exact ⟨out, by simpa [h60] using returned, outFree⟩
          by_cases h62 : b.toNat = 62
          · obtain ⟨out, returned, outFree⟩ := escaped [38, 103, 116, 59] (by decide)
            exact ⟨out, by simpa [h62] using returned, outFree⟩
          have i34 : (b.toNat : Int) ≠ 34 := by omega
          have i38 : (b.toNat : Int) ≠ 38 := by omega
          have i39 : (b.toNat : Int) ≠ 39 := by omega
          have i47 : (b.toNat : Int) ≠ 47 := by omega
          have i60 : (b.toNat : Int) ≠ 60 := by omega
          have i62 : (b.toNat : Int) ≠ 62 := by omega
          have kept := ih (.cons acc (.cons (.integer b.toNat) .nil))
            (joined _ _ accFree (joined _ _ (byte b ⟨h60, h62, h34, h39, h47⟩) empty))
          obtain ⟨out, returned, outFree⟩ := kept
          refine ⟨out, ?_, outFree⟩
          simp [i34, i38, i39, i47, i60, i62, Lynx.Term.list]
          simpa using returned
      cases html <;> simp [«escape_content_is_content_free:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «escape_content_is_content_free:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        obtain ⟨out, returned, outFree⟩ := loop bytes .nil empty
        simp [«escape_content_is_content_free:ensures/1», Elixir.MDExPure.Html.«escape_content/1», returned,
          outFree]
      """
  end
end
