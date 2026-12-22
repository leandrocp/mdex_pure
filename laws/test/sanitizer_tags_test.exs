defmodule MDExPureLaws.SanitizerTagsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias MDExPure.Sanitizer.Tags

  laws "svg_animation?" do
    law svg_animation_is_boolean(tag),
      requires: is_binary(tag),
      ensures: is_boolean(Tags.svg_animation?(tag)),
      proof: ~LEAN"""
      simp only [«svg_animation_is_boolean:ensures/1», Elixir.MDExPure.Sanitizer.Tags.«svg_animation?/1», Lynx.Term.isMember_cons,
        Lynx.Term.isMember_nil]
      repeat' split
      all_goals simp [Erlang.erlang.«is_boolean/1», Lynx.Term.true]
      """
  end
end
