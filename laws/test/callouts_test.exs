defmodule MDExPureLaws.CalloutsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Parser.Callouts

  def nil_or_inside?(nil, _input), do: true
  def nil_or_inside?(%{title_start: title_start}, input), do: title_start >= 4 and title_start <= byte_size(input)

  laws "header" do
    law header_title_starts_inside(input),
      requires: is_binary(input),
      ensures: nil_or_inside?(Callouts.header(input), input),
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
      have folded (bytes : List UInt8) : ∃ (fd : Lynx.Term) (rest : List UInt8),
          Elixir.MDExPure.Parser.Callouts.«fold/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok (.tuple #[fd, .bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)]) ∧
          rest.length ≤ bytes.length := by
        cases bytes with
        | nil =>
          refine ⟨.atom "none", [], ?_, by simp⟩
          simp [Elixir.MDExPure.Parser.Callouts.«fold/1», Lynx.Term.Bitstring.matchInteger_byte_nil, pure, Except.pure]
        | cons b bs =>
          simp only [Elixir.MDExPure.Parser.Callouts.«fold/1», Lynx.Term.Bitstring.matchInteger_byte,
            Lynx.Term.Bitstring.extract_some, tail]
          split
          · exact ⟨.atom "expanded", bs, rfl, by simp⟩
          · split
            · exact ⟨.atom "collapsed", bs, rfl, by simp⟩
            · exact ⟨.atom "none", b :: bs, rfl, by simp⟩
      have separated (bytes : List UInt8) :
          Elixir.MDExPure.Parser.Callouts.«after_separator/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.atom "nil") ∨
          ∃ left : Nat, Elixir.MDExPure.Parser.Callouts.«after_separator/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.integer left) ∧
            left ≤ bytes.length := by
        cases bytes with
        | nil =>
          refine .inr ⟨0, ?_, by simp⟩
          simp [Elixir.MDExPure.Parser.Callouts.«after_separator/1», Lynx.Term.Bitstring.matchEnd_byte_nil, pure,
            Except.pure]
        | cons b bs =>
          simp only [Elixir.MDExPure.Parser.Callouts.«after_separator/1», Lynx.Term.Bitstring.matchEnd_byte]
          cases matched : Lynx.Term.Bitstring.matchUtf8
              (.bitstring ⟨(b :: bs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) with
          | none =>
            exact .inl (by simp [Lynx.Term.Bitstring.extract_none, pure, Except.pure])
          | some pair =>
            obtain ⟨value, rest⟩ := pair
            obtain ⟨head, tl, parts, rfl, _⟩ := Lynx.Term.Bitstring.matchUtf8_bytes matched
            simp only [Lynx.Term.Bitstring.extract_some, tail]
            apply guarded _ _ _ (fun result => result = .ok (.atom "nil") ∨
              ∃ left : Nat, result = .ok (.integer left) ∧ left ≤ (b :: bs).length)
            · have integer : ∃ n : Int, value = .integer n := by
                unfold Lynx.Term.Bitstring.matchUtf8 at matched
                simp only at matched
                have pick {c : Prop} [Decidable c] {found target : Lynx.Term × Lynx.Term}
                    (chosen : (if c then some found else none) = some target) : found = target := by
                  by_cases holds : c
                  · rw [if_pos holds] at chosen
                    exact Option.some.inj chosen
                  · rw [if_neg holds] at chosen
                    cases chosen
                exact ⟨_, (Prod.mk.inj (pick matched)).1.symm⟩
              obtain ⟨n, rfl⟩ := integer
              rcases member (.integer n) [.integer 32, .integer 133, .integer 160, .integer 5760] with a | a <;>
                rcases member (.integer n)
                  [.integer 8232, .integer 8233, .integer 8239, .integer 8287, .integer 12288] with c | c <;>
                by_cases low : (compare n 9).isGE = true <;>
                by_cases high : (compare n 13).isLE = true <;>
                by_cases wideLow : (compare n 8192).isGE = true <;>
                by_cases wideHigh : (compare n 8202).isLE = true <;>
                simp [a, c, low, high, wideLow, wideHigh, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
                  Erlang.erlang.«=</2», Erlang.erlang.«=:=/2», Lynx.Except.andAlso, Lynx.Except.orElse, pure,
                  Except.pure, bind, Except.bind]
            · refine .inr ⟨tl.length, by simp [Erlang.erlang.«byte_size/1», ByteArray.size], ?_⟩
              rw [parts]
              simp
            · exact .inl rfl
      have parted (bytes : List UInt8) : ∃ rt md : Lynx.Term,
          Elixir.MDExPure.Parser.Callouts.«split_metadata/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.tuple #[rt, md]) := by
        by_cases present : (124 : UInt8) ∈ bytes
        · obtain ⟨before, after, rfl, absent⟩ := List.eq_append_cons_of_mem present
          refine ⟨.bitstring ⟨before.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _),
            .bitstring ⟨after.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _), ?_⟩
          simp [Elixir.MDExPure.Parser.Callouts.«split_metadata/1», Erlang.binary.split_first 124 before after absent,
            Lynx.Term.list, pure, Except.pure]
        · refine ⟨.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _), .atom "nil", ?_⟩
          simp [Elixir.MDExPure.Parser.Callouts.«split_metadata/1», Erlang.binary.split_absent 124 bytes present,
            Lynx.Term.list, pure, Except.pure]
      have short (bytes : List UInt8) (few : bytes.length < 2) :
          Lynx.Term.Bitstring.matchInteger (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
            (.integer 16) 1 Bool.false Bool.false = none := by
        simp [Lynx.Term.Bitstring.matchInteger, Lynx.Term.Bitstring.toBits_length_aligned, ByteArray.size]
        omega
      have suffix (before after : List UInt8) :
          Erlang.erlang.«binary_part/3» (.bitstring ⟨(before ++ 93 :: after).toArray⟩ 0
              (Lynx.Term.Bitstring.valid_aligned _))
              (.integer ((before.length : Int) + 1)) (.integer after.length) =
            .ok (.bitstring ⟨after.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        have positive : ¬ ((after.length : Int) < 0) := by omega
        have start : ((before.length : Int) + 1).toNat = before.length + 1 := by omega
        have stop : ((before.length : Int) + 1 + after.length).toNat = before.length + 1 + after.length := by
          omega
        have extracted : (ByteArray.mk (before ++ 93 :: after).toArray).extract (before.length + 1)
            (before.length + 1 + after.length) = ⟨after.toArray⟩ := by
          apply ByteArray.ext
          simp
        simp [Erlang.erlang.«binary_part/3», positive, ByteArray.size, start, stop, extracted]
        omega
      have front (before after : List UInt8) :
          Erlang.erlang.«binary_part/3» (.bitstring ⟨(before ++ 93 :: after).toArray⟩ 0
              (Lynx.Term.Bitstring.valid_aligned _)) (.integer 0) (.integer before.length) =
            .ok (.bitstring ⟨before.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        have positive : ¬ ((before.length : Int) < 0) := by omega
        have extracted : (ByteArray.mk (before ++ 93 :: after).toArray).extract 0 before.length =
            ⟨before.toArray⟩ := by
          apply ByteArray.ext
          simp
        simp [Erlang.erlang.«binary_part/3», positive, ByteArray.size, extracted]
        omega
      have shape (bytes : List UInt8) :
          Elixir.MDExPure.Parser.Callouts.«header/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.atom "nil") ∨
          ∃ (rt md fd : Lynx.Term) (ts : Int), Elixir.MDExPure.Parser.Callouts.«header/1»
              (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok (.map [(.atom "raw_type", rt), (.atom "metadata", md), (.atom "fold", fd),
              (.atom "title_start", .integer ts)]) ∧ 4 ≤ ts ∧ ts ≤ bytes.length := by
        match bytes with
        | [] =>
          left
          simp [Elixir.MDExPure.Parser.Callouts.«header/1», short [] (by simp), pure, Except.pure]
        | [a] =>
          left
          simp [Elixir.MDExPure.Parser.Callouts.«header/1», short [a] (by simp), pure, Except.pure]
        | a :: b :: rest =>
          have two := Lynx.Term.Bitstring.matchInteger_bytes [a, b] rest (Lynx.Term.Bitstring.valid_aligned _) 16
            (by simp)
          simp only [List.cons_append, List.nil_append, List.foldl] at two
          simp only [Elixir.MDExPure.Parser.Callouts.«header/1», two, Lynx.Term.Bitstring.extract_some, tail]
          split
          · by_cases present : (93 : UInt8) ∈ rest
            · obtain ⟨before, after, rfl, absent⟩ := List.eq_append_cons_of_mem present
              have found := Erlang.binary.match_first 93 before after absent
              simp only [found, bind, Except.bind]
              cases before with
              | nil =>
                left
                simp [Erlang.erlang.«>/2», pure, Except.pure]
              | cons c cs =>
                obtain ⟨fd, afterFold, foldEq, foldLe⟩ := folded after
                have following : Erlang.erlang.«binary_part/3»
                    (.bitstring ⟨(c :: (cs ++ 93 :: after)).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                    (.integer ((cs.length : Int) + 1 + 1))
                    (.integer ((cs.length : Int) + ((after.length : Int) + 1) + 1 - ((cs.length : Int) + 1) - 1)) =
                    .ok (.bitstring ⟨after.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
                  have remaining : (cs.length : Int) + ((after.length : Int) + 1) + 1 - ((cs.length : Int) + 1) - 1 =
                      after.length := by
                    omega
                  rw [remaining]
                  simpa using suffix (c :: cs) after
                have leading : Erlang.erlang.«binary_part/3»
                    (.bitstring ⟨(c :: (cs ++ 93 :: after)).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                    (.integer 0) (.integer ((cs.length : Int) + 1)) =
                    .ok (.bitstring ⟨(c :: cs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
                  simpa using front (c :: cs) after
                obtain ⟨rt, md, partEq⟩ := parted (c :: cs)
                have positive : compare ((cs.length : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
                rcases separated afterFold with none | ⟨remainder, some, remainderLe⟩
                · left
                  simp [Erlang.erlang.«>/2», Erlang.erlang.«+/2», Erlang.erlang.«-/2», Erlang.erlang.«byte_size/1»,
                    ByteArray.size, positive, following, leading, foldEq, none, pure, Except.pure]
                · right
                  refine ⟨rt, md, fd, 2 + ((cs.length : Int) + 1) + 1 + after.length - remainder, ?_, by omega,
                    by simp; omega⟩
                  simp [Erlang.erlang.«>/2», Erlang.erlang.«+/2», Erlang.erlang.«-/2», Erlang.erlang.«byte_size/1»,
                    ByteArray.size, positive, following, leading, foldEq, some, partEq, pure, Except.pure]
                  omega
            · left
              simp [Erlang.binary.match_absent 93 rest present, pure, Except.pure]
          · left
            rfl
      cases input <;> simp [«header_title_starts_inside:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «header_title_starts_inside:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        rcases shape bytes with none | ⟨rt, md, fd, ts, some, low, high⟩
        · simp [«header_title_starts_inside:ensures/1», none, «nil_or_inside?/2», pure, Except.pure, Lynx.Term.true]
        · have least : (compare ts 4).isGE = true := by
            cases order : compare ts 4 with
            | lt => exact absurd (Int.compare_eq_lt.mp order) (by omega)
            | eq => rfl
            | gt => rfl
          have most : (compare ts (bytes.length : Int)).isLE = true := by
            cases order : compare ts (bytes.length : Int) with
            | lt => rfl
            | eq => rfl
            | gt => exact absurd (Int.compare_eq_gt.mp order) (by omega)
          simp [«header_title_starts_inside:ensures/1», some, «nil_or_inside?/2», Lynx.Term.getMapKeys,
            Lynx.Term.compareExact_atoms, Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Erlang.erlang.«byte_size/1»,
            ByteArray.size, Lynx.Except.andAlso, pure, Except.pure, Lynx.Term.true, least, most]
      """
  end
end
