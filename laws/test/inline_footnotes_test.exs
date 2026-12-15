defmodule MDExPureLaws.InlineFootnotesTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Parser.InlineFootnotes

  laws "bracket_pairs" do
    termination_suffix &InlineFootnotes.bracket_pairs/4, ~LEAN"partial_fixpoint"

    law bracket_pairs_is_a_list(input),
      requires: is_binary(input),
      ensures: is_list(InlineFootnotes.bracket_pairs(input)),
      proof: ~LEAN"""
      have tail (bytes : List UInt8) : Lynx.Term.Bitstring.matchTail
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.atom "all") 8 = true := by
        simp [Lynx.Term.Bitstring.matchTail, Lynx.Term.Bitstring.bitSize]
        split <;> omega
      have loop (fuel : Nat) : ∀ (rest : List UInt8) (pos : Int) (openers pairs : Lynx.Term), rest.length ≤ fuel →
          Erlang.erlang.«is_list/1» pairs = .ok Lynx.Term.true →
          ∃ result : Lynx.Term,
            Elixir.MDExPure.Parser.InlineFootnotes.«bracket_pairs/4»
                (.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer pos) openers pairs =
              .ok result ∧
            Erlang.erlang.«is_list/1» result = .ok Lynx.Term.true := by
        induction fuel with
        | zero =>
          intro rest pos openers pairs short listed
          have empty : rest = [] := List.eq_nil_of_length_eq_zero (by omega)
          subst empty
          rw [Elixir.MDExPure.Parser.InlineFootnotes.«bracket_pairs/4».eq_def]
          simp only [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.extract_none,
            Lynx.Term.Bitstring.matchEnd_byte_nil]
          repeat' first
            | (simp only [pure, Except.pure])
            | split
            | (with_reducible exact ⟨_, rfl, listed⟩)
        | succ fuel ih =>
          intro rest pos openers pairs short listed
          cases rest with
          | nil =>
            rw [Elixir.MDExPure.Parser.InlineFootnotes.«bracket_pairs/4».eq_def]
            simp only [Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.extract_none,
              Lynx.Term.Bitstring.matchEnd_byte_nil]
            repeat' first
              | (simp only [pure, Except.pure])
              | split
              | (with_reducible exact ⟨_, rfl, listed⟩)
          | cons b rest =>
            have shorter : rest.length ≤ fuel := by simp at short; omega
            rw [Elixir.MDExPure.Parser.InlineFootnotes.«bracket_pairs/4».eq_def]
            cases rest with
            | nil =>
              simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.matchInteger_byte_nil,
                Lynx.Term.Bitstring.extract_some, Lynx.Term.Bitstring.extract_none, tail]
              repeat' first
                | (simp only [Erlang.erlang.«+/2_integers», bind, Except.bind])
                | split
                | (with_reducible exact ih [] _ _ _ shorter listed)
                | (exact ih [] _ _ _ shorter (by simp [Erlang.erlang.«is_list/1»]))
            | cons c rest =>
              have shortest : rest.length ≤ fuel := by simp at shorter; omega
              simp only [Lynx.Term.Bitstring.matchInteger_byte, Lynx.Term.Bitstring.extract_some, tail]
              repeat' first
                | (simp only [Erlang.erlang.«+/2_integers», bind, Except.bind])
                | split
                | (with_reducible exact ih (c :: rest) _ _ _ shorter listed)
                | (with_reducible exact ih rest _ _ _ shortest listed)
                | (exact ih (c :: rest) _ _ _ shorter (by simp [Erlang.erlang.«is_list/1»]))
      cases input <;> simp [«bracket_pairs_is_a_list:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «bracket_pairs_is_a_list:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        obtain ⟨result, returned, listed⟩ :=
          loop bytes.length bytes 0 .nil .nil (by omega) (by simp [Erlang.erlang.«is_list/1»])
        simp [«bracket_pairs_is_a_list:ensures/1», Elixir.MDExPure.Parser.InlineFootnotes.«bracket_pairs/1», returned,
          listed]
      """
  end
end
