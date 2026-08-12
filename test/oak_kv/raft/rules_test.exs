defmodule OakKv.Raft.RulesTest do
  use ExUnit.Case, async: true

  alias OakKv.Raft.{State, Rules}
  alias OakKv.Raft.RPC.{RequestVote, RequestVoteResult}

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

  describe "handle_request_vote/2" do
    test "refuses a vote for a stale term" do
      state = %State{current_term: 2, voted_for: :a@node_name}
      request_vote = %RequestVote{candidate_id: :b@node_name, term: 1}

      {%State{} = new_state, %RequestVoteResult{} = result} =
        Rules.handle_request_vote(state, request_vote)

      assert result.vote_granted == false
      assert result.term == state.current_term
      assert new_state == state
    end

    test "grants the vote when none was cast this term" do
      candidate = :a@node_name
      state = %State{current_term: 1}
      request_vote = %RequestVote{candidate_id: candidate, term: 1}

      {%State{} = new_state, %RequestVoteResult{} = result} =
        Rules.handle_request_vote(state, request_vote)

      assert result.vote_granted == true
      assert result.term == state.current_term
      assert new_state.voted_for == candidate
    end

    test "grants the vote again to the same candidate" do
      candidate = :a@node_name
      state = %State{current_term: 1, voted_for: candidate}
      request_vote = %RequestVote{candidate_id: candidate, term: 1}

      {%State{} = new_state, %RequestVoteResult{} = result} =
        Rules.handle_request_vote(state, request_vote)

      assert result.vote_granted == true
      assert result.term == state.current_term
      assert new_state.voted_for == candidate
    end

    test "refuses a vote after voting for somebody else this term" do
      state = %State{current_term: 1, voted_for: :b@node_name}
      request_vote = %RequestVote{candidate_id: :a@node_name, term: 1}

      {%State{} = new_state, %RequestVoteResult{} = result} =
        Rules.handle_request_vote(state, request_vote)

      assert result.vote_granted == false
      assert result.term == state.current_term
      assert new_state == state
    end
  end

  describe "start_election/2" do
    test "bumps the term and votes for itself" do
      candidate = :a@node_name
      state = %State{}

      {new_state, _} = Rules.start_election(state, candidate)

      assert new_state.current_term == state.current_term + 1
      assert new_state.voted_for == candidate
      assert MapSet.member?(new_state.votes, candidate)
    end

    test "asks for votes on the new term" do
      candidate = :a@node_name
      state = %State{current_term: 1}

      {_, request_vote} = Rules.start_election(state, candidate)

      assert request_vote.term == state.current_term + 1
      assert request_vote.candidate_id == candidate
    end
  end
end
