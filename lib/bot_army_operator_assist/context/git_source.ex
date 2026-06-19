defmodule BotArmyOperatorAssist.Context.GitSource do
  @moduledoc """
  Fetches git history and change patterns.
  Used to understand what's being deployed and risk of regression.
  """

  require Logger

  def recent_commits(path, limit \\ 20) do
    case System.cmd(
           "git",
           ["log", "--format=%H%x00%an%x00%ae%x00%aI%x00%s", "-n", to_string(limit)],
           cd: path,
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        commits =
          output
          |> String.trim()
          |> String.split("\n")
          |> Enum.reject(&(String.trim(&1) == ""))
          |> Enum.map(&parse_commit_line/1)

        {:ok, commits}

      {_output, code} ->
        Logger.warn("[GitSource] git log failed with code #{code} for #{path}")
        {:error, "git_unavailable"}
    end
  end

  def commits_since(path, time_ago_hours) do
    hours_ago = time_ago_hours |> to_string()
    since = "--since=#{hours_ago} hours ago"

    case System.cmd("git", ["log", since, "--format=%H%x00%an%x00%aI%x00%s", "-n", "50"],
           cd: path,
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        commits =
          output
          |> String.trim()
          |> String.split("\n")
          |> Enum.reject(&(String.trim(&1) == ""))
          |> Enum.map(&parse_commit_line/1)

        {:ok, commits}

      _ ->
        {:error, "git_unavailable"}
    end
  end

  def files_changed(path, since_hours \\ 24) do
    since = "--since=#{since_hours} hours ago"

    case System.cmd("git", ["diff", "--name-only", since],
           cd: path,
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        files =
          output
          |> String.trim()
          |> String.split("\n")
          |> Enum.reject(&(String.trim(&1) == ""))

        {:ok, files}

      _ ->
        {:error, "git_unavailable"}
    end
  end

  def change_summary(path, since_hours \\ 24) do
    since = "--since=#{since_hours} hours ago"

    case System.cmd("git", ["log", since, "--stat", "--oneline"],
           cd: path,
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        lines = String.split(output, "\n")
        insertions = count_insertions(lines)
        deletions = count_deletions(lines)

        {:ok,
         %{
           "insertions" => insertions,
           "deletions" => deletions,
           "net_change" => insertions - deletions,
           "since_hours" => since_hours
         }}

      _ ->
        {:error, "git_unavailable"}
    end
  end

  def authors_active(path, limit_hours \\ 24) do
    since = "--since=#{limit_hours} hours ago"

    case System.cmd("git", ["log", since, "--format=%an"],
           cd: path,
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        authors =
          output
          |> String.trim()
          |> String.split("\n")
          |> Enum.reject(&(String.trim(&1) == ""))
          |> Enum.frequencies()
          |> Enum.sort_by(&elem(&1, 1), :desc)

        {:ok, authors}

      _ ->
        {:error, "git_unavailable"}
    end
  end

  # Helpers
  defp parse_commit_line(line) do
    case String.split(line, <<0>>, parts: 5) do
      [hash, author, _email, timestamp, subject] ->
        %{
          "hash" => String.slice(hash, 0..6),
          "author" => author,
          "timestamp" => timestamp,
          "subject" => String.slice(subject, 0..70)
        }

      _ ->
        nil
    end
  end

  defp count_insertions(lines) do
    lines
    |> Enum.map(fn line ->
      case Regex.run(~r/(\d+) insertion/, line) do
        [_, count] -> String.to_integer(count)
        _ -> 0
      end
    end)
    |> Enum.sum()
  end

  defp count_deletions(lines) do
    lines
    |> Enum.map(fn line ->
      case Regex.run(~r/(\d+) deletion/, line) do
        [_, count] -> String.to_integer(count)
        _ -> 0
      end
    end)
    |> Enum.sum()
  end
end
