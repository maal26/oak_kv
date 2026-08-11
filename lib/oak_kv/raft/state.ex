defmodule OakKv.Raft.State do
  @moduledoc """
  Data a Raft node carries across every state of the machine.

  The node's role is not here: `:gen_statem` keeps it as the state itself, so
  becoming a leader changes the state and leaves this struct untouched.
  """

  # Persistent: must survive a crash. Phase 6 writes these to disk.
  # Volatile: rebuilt from scratch on boot.
  defstruct current_term: 0,
            voted_for: nil,
            log: [],
            peers: [],
            leader_id: [],
            votes: MapSet.new(),
            commit_index: 0,
            last_applied: 0

  @election_timeout_min 150
  @election_timeout_max 300

  defp election_timeout do
    Enum.random(@election_timeout_min..@election_timeout_max)
  end
end
