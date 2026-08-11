defmodule OakKv.Store do
  use GenServer

  def start_link(args) do
    GenServer.start_link(__MODULE__, args, name: __MODULE__)
  end

  def put(key, value) do
    GenServer.call(__MODULE__, {:put, key, value})
  end

  def get(key) do
    GenServer.call(__MODULE__, {:get, key})
  end

  def delete(key) do
    GenServer.call(__MODULE__, {:delete, key})
  end

  def keys() do
    GenServer.call(__MODULE__, {:keys})
  end

  @impl true
  def init(_args) do
    {:ok, %{}}
  end

  @impl true
  def handle_call(command, _from, state) do
    {new_state, reply} = apply_command(state, command)

    {:reply, reply, new_state}
  end

  defp apply_command(state, {:put, key, value}) do
    new_state = Map.put(state, key, value)

    {new_state, :ok}
  end

  defp apply_command(state, {:get, key}) do
    value = Map.fetch(state, key)

    {state, value}
  end

  defp apply_command(state, {:delete, key}) do
    new_state = Map.delete(state, key)

    {new_state, :ok}
  end

  defp apply_command(state, {:keys}) do
    keys = Map.keys(state)

    {state, keys}
  end
end
