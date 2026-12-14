defmodule MDExPureLaws.AnchorizerTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  @moduletag timeout: 300_000

  alias MDExPure.Anchorizer
  alias MDExPure.Unicode

  def unused?(chosen, reserved), do: chosen !== "" and chosen !== reserved

  laws "anchorize", options: [maxRecDepth: 100_000, maxHeartbeats: 4_000_000] do
    termination_suffix &Unicode.in_ranges?/4, ~LEAN"partial_fixpoint"
    termination_suffix &Anchorizer.choose/3, ~LEAN"partial_fixpoint"

    law empty_header_gets_an_unused_id(reserved),
      requires: is_binary(reserved),
      ensures: unused?(elem(Anchorizer.anchorize(Anchorizer.reserve(Anchorizer.new(), reserved), ""), 0), reserved),
      proof: ~LEAN"""
      have noChar : Lynx.Term.Bitstring.matchUtf8
          (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = none := by
        first
          | rfl
          | decide
          | simp [Lynx.Term.Bitstring.matchUtf8, Lynx.Term.Bitstring.toBits, Lynx.Term.Bitstring.decodeInteger]
      have lowered : Elixir.MDExPure.Unicode.«lowercase/1»
          (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        simp only [Elixir.MDExPure.Unicode.«lowercase/1»]
        rw [Elixir.MDExPure.Unicode.«lowercase/3».eq_def]
        simp [noChar, Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.matchEnd_byte_nil, pure,
          Except.pure]
      have kept : Elixir.MDExPure.Anchorizer.«keep_permitted/2»
          (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
          (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
            .ok (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        rw [Elixir.MDExPure.Anchorizer.«keep_permitted/2».eq_def]
        simp [noChar, Lynx.Term.Bitstring.matchInteger_byte_nil, Lynx.Term.Bitstring.matchEnd_byte_nil, pure,
          Except.pure]
      have struct (inner other : Lynx.Term) :
          Lynx.Term.mapPut (.atom "map") inner
              [(.atom "__struct__", .atom "Elixir.MapSet"), (.atom "map", other)] =
            [(.atom "__struct__", .atom "Elixir.MapSet"), (.atom "map", inner)] := by
        simp [Lynx.Term.mapPut]
      have hyphen : Lynx.Term.Bitstring.integerSegment (Lynx.Term.integer 45) (Lynx.Term.integer 8) 1 Bool.false =
          .ok (Lynx.Term.bitstring ⟨#[45]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        simpa using Lynx.Term.Bitstring.integerSegment_byte 45
      have afterHyphen (digits : List UInt8) :
          Lynx.Term.Bitstring.append (Lynx.Term.bitstring ⟨#[45]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
            (Lynx.Term.bitstring ⟨digits.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
              .ok (Lynx.Term.bitstring ⟨(45 :: digits).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        simpa using Lynx.Term.Bitstring.append_bytes [45] digits
      have afterEmpty (rest : List UInt8) :
          Lynx.Term.Bitstring.append (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
            (Lynx.Term.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
              .ok (Lynx.Term.bitstring ⟨rest.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        simpa using Lynx.Term.Bitstring.append_bytes [] rest
      have one : Erlang.erlang.«integer_to_binary/1» (.integer 1) =
          .ok (Lynx.Term.bitstring ⟨[49].toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        first
          | rfl
          | decide
      have two : Erlang.erlang.«integer_to_binary/1» (.integer 2) =
          .ok (Lynx.Term.bitstring ⟨[50].toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
        first
          | rfl
          | decide
      have same (left right : List UInt8) :
          Lynx.Term.compareExact
              (Lynx.Term.fuel (Lynx.Term.bitstring ⟨left.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
                (Lynx.Term.bitstring ⟨right.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)))
              (Lynx.Term.bitstring ⟨left.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (Lynx.Term.bitstring ⟨right.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .eq ↔ left = right := by
        rw [Lynx.Term.binary_compareExact_eq]
        constructor
        · intro equal
          have := congrArg (fun array : ByteArray => array.data.toList) equal
          simpa using this
        · rintro rfl
          rfl
      have differs (left right : List UInt8) (different : left ≠ right) :
          Erlang.erlang.«=/=/2» (Lynx.Term.bitstring ⟨left.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
              (Lynx.Term.bitstring ⟨right.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true := by
        rw [Erlang.erlang.«=/=/2_iff»]
        simp [Erlang.erlang.«=:=/2», same, different, Lynx.Term.true, Lynx.Term.false]
      cases reserved <;> simp [«empty_header_gets_an_unused_id:requires/1»] at requires
      rename_i storage last valid
      rcases last with ⟨last, lastLt⟩
      cases last with
      | succ last => simp at requires
      | zero =>
        obtain ⟨bytes, rfl⟩ : ∃ bytes : List UInt8, storage = ⟨bytes.toArray⟩ :=
          ⟨storage.data.toList, by simp⟩
        change «empty_header_gets_an_unused_id:ensures/1»
          (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true
        have taken : ∀ query : List UInt8,
            (Lynx.Term.mapLookup
              (Lynx.Term.mapPut (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) .nil
                [(Lynx.Term.bitstring ⟨([] : List UInt8).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _), .nil)])
              (.bitstring ⟨query.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))).isSome =
                decide (query = bytes ∨ query = []) := by
          intro query
          rw [Lynx.Term.mapLookup_mapPut]
          by_cases reservedOne : query = bytes <;> by_cases empty : query = [] <;>
            simp [Lynx.Term.mapLookup, same, reservedOne, empty]
        simp only [«empty_header_gets_an_unused_id:ensures/1», Elixir.MDExPure.Anchorizer.«new/0»,
          Elixir.MDExPure.Anchorizer.«reserve/2», pure, Except.pure, bind, Except.bind]
        simp [Elixir.MapSet.«put/2», Lynx.Term.getMapKeys, Erlang.sets.«add_element/2», Erlang.maps.«update/3»,
          Erlang.erlang.«is_map/1», pure]
        simp only [struct]
        generalize Lynx.Term.mapPut (.bitstring ⟨bytes.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) .nil
          [(Lynx.Term.bitstring ⟨([] : List UInt8).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _), .nil)] = set
          at taken ⊢
        have member (query : List UInt8) :
            Elixir.MapSet.«member?/2»
                (Lynx.Term.map [(.atom "__struct__", .atom "Elixir.MapSet"), (.atom "map", .map set)])
                (.bitstring ⟨query.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
              .ok (if query = bytes ∨ query = [] then Lynx.Term.atom "true" else Lynx.Term.atom "false") := by
          simp [Elixir.MapSet.«member?/2», Lynx.Term.getMapKeys, Erlang.sets.«is_element/2», taken, Lynx.Term.true,
            Lynx.Term.false]
        have chosen : ∃ (id : List UInt8) (uniq : Int),
            Elixir.MDExPure.Anchorizer.«choose/3»
                (Lynx.Term.bitstring ⟨([] : List UInt8).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer 0)
                (Lynx.Term.map [(.atom "__struct__", .atom "Elixir.MapSet"), (.atom "map", .map set)]) =
              .ok (.tuple #[.bitstring ⟨id.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _), .integer uniq]) ∧
            id ≠ [] ∧ id ≠ bytes := by
          rw [Elixir.MDExPure.Anchorizer.«choose/3».eq_def]
          have emptyTaken : Elixir.MapSet.«member?/2»
              (Lynx.Term.map [(.atom "__struct__", .atom "Elixir.MapSet"), (.atom "map", .map set)])
              (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.atom "true") := by
            simpa using member []
          simp only [Erlang.erlang.«==/2_integers», bind, Except.bind, pure, Except.pure]
          simp [emptyTaken, Lynx.Term.true]
          rw [Elixir.MDExPure.Anchorizer.«choose/3».eq_def]
          simp only [Erlang.erlang.«==/2_integers», bind, Except.bind, pure, Except.pure]
          by_cases isOne : bytes = [45, 49]
          · have oneTaken : Elixir.MapSet.«member?/2»
                (Lynx.Term.map [(.atom "__struct__", .atom "Elixir.MapSet"), (.atom "map", .map set)])
                (Lynx.Term.bitstring ⟨#[45, 49]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.atom "true") := by
              simpa [isOne] using member [45, 49]
            have twoFree : Elixir.MapSet.«member?/2»
                (Lynx.Term.map [(.atom "__struct__", .atom "Elixir.MapSet"), (.atom "map", .map set)])
                (Lynx.Term.bitstring ⟨#[45, 50]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.atom "false") := by
              simpa [isOne] using member [45, 50]
            refine ⟨[45, 50], ⟨2, ?_⟩, by simp, by simp [isOne]⟩
            simp [one, Lynx.Term.Bitstring.binarySegment_aligned, hyphen, afterHyphen, afterEmpty, oneTaken,
              Lynx.Term.false]
            rw [Elixir.MDExPure.Anchorizer.«choose/3».eq_def]
            simp only [Erlang.erlang.«==/2_integers», bind, Except.bind, pure, Except.pure]
            simp [two, Lynx.Term.Bitstring.binarySegment_aligned, hyphen, afterHyphen, afterEmpty, twoFree,
              Lynx.Term.false]
          · have oneFree : Elixir.MapSet.«member?/2»
                (Lynx.Term.map [(.atom "__struct__", .atom "Elixir.MapSet"), (.atom "map", .map set)])
                (Lynx.Term.bitstring ⟨#[45, 49]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok (.atom "false") := by
              have other : ¬ ([45, 49] : List UInt8) = bytes := fun equal => isOne equal.symm
              simpa [other] using member [45, 49]
            refine ⟨[45, 49], ⟨1, ?_⟩, by simp, fun equal => isOne equal.symm⟩
            simp [one, Lynx.Term.Bitstring.binarySegment_aligned, hyphen, afterHyphen, afterEmpty, oneFree,
              Lynx.Term.false]
        obtain ⟨id, uniq, picked, nonempty, notReserved⟩ := chosen
        have picked : Elixir.MDExPure.Anchorizer.«choose/3»
            (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) (.integer 0)
            (Lynx.Term.map [(.atom "__struct__", .atom "Elixir.MapSet"), (.atom "map", .map set)]) =
              .ok (.tuple #[.bitstring ⟨id.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _), .integer uniq]) := by
          simpa using picked
        have anchored : ∃ state : Lynx.Term,
            Elixir.MDExPure.Anchorizer.«anchorize/2»
                (Lynx.Term.tuple
                  #[Lynx.Term.map [(.atom "__struct__", .atom "Elixir.MapSet"), (.atom "map", .map set)],
                    Lynx.Term.map []])
                (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) =
              .ok (.tuple #[.bitstring ⟨id.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _), state]) := by
          simp [Elixir.MDExPure.Anchorizer.«anchorize/2», lowered, kept, Elixir.Map.«get/3», Lynx.Term.getMapKeys,
            picked, Elixir.MapSet.«put/2», Erlang.sets.«add_element/2», Erlang.maps.«update/3»,
            Erlang.erlang.«is_map/1», Erlang.maps.«put/3», pure, Except.pure, bind]
        obtain ⟨state, anchored⟩ := anchored
        have notEmpty : Erlang.erlang.«=/=/2» (Lynx.Term.bitstring ⟨id.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _))
            (Lynx.Term.bitstring ⟨#[]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) = .ok Lynx.Term.true :=
          differs id [] nonempty
        have notTaken := differs id bytes notReserved
        simp only [anchored]
        simp [Erlang.erlang.«element/2», «unused?/2», Lynx.Except.andAlso, notEmpty, notTaken, Lynx.Term.true]
      """
  end
end
