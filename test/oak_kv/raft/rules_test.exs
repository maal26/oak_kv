defmodule OakKv.Raft.RulesTest do
  use ExUnit.Case, async: true

  alias OakKv.Raft.{State, Rules}

  describe "maybe_update_term/2" do
    test "adopts a greater term and reports stepping down" do
      node = :a@node_name
      current_state = %State{current_term: 1, voted_for: node, leader_id: node}
      new_term = 2

      {%State{} = new_state, value} = Rules.maybe_update_term(current_state, new_term)

      assert new_state.current_term == new_term
      assert new_state.voted_for == nil
      assert new_state.leader_id == nil
      assert value == :stepped_down
    end

    test "keeps the state untouched on an equal term" do
      node = :a@node_name
      current_state = %State{current_term: 1, voted_for: node, leader_id: node}

      {%State{} = new_state, value} =
        Rules.maybe_update_term(current_state, current_state.current_term)

      assert current_state == new_state
      assert value == :unchanged
    end

    test "keeps the state untouched on a smaller term" do
      node = :a@node_name
      current_state = %State{current_term: 2, voted_for: node, leader_id: node}
      old_term = 1

      {%State{} = new_state, value} = Rules.maybe_update_term(current_state, old_term)

      assert current_state == new_state
      assert value == :unchanged
    end
  end
end
