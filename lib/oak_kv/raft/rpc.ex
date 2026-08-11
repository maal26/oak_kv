defmodule OakKv.Raft.RPC do
  @moduledoc """
  The messages nodes exchange, one struct per message.

  Request and response are separate messages, never a call with a return
  value: a response may arrive after the candidate already moved on, and the
  `term` it carries is what lets the receiver decide whether it still matters.
  """

  defmodule RequestVote do
    @moduledoc "Sent by a candidate asking a peer for its vote."

    defstruct [:term, :candidate_id, :last_log_index, :last_log_term]
  end

  defmodule RequestVoteResult do
    @moduledoc "The answer to a `RequestVote`."

    defstruct [:term, :vote_granted]
  end
end
