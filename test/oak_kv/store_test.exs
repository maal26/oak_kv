defmodule OakKv.StoreTest do
  use ExUnit.Case, async: true

  alias OakKv.Store

  describe "apply_command/2" do
    test "put stores the value and replies :ok" do
      {new_state, reply} = Store.apply_command(%{}, {:put, "a", 1})

      assert new_state == %{"a" => 1}
      assert reply == :ok
    end

    test "put overwrites an existing key" do
      state = %{"a" => 1}
      {new_state, reply} = Store.apply_command(state, {:put, "a", 2})

      assert new_state == %{"a" => 2}
      assert reply == :ok
    end

    test "get returns the value when the key exists" do
      {state, _} = Store.apply_command(%{}, {:put, "a", 1})
      {state, value} = Store.apply_command(state, {:get, "a"})

      assert state == %{"a" => 1}
      assert value == {:ok, 1}
    end

    test "get returns :error when the key is missing" do
      {state, value} = Store.apply_command(%{}, {:get, "a"})

      assert state == %{}
      assert value == :error
    end

    test "delete removes the key and replies :ok" do
      state = %{"a" => 1, "b" => 2, "c" => 3}
      {new_state, value} = Store.apply_command(state, {:delete, "b"})

      assert new_state == %{"a" => 1, "c" => 3}
      assert value == :ok
    end

    test "delete is a no-op when the key is missing" do
      state = %{"a" => 1}
      {new_state, reply} = Store.apply_command(state, {:delete, "zzz"})

      assert new_state == state
      assert reply == :ok
    end

    test "keys returns every key" do
      state = %{"a" => 1, "b" => 2, "c" => 3}
      {_, value} = Store.apply_command(state, {:keys})

      assert Enum.sort(value) == ["a", "b", "c"]
    end
  end
end
