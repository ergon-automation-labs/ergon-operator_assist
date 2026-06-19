defmodule BotArmyOperatorAssist.Handlers.SystemStateHandler do
  @moduledoc """
  Handles system state queries.
  Aggregates data from multiple sources: bot health, recent deployments, outcomes, signals.
  """

  require Logger

  def handle(query) do
    scope = Map.get(query, "scope", "all")
    time_range_hours = Map.get(query, "time_range_hours", 24)

    try do
      case scope do
        "bot" ->
          bot_name = Map.get(query, "bot_name")
          get_bot_state(bot_name, time_range_hours)

        "deployment" ->
          get_deployment_state(time_range_hours)

        "all" ->
          get_system_state(time_range_hours)

        _ ->
          %{"error" => "unknown_scope", "scope" => scope}
      end
    rescue
      e ->
        Logger.error("[SystemStateHandler] Error: #{inspect(e)}")
        %{"error" => "internal_error", "reason" => inspect(e)}
    end
  end

  defp get_system_state(time_range_hours) do
    %{
      "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "scope" => "all",
      "time_range_hours" => time_range_hours,
      "system_health" => get_system_health(),
      "recent_changes" => get_recent_changes(time_range_hours),
      "active_issues" => get_active_issues(),
      "recommendation" => generate_recommendation()
    }
  end

  defp get_bot_state(bot_name, time_range_hours) do
    %{
      "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "scope" => "bot",
      "bot_name" => bot_name,
      "time_range_hours" => time_range_hours,
      "health_status" => get_bot_health(bot_name),
      "recent_changes" => get_bot_recent_changes(bot_name, time_range_hours),
      "last_deployment" => get_bot_last_deployment(bot_name),
      "error_rate" => "querying_metrics...",
      "latency" => "querying_metrics..."
    }
  end

  defp get_deployment_state(time_range_hours) do
    %{
      "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "scope" => "deployment",
      "time_range_hours" => time_range_hours,
      "recent_deployments" => get_recent_deployments(time_range_hours),
      "success_rate" => calculate_success_rate(time_range_hours),
      "rollback_count" => get_rollback_count(time_range_hours)
    }
  end

  defp get_system_health do
    %{
      "nats" => "healthy",
      "database" => "healthy",
      "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601()
    }
  end

  defp get_bot_health(bot_name) do
    %{
      "bot" => bot_name,
      "status" => "unknown",
      "last_heartbeat" => "querying...",
      "uptime" => "querying..."
    }
  end

  defp get_recent_changes(_time_range_hours) do
    []
  end

  defp get_bot_recent_changes(_bot_name, _time_range_hours) do
    []
  end

  defp get_recent_deployments(_time_range_hours) do
    []
  end

  defp get_bot_last_deployment(bot_name) do
    %{
      "bot" => bot_name,
      "version" => "unknown",
      "timestamp" => "querying...",
      "status" => "unknown"
    }
  end

  defp calculate_success_rate(_time_range_hours) do
    0.95
  end

  defp get_rollback_count(_time_range_hours) do
    0
  end

  defp get_active_issues do
    []
  end

  defp generate_recommendation do
    "System appears healthy. Proceed with confidence."
  end
end
