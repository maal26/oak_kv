defmodule OakKvTest do
  use ExUnit.Case
  doctest OakKv

  test "greets the world" do
    assert OakKv.hello() == :world
  end
end
