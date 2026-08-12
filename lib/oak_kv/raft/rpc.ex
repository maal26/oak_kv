defmodule OakKv.Raft.RPC do
  @moduledoc """
  The messages nodes exchange, one struct per message.

  Request and response are separate messages, never a call with a return
  value: a response may arrive after the candidate already moved on, and the
  `term` it carries is what lets the receiver decide whether it still matters.
  """

  defmodule RequestVote do
    @moduledoc "Sent by a candidate asking a peer for its vote."
    @type t :: %__MODULE__{}
    defstruct [:term, :candidate_id, :last_log_index, :last_log_term]
  end

  defmodule RequestVoteResult do
    @moduledoc "The answer to a `RequestVote`."
    @type t :: %__MODULE__{}
    defstruct [:term, :vote_granted]
  end

  defmodule AppendEntries do
    @moduledoc """
    Sent by the leader to replicate entries, and with an empty `entries` list as
    a heartbeat. Same message either way: one code path, not two.
    """

    defstruct [:term, :leader_id, :prev_log_index, :prev_log_term, :leader_commit, entries: []]
  end

  defmodule AppendEntriesResult do
    @moduledoc "The answer to an `AppendEntries`."

    defstruct [:term, :success]
  end
end
