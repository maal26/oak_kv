defmodule OakKv.Transport do
  @moduledoc """
  Contract for delivering Raft RPCs between nodes.

  Every implementation is fire and forget: handing a message over never blocks
  the caller and never reports delivery failures. Raft does not need that
  guarantee — it recovers from lost messages by resending them.
  """

  @typedoc "A node taking part in the cluster."
  @type peer :: node()

  @doc """
  Delivers `message` to the Raft server running on `to`, on behalf of `from`.

  Returns `:ok` as soon as the message is handed over. A peer that is down,
  partitioned or slow must not slow down the sender.
  """
  @callback send_rpc(from :: peer(), to :: peer(), message :: term()) :: :ok
end
