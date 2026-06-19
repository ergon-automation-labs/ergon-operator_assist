defmodule BotArmyOperatorAssist.Context.Aggregator do
  @moduledoc """
  Fetches and aggregates context data from multiple sources.
  Parallelizes requests where possible to keep latency low.

  Sources:
    - Git: recent commits, change frequency, author patterns
    - Deployment: release history, success/rollback rates
    - Tests: pass/fail trends, coverage
    - Metrics: current load, latency, error rates
    - Outcomes: past decisions and their results
  """

  require Logger

  alias BotArmyOperatorAssist.Context.{
    GitSource,
    DeploymentSource,
    SystemSource,
    BlastRadiusSource
  }

  def fetch_context(sources) when is_list(sources) do
    # Group sources by type to parallelize fetch
    grouped = Enum.group_by(sources, &elem(&1, 0))

    results =
      grouped
      |> Enum.map(fn {source_type, reqs} ->
        Task.async(fn ->
          Enum.map(reqs, fn {_, params} ->
            fetch_source(source_type, params)
          end)
        end)
      end)
      |> Task.await_many(10_000)
      |> List.flatten()
      |> Enum.into(%{})

    {:ok, results}
  rescue
    e ->
      Logger.error("[Aggregator] Error fetching context: #{inspect(e)}")
      {:error, "Failed to fetch context: #{inspect(e)}"}
  end

  defp fetch_source(:git_history, params) do
    case GitSource.recent_commits(params["path"], params["limit"] || 20) do
      {:ok, commits} ->
        {:git_history,
         %{
           "commits" => commits,
           "change_frequency" => calculate_frequency(commits),
           "last_change" => get_last_change(commits)
         }}

      _ ->
        {:git_history, %{"error" => "git_unavailable"}}
    end
  end

  defp fetch_source(:deployment_history, params) do
    case DeploymentSource.recent_deploys(params["bot"], params["limit"] || 5) do
      {:ok, deploys} ->
        {:deployment_history,
         %{
           "recent_deploys" => deploys,
           "success_rate" => calculate_success_rate(deploys),
           "rollback_count" => count_rollbacks(deploys),
           "average_stability_days" => average_days_between_deploys(deploys)
         }}

      _ ->
        {:deployment_history, %{"error" => "deployment_data_unavailable"}}
    end
  end

  defp fetch_source(:system_health, _params) do
    case SystemSource.current_health() do
      {:ok, health} ->
        {:system_health, health}

      _ ->
        {:system_health, %{"error" => "health_check_failed"}}
    end
  end

  defp fetch_source(:blast_radius, params) do
    case BlastRadiusSource.analyze(params["bot"]) do
      {:ok, radius} ->
        {:blast_radius, radius}

      _ ->
        {:blast_radius, %{"error" => "blast_radius_unavailable"}}
    end
  end

  defp fetch_source(:test_results, params) do
    {:test_results,
     %{
       "status" => "pending",
       "message" => "Test result integration coming in Phase 2b"
     }}
  end

  defp fetch_source(:system_load, _params) do
    {:system_load,
     %{
       "queue_depth" => "querying_bridge...",
       "latency_p95" => "querying_metrics...",
       "error_rate" => "querying_metrics..."
     }}
  end

  defp fetch_source(:similar_outcomes, _params) do
    {:similar_outcomes,
     %{
       "status" => "pending",
       "message" => "Outcomes integration coming in Phase 2c"
     }}
  end

  defp fetch_source(source, _params) do
    {source, %{"status" => "not_implemented"}}
  end

  # Helper calculations
  defp calculate_frequency(commits) do
    case commits do
      [] -> "never"
      commits -> "#{length(commits)} commits in time window"
    end
  end

  defp get_last_change([]), do: nil

  defp get_last_change([commit | _]) do
    Map.get(commit, "timestamp", "unknown")
  end

  defp calculate_success_rate([]), do: 1.0

  defp calculate_success_rate(deploys) do
    successful =
      deploys
      |> Enum.count(&(Map.get(&1, "status") == "success"))

    successful / length(deploys)
  end

  defp count_rollbacks(deploys) do
    deploys
    |> Enum.count(&(Map.get(&1, "status") == "rollback"))
  end

  defp average_days_between_deploys([]), do: 0

  defp average_days_between_deploys(deploys) do
    case Enum.map(deploys, &parse_timestamp(&1)) do
      [] ->
        0

      timestamps ->
        timestamps
        |> Enum.sort(:desc)
        |> Enum.chunk_every(2, 1)
        |> Enum.take(length(timestamps) - 1)
        |> Enum.map(fn [t1, t2] ->
          DateTime.diff(t1, t2, :second) / 86_400
        end)
        |> Enum.sum()
        |> then(&(&1 / max(1, length(timestamps) - 1)))
        |> Float.round(1)
    end
  end

  defp parse_timestamp(%{"timestamp" => ts}) when is_binary(ts) do
    case DateTime.from_iso8601(ts) do
      {:ok, dt, _} -> dt
      _ -> DateTime.utc_now()
    end
  end

  defp parse_timestamp(_), do: DateTime.utc_now()
end
