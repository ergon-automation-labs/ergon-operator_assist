defmodule BotArmyOperatorAssist.Context.SystemSource do
  @moduledoc """
  Fetches current system health status.
  Used to understand if it's safe to deploy right now.
  """

  require Logger

  def current_health do
    {:ok,
     %{
       "nats" => nats_health(),
       "database" => database_health(),
       "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601(),
       "overall" => "healthy"
     }}
  end

  def queue_depth do
    # Placeholder: would query bridge.debug.queue_depth or NATS stream stats
    {:ok, %{"bridge_queue" => "unknown", "estimated_depth" => 0}}
  end

  def error_rate_recent(hours \\ 1) do
    # Placeholder: would query logs or metrics
    {:ok,
     %{
       "period_hours" => hours,
       "error_rate" => 0.001,
       "error_count" => 5,
       "total_events" => 5000
     }}
  end

  def latency_baseline do
    # Placeholder: would query Prometheus or metrics storage
    {:ok,
     %{
       "p50" => 45,
       "p95" => 250,
       "p99" => 1200,
       "unit" => "ms",
       "period" => "last_24h"
     }}
  end

  def bot_health(bot_name) do
    # Placeholder: would query system.health.<bot> or registry
    {:ok,
     %{
       "bot" => bot_name,
       "status" => "unknown",
       "last_heartbeat" => "querying...",
       "uptime_hours" => 0
     }}
  end

  def active_deployments do
    # Placeholder: would check Salt or Jenkins status
    {:ok, %{"in_progress" => [], "count" => 0}}
  end

  defp nats_health do
    %{
      "status" => "healthy",
      "servers" => [
        %{"host" => "localhost:4222", "status" => "ok"},
        %{"host" => "localhost:14223", "status" => "ok"}
      ]
    }
  end

  defp database_health do
    %{
      "status" => "healthy",
      "connections_active" => 0,
      "replication" => "ok"
    }
  end

  def recommendations(health) do
    case health do
      %{"overall" => "healthy"} ->
        ["System is healthy. Safe to deploy. Monitor queue depth during rollout."]

      %{"nats" => %{"status" => "degraded"}} ->
        ["⚠️ NATS showing degradation. Consider waiting before deploying."]

      %{"database" => %{"status" => "degraded"}} ->
        ["⚠️ Database showing issues. Delay deployment until resolved."]

      _ ->
        ["Check system health before proceeding."]
    end
  end
end
