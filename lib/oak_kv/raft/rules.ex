defmodule OakKv.Raft.Rules do
  @moduledoc """
  Raft decisions as pure functions: state in, new state out. No process, no
  timer, no network — so the hard cases can be tested in a millisecond.
  """

  alias OakKv.Raft.State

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
end
