defmodule OakKv.Transport.Beam do
  @moduledoc """
  Real transport, on top of Erlang distribution.

  Delivers every RPC to the `OakKv.Raft.Server` process registered on the
  target node. Knows nothing about Raft: it only moves terms between nodes.
  """

  @behaviour OakKv.Transport

  @server OakKv.Raft.Server

  @impl true
  def send_rpc(from, to, message) do
    send({@server, to}, {:rpc, from, message})

    :ok
  end
end
