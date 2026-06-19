defmodule BotArmyOperatorAssist.Context.DeploymentSource do
  @moduledoc """
  Fetches deployment history from GitHub releases and Salt logs.
  Used to understand rollout patterns and success rates.
  """

  require Logger

  def recent_deploys(bot_name, limit \\ 5) do
    # Try GitHub releases first, fall back to git tags
    case fetch_from_github(bot_name, limit) do
      {:ok, deploys} -> {:ok, deploys}
      _ -> fetch_from_git_tags(bot_name, limit)
    end
  end

  def deployment_timeline(bot_name, hours \\ 72) do
    # Placeholder: would query Salt logs from /var/log/salt/minion
    # For now, derive from git tags in time window
    case System.cmd("git", ["tag", "-l", "--sort=-version:refname"],
           cd: "/Users/abby/code/bots/bot_army_#{bot_name}",
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        tags = String.split(String.trim(output), "\n") |> Enum.take(20)

        timeline =
          tags
          |> Enum.map(&fetch_tag_info(&1, bot_name))
          |> Enum.reject(&is_nil/1)

        {:ok, timeline}

      _ ->
        {:error, "deployment_data_unavailable"}
    end
  end

  defp fetch_from_github(bot_name, limit) do
    # Placeholder: would call GitHub API for bot_army/<bot> releases
    # For Phase 2, derive from git tags as proxy
    fetch_from_git_tags(bot_name, limit)
  end

  defp fetch_from_git_tags(bot_name, limit) do
    case System.cmd("git", ["tag", "-l", "--sort=-version:refname"],
           cd: "/Users/abby/code/bots/bot_army_#{bot_name}",
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        tags = output |> String.trim() |> String.split("\n") |> Enum.take(limit)

        deploys =
          tags
          |> Enum.map(&tag_to_deploy(&1, bot_name))
          |> Enum.reject(&is_nil/1)

        {:ok, deploys}

      _ ->
        Logger.warn("[DeploymentSource] Could not fetch tags for #{bot_name}")
        {:error, "git_unavailable"}
    end
  end

  defp tag_to_deploy(tag, bot_name) do
    case System.cmd("git", ["log", "-1", "--format=%aI%x00%s", tag],
           cd: "/Users/abby/code/bots/bot_army_#{bot_name}",
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        case String.split(String.trim(output), <<0>>, parts: 2) do
          [timestamp, message] ->
            %{
              "version" => tag,
              "timestamp" => timestamp,
              "status" => infer_status(message),
              "message" => String.slice(message, 0..60)
            }

          _ ->
            nil
        end

      _ ->
        nil
    end
  end

  defp fetch_tag_info(tag, bot_name) do
    tag_to_deploy(tag, bot_name)
  end

  defp infer_status(message) do
    msg_lower = String.downcase(message)

    cond do
      String.match?(msg_lower, ~r/rollback|revert|failed/) -> "rollback"
      String.match?(msg_lower, ~r/fix|critical|emergency/) -> "success_critical"
      String.match?(msg_lower, ~r/fix/) -> "success"
      true -> "success"
    end
  end

  def last_deploy_time(bot_name) do
    case System.cmd("git", ["log", "-1", "--format=%aI"],
           cd: "/Users/abby/code/bots/bot_army_#{bot_name}",
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        timestamp = String.trim(output)

        case DateTime.from_iso8601(timestamp) do
          {:ok, dt, _} ->
            hours_ago = DateTime.diff(DateTime.utc_now(), dt, :second) / 3600
            {:ok, %{"timestamp" => timestamp, "hours_ago" => Float.round(hours_ago, 1)}}

          _ ->
            {:error, "timestamp_parse_failed"}
        end

      _ ->
        {:error, "git_unavailable"}
    end
  end

  def rollback_frequency(bot_name, days \\ 30) do
    case System.cmd("git", ["log", "--all", "--grep=rollback", "--oneline"],
           cd: "/Users/abby/code/bots/bot_army_#{bot_name}",
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        count =
          output
          |> String.trim()
          |> String.split("\n")
          |> Enum.reject(&(String.trim(&1) == ""))
          |> length()

        {:ok, %{"rollback_count_30d" => count, "bot" => bot_name}}

      _ ->
        {:ok, %{"rollback_count_30d" => 0, "bot" => bot_name}}
    end
  end
end
