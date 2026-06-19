defmodule BotArmyOperatorAssist.Context.BlastRadiusSource do
  @moduledoc """
  Analyzes blast radius: which bots/systems depend on a given bot.
  Used to understand impact of deployment changes.
  """

  require Logger

  def analyze(bot_name) do
    {:ok,
     %{
       "bot" => bot_name,
       "direct_dependents" => find_direct_dependents(bot_name),
       "schema_dependencies" => find_schema_deps(bot_name),
       "library_dependents" => find_library_users(bot_name),
       "risk_level" => calculate_risk(bot_name)
     }}
  end

  defp find_direct_dependents(bot_name) do
    # Placeholder: would scan mix.exs files for local path dependencies
    # and NATS responder patterns for pub/sub subscriptions
    case grep_for_bot_references(bot_name) do
      {:ok, refs} -> refs
      _ -> []
    end
  end

  defp find_schema_deps(bot_name) do
    # Would scan .ex files for references to bot_name NATS subjects
    case grep_for_nats_subjects(bot_name) do
      {:ok, subjects} -> subjects
      _ -> []
    end
  end

  defp find_library_users(bot_name) do
    # If this is a library (bot_army_library_*), find which bots depend on it
    case is_library?(bot_name) do
      true -> find_library_consumers(bot_name)
      false -> []
    end
  end

  defp calculate_risk(bot_name) do
    case find_direct_dependents(bot_name) do
      [] -> "low"
      deps when length(deps) <= 3 -> "medium"
      _ -> "high"
    end
  end

  defp grep_for_bot_references(bot_name) do
    # Search for imports or function calls to bot_name modules
    pattern = "bot_army_#{bot_name}"

    case System.cmd("grep", ["-r", pattern, "--include=*.ex"],
           cd: "/Users/abby/code/bots",
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        refs =
          output
          |> String.trim()
          |> String.split("\n")
          |> Enum.reject(&(String.trim(&1) == ""))
          |> Enum.map(&extract_file(&1))
          |> Enum.uniq()

        {:ok, refs}

      _ ->
        {:ok, []}
    end
  end

  defp grep_for_nats_subjects(bot_name) do
    # Search for NATS subject strings that reference this bot
    case System.cmd("grep", ["-r", bot_name, "--include=*.ex"],
           cd: "/Users/abby/code/bots",
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        subjects =
          output
          |> String.trim()
          |> String.split("\n")
          |> Enum.reject(&(String.trim(&1) == ""))
          |> Enum.filter(&subject_line?/1)
          |> Enum.map(&extract_subject(&1))
          |> Enum.uniq()

        {:ok, subjects}

      _ ->
        {:ok, []}
    end
  end

  defp is_library?(bot_name) do
    String.starts_with?(bot_name, "library_")
  end

  defp find_library_consumers(lib_name) do
    # Search for library in mix.exs files
    pattern = "bot_army_#{lib_name}"

    case System.cmd("grep", ["-r", pattern, "--include=mix.exs"],
           cd: "/Users/abby/code/bots",
           stderr_to_stdout: true
         ) do
      {output, 0} ->
        output
        |> String.trim()
        |> String.split("\n")
        |> Enum.reject(&(String.trim(&1) == ""))
        |> Enum.map(&extract_bot_from_path/1)
        |> Enum.uniq()

      _ ->
        []
    end
  end

  defp extract_file(line) do
    case String.split(line, ":") do
      [path | _] ->
        case Regex.run(~r{bots/([^/]+)/}, path) do
          [_, bot] -> bot
          _ -> nil
        end

      _ ->
        nil
    end
  end

  defp extract_subject(line) do
    case Regex.run(~r{"([\w.]+)"}, line) do
      [_, subject] -> subject
      _ -> nil
    end
  end

  defp subject_line?(line) do
    String.match?(line, ~r/["'][\w.]+["']/)
  end

  defp extract_bot_from_path(line) do
    case Regex.run(~r{bots/([^/]+)/mix.exs}, line) do
      [_, bot] -> bot
      _ -> nil
    end
  end

  def risk_summary(radius) do
    case radius["risk_level"] do
      "low" ->
        "Low blast radius. Safe to deploy independently."

      "medium" ->
        "Medium risk. #{length(radius["direct_dependents"])} bots may be affected. Consider coordinated rollout."

      "high" ->
        "High blast radius. #{length(radius["direct_dependents"])} bots depend on this. Recommend batch deploy or staged rollout."

      _ ->
        "Unknown risk level."
    end
  end
end
