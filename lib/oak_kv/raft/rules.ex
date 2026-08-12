defmodule OakKv.Raft.Rules do
  @moduledoc """
  Raft decisions as pure functions: state in, new state out. No process, no
  timer, no network — so the hard cases can be tested in a millisecond.
  """

  alias OakKv.Raft.State
  alias OakKv.Raft.RPC.{AppendEntries, AppendEntriesResult, RequestVote, RequestVoteResult}

  ## The term gate, applied to every message

  @doc """
  Rule 1: a term greater than ours means we are out of date.

  Adopts the term, forgets who we voted for (a new term is a new election) and
  forgets who the leader was. Returns `:stepped_down` when that happened, so
  the caller knows it has to become a follower.
  """
  @spec maybe_update_term(State.t(), non_neg_integer()) :: {State.t(), :stepped_down | :unchanged}
  def maybe_update_term(%State{} = state, term) when term > state.current_term do
    {%State{state | current_term: term, voted_for: nil, leader_id: nil}, :stepped_down}
  end

  def maybe_update_term(%State{} = state, _term), do: {state, :unchanged}

  ## Running for leader

  @doc """
  Becomes a candidate for the next term.

  Bumps the term, votes for itself (which is what makes `votes` start with one
  member) and forgets the old leader. Returns the `RequestVote` to broadcast.
  """
  @spec start_election(State.t(), node()) :: {State.t(), RequestVote.t()}
  def start_election(%State{} = state, candidate_id) do
    new_state = %State{
      state
      | current_term: state.current_term + 1,
        voted_for: candidate_id,
        votes: MapSet.new([candidate_id]),
        leader_id: nil
    }

    # Phase 4 reads these from the log. Every log is empty for now.
    request = %RequestVote{
      term: new_state.current_term,
      candidate_id: candidate_id,
      last_log_index: 0,
      last_log_term: 0
    }

    {new_state, request}
  end

  @doc """
  Counts an incoming vote and reports whether the election was won.

  Replies from another term are dropped: an answer to an election we already
  left must not count in the one we are running now.
  """
  @spec handle_request_vote_result(State.t(), node(), RequestVoteResult.t()) ::
          {State.t(), :elected | :waiting | :ignored}
  def handle_request_vote_result(%State{} = state, _from, %RequestVoteResult{term: term})
      when term != state.current_term do
    {state, :ignored}
  end

  def handle_request_vote_result(%State{} = state, _from, %RequestVoteResult{
        vote_granted: false
      }) do
    {state, :waiting}
  end

  def handle_request_vote_result(%State{} = state, from, %RequestVoteResult{}) do
    votes = MapSet.put(state.votes, from)
    new_state = %State{state | votes: votes}

    if MapSet.size(votes) >= majority(state) do
      {new_state, :elected}
    else
      {new_state, :waiting}
    end
  end

  ## Answering a peer

  @doc """
  Rule 3: grant the vote at most once per term.

  Assumes `maybe_update_term/2` has already run, so `current_term` is up to
  date. Always answers, and the answer always carries our own term: a refusal
  is how a stale sender finds out it is behind.
  """
  @spec handle_request_vote(State.t(), RequestVote.t()) :: {State.t(), RequestVoteResult.t()}
  def handle_request_vote(%State{} = state, %RequestVote{term: term})
      when term < state.current_term do
    request_vote_result = %RequestVoteResult{term: state.current_term, vote_granted: false}
    {state, request_vote_result}
  end

  def handle_request_vote(%State{voted_for: voted_for} = state, %RequestVote{
        candidate_id: candidate_id
      })
      when voted_for in [nil, candidate_id] do
    new_state = %State{state | voted_for: candidate_id}
    request_vote_result = %RequestVoteResult{term: state.current_term, vote_granted: true}
    {new_state, request_vote_result}
  end

  def handle_request_vote(%State{} = state, %RequestVote{}) do
    {state, %RequestVoteResult{term: state.current_term, vote_granted: false}}
  end

  @doc """
  Answers an `AppendEntries`, which doubles as the leader's heartbeat.

  Phase 4 adds the log consistency check here. For now a term that is not stale
  is enough, and the only lasting effect is recording who the leader is.
  """
  @spec handle_append_entries(State.t(), AppendEntries.t()) ::
          {State.t(), AppendEntriesResult.t()}
  def handle_append_entries(%State{} = state, %AppendEntries{term: term})
      when term < state.current_term do
    {state, %AppendEntriesResult{term: state.current_term, success: false}}
  end

  def handle_append_entries(%State{} = state, %AppendEntries{leader_id: leader_id}) do
    new_state = %State{state | leader_id: leader_id}

    {new_state, %AppendEntriesResult{term: state.current_term, success: true}}
  end

  ## Helpers

  # How many votes win an election. The node counts itself, so two peers mean a
  # cluster of three and a majority of two.
  defp majority(%State{peers: peers}), do: div(length(peers) + 1, 2) + 1
end
