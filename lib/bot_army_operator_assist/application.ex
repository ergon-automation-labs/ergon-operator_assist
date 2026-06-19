defmodule BotArmyOperatorAssist.Application do
  @moduledoc """
  Operator Assist Bot application supervisor.
  Provides NATS-based operator decision support and system state aggregation.
  """

  use Application

  @env Mix.env()

  @impl true
  def start(_type, _args) do
    children =
      []
      |> maybe_add_consumer()

    opts = [strategy: :one_for_one, name: BotArmyOperatorAssist.Supervisor]
    Supervisor.start_link(children, opts)
  end

  defp maybe_add_consumer(children) do
    if @env == :test, do: children, else: [BotArmyOperatorAssist.NATS.Consumer | children]
  end
end
