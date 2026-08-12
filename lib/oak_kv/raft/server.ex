defmodule OakKv.Raft.Server do
  @moduledoc """
  A Raft node as a `:gen_statem`.

  The role is the machine's own state, one function per role. Everything else
  lives in the `OakKv.Raft.State` struct, which travels unchanged when the role
  changes.
  """

  @behaviour :gen_statem

  require Logger

  alias OakKv.Raft.{Rules, State}
  alias OakKv.Raft.RPC.{AppendEntries, AppendEntriesResult, RequestVote, RequestVoteResult}

  @election_timeout_min 150
  @election_timeout_max 300

  @heartbeat_interval 50

  ## Starting a node

  def start_link(opts) do
    peers = Keyword.get(opts, :peers, [])

    :gen_statem.start_link({:local, __MODULE__}, __MODULE__, peers, [])
  end

  ## gen_statem callbacks

  @impl true
  def callback_mode do
    :state_functions
  end

  @impl true
  def init(peers) do
    data = %State{peers: peers}

    {:ok, :follower, data, [election_timeout_action()]}
  end

  ## One function per role

  def follower(:info, {:rpc, from, message}, data), do: handle_rpc(from, message, data)

  def follower(:state_timeout, :election, data), do: campaign(data)

  def candidate(:info, {:rpc, from, %RequestVoteResult{} = result}, data),
    do: count_vote(from, result, data)

  def candidate(:info, {:rpc, from, message}, data), do: handle_rpc(from, message, data)

  def candidate(:state_timeout, :election, data), do: campaign(data)

  def leader(:internal, :heartbeat, data), do: send_heartbeat(data)

  def leader(:state_timeout, :heartbeat, data), do: send_heartbeat(data)

  def leader(:info, {:rpc, from, message}, data), do: handle_rpc(from, message, data)

  ## Running for leader

  defp campaign(data) do
    {data, request} = Rules.start_election(data, Node.self())

    Logger.info("starting election on term #{data.current_term}")

    broadcast(data, request)

    {:next_state, :candidate, data, [election_timeout_action()]}
  end

  defp count_vote(from, result, data) do
    {data, outcome} = Rules.maybe_update_term(data, result.term)

    if outcome == :stepped_down do
      Logger.info("a voter is on a newer term, giving up this election")

      {:next_state, :follower, data, [election_timeout_action()]}
    else
      {data, vote_outcome} = Rules.handle_request_vote_result(data, from, result)

      Logger.info(
        "vote from #{from} granted=#{result.vote_granted}, #{vote_outcome} with " <>
          "#{MapSet.size(data.votes)} of #{length(data.peers) + 1}"
      )

      case vote_outcome do
        :elected ->
          Logger.info("elected leader of term #{data.current_term}")

          {:next_state, :leader, %State{data | leader_id: Node.self()},
           [{:next_event, :internal, :heartbeat}]}

        _ ->
          {:keep_state, data}
      end
    end
  end

  defp send_heartbeat(data) do
    heartbeat = %AppendEntries{
      term: data.current_term,
      leader_id: Node.self(),
      prev_log_index: 0,
      prev_log_term: 0,
      leader_commit: data.commit_index,
      entries: []
    }

    broadcast(data, heartbeat)

    {:keep_state_and_data, [heartbeat_action()]}
  end

  ## Answering a peer

  defp handle_rpc(from, %RequestVote{} = request, data) do
    {data, outcome} = Rules.maybe_update_term(data, request.term)
    {data, result} = Rules.handle_request_vote(data, request)

    reply(from, result)

    cond do
      outcome == :stepped_down ->
        Logger.info("deposed by #{from} on term #{request.term}, stepping down")

        {:next_state, :follower, data, [election_timeout_action()]}

      result.vote_granted ->
        Logger.info("voted for #{from} on term #{data.current_term}")

        {:keep_state, data, [election_timeout_action()]}

      true ->
        {:keep_state, data}
    end
  end

  defp handle_rpc(from, %AppendEntries{} = request, data) do
    {data, _outcome} = Rules.maybe_update_term(data, request.term)
    {data, result} = Rules.handle_append_entries(data, request)

    reply(from, result)

    if result.success do
      {:next_state, :follower, data, [election_timeout_action()]}
    else
      Logger.info("stale AppendEntries from #{from} on term #{request.term}, refused")

      {:keep_state, data}
    end
  end

  # Only a candidate counts votes, because follower -> leader is not a
  # transition. Everybody else still obeys the term gate, since a reply can
  # carry news of a newer term.
  defp handle_rpc(_from, %RequestVoteResult{} = result, data), do: obey_term_gate(result, data)

  # Phase 4 uses this to move next_index and match_index. Only the term gate
  # matters for now, but the clause has to exist or the leader crashes on the
  # first answer it gets.
  defp handle_rpc(_from, %AppendEntriesResult{} = result, data), do: obey_term_gate(result, data)

  defp obey_term_gate(result, data) do
    case Rules.maybe_update_term(data, result.term) do
      {data, :stepped_down} -> {:next_state, :follower, data, [election_timeout_action()]}
      {data, :unchanged} -> {:keep_state, data}
    end
  end

  ## Helpers

  defp broadcast(data, message) do
    Enum.each(data.peers, fn peer ->
      transport().send_rpc(Node.self(), peer, message)
    end)
  end

  defp reply(to, message) do
    transport().send_rpc(Node.self(), to, message)
  end

  defp election_timeout_action do
    {:state_timeout, Enum.random(@election_timeout_min..@election_timeout_max), :election}
  end

  defp heartbeat_action do
    {:state_timeout, @heartbeat_interval, :heartbeat}
  end

  defp transport do
    Application.get_env(:oak_kv, :transport, OakKv.Transport.Beam)
  end
end
