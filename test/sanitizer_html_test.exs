defmodule MDExPure.SanitizerHtmlTest do
  use ExUnit.Case, async: true

  alias MDExPure.Test.Html5lib

  for path <- Html5lib.files(), scripting <- [true, false] do
    test "#{Html5lib.name(path)} of html5lib-tests with scripting #{scripting}" do
      assert Html5lib.failures(unquote(path), unquote(scripting)) == []
    end
  end
end
