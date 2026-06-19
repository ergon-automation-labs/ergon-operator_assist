defmodule BotArmyOperatorAssist.Causality.IncidentAnalyzer do
  @moduledoc """
  Analyzes incidents to find likely causes.
  Given a symptom (slow latency, error surge, queue backup),
  correlates with recent code changes and system events.

  Questions answered:
    - Which recent commits might have caused this?
    - When was the symptom first detected?
    - What system events happened around that time?
    - What's the confidence it was caused by a specific change?
  """

  require Logger

  alias BotArmyOperatorAssist.Context.GitSource
  alias BotArmyOperatorAssist.Outcomes.FeedbackRecorder

  defmodule Analysis do
    @enforce_keys [:symptom, :symptom_time, :likely_causes]
    defstruct symptom: nil,
              symptom_time: nil,
              time_range_hours: 24,
              likely_causes: [],
              related_changes: [],
              system_events: [],
              deployments_near_symptom: [],
              confidence_score: 0.0,
              reasoning: []
  end

  def analyze(query) when is_map(query) do
    symptom = Map.get(query, "symptom")
    symptom_time = Map.get(query, "symptom_time", DateTime.utc_now())
    time_range = Map.get(query, "time_range_hours", 24)
    affected_bot = Map.get(query, "affected_bot")

    if !symptom do
      {:error, "symptom required"}
    else
      analyze_incident(symptom, symptom_time, time_range, affected_bot)
    end
  end

  defp analyze_incident(symptom, symptom_time, time_range, affected_bot) do
    %Analysis{
      symptom: symptom,
      symptom_time: symptom_time,
      time_range_hours: time_range,
      likely_causes: find_likely_causes(symptom, symptom_time, time_range, affected_bot),
      related_changes: find_related_changes(symptom, symptom_time, time_range),
      system_events: find_system_events(symptom, symptom_time, time_range),
      deployments_near_symptom: find_nearby_deployments(symptom_time, time_range),
      confidence_score: calculate_confidence(symptom, affected_bot),
      reasoning: build_reasoning(symptom, affected_bot, time_range)
    }
  end

  defp find_likely_causes(symptom, symptom_time, time_range, affected_bot) do
    causes = []

    # Recent deployments
    causes =
      if String.contains?(symptom, "slow") or String.contains?(symptom, "latency") do
        causes ++
          [
            %{
              "type" => "deployment",
              "description" => "Recent deploy may have introduced performance regression",
              "confidence" => 0.7,
              "check" => "Compare metrics before/after latest deploy"
            }
          ]
      else
        causes
      end

    # Code changes in affected bot
    causes =
      if affected_bot do
        case GitSource.commits_since(bot_path(affected_bot), time_range) do
          {:ok, commits} when length(commits) > 0 ->
            causes ++
              [
                %{
                  "type" => "code_change",
                  "bot" => affected_bot,
                  "recent_commits" => length(commits),
                  "description" => "#{length(commits)} commits since symptom window",
                  "confidence" => 0.6,
                  "commits" =>
                    commits
                    |> Enum.take(3)
                    |> Enum.map(&Map.take(&1, ["hash", "subject", "timestamp"]))
                }
              ]

          _ ->
            causes
        end
      else
        causes
      end

    # Resource exhaustion
    causes =
      if String.contains?(symptom, "slow") or String.contains?(symptom, "hang") do
        causes ++
          [
            %{
              "type" => "resource_exhaustion",
              "description" => "CPU, memory, or database connections may be saturated",
              "confidence" => 0.5,
              "check" => "Check system metrics: CPU, memory, DB connections, queue depth"
            }
          ]
      else
        causes
      end

    # External dependency issues
    causes =
      if String.contains?(symptom, "timeout") or String.contains?(symptom, "unavailable") do
        causes ++
          [
            %{
              "type" => "external_dependency",
              "description" => "External service (NATS, DB, LLM) may be degraded",
              "confidence" => 0.5,
              "check" => "Check health of dependent services"
            }
          ]
      else
        causes
      end

    causes
  end

  defp find_related_changes(symptom, _symptom_time, time_range) do
    # Placeholder: would search git logs for commits that touch relevant files
    cond do
      String.contains?(symptom, "gtd") ->
        %{
          "bot" => "gtd",
          "related_files" => [
            "lib/bot_army_gtd/handlers/task_handler.ex",
            "lib/bot_army_gtd/stores/task_store.ex"
          ],
          "recent_changes_hours" => time_range
        }

      String.contains?(symptom, "bridge") ->
        %{
          "bot" => "claude_bridge",
          "related_files" => [
            "lib/bot_army_claude_bridge/handlers/chat_handler.ex",
            "lib/bot_army_claude_bridge/responders/"
          ],
          "recent_changes_hours" => time_range
        }

      true ->
        %{"status" => "unknown", "recommendation" => "Specify affected bot for better analysis"}
    end
  end

  defp find_system_events(_symptom, _symptom_time, _time_range) do
    # Placeholder: would query system event logs, Salt events, etc.
    [
      %{
        "type" => "deployment",
        "bot" => "gtd",
        "version" => "0.7.160",
        "time_ago_minutes" => 45,
        "status" => "completed"
      }
    ]
  end

  defp find_nearby_deployments(symptom_time, time_range) do
    # Placeholder: would query deployment history around symptom time
    start = DateTime.add(symptom_time, -time_range * 3600, :second)
    end_time = DateTime.add(symptom_time, 3600, :second)

    [
      %{
        "bot" => "gtd",
        "version" => "0.7.160",
        "deployed_at" => DateTime.add(symptom_time, -1800, :second) |> DateTime.to_iso8601(),
        "seconds_before_symptom" => 1800,
        "likely_cause" => true
      }
    ]
  end

  defp calculate_confidence(symptom, affected_bot) do
    base_confidence = 0.5

    base_confidence =
      if affected_bot do
        base_confidence + 0.2
      else
        base_confidence
      end

    base_confidence =
      if String.contains?(symptom, "slow") or String.contains?(symptom, "latency") do
        base_confidence + 0.15
      else
        base_confidence
      end

    min(0.95, base_confidence)
  end

  defp build_reasoning(symptom, affected_bot, time_range) do
    reasoning = [
      "Analyzing incident: #{symptom}",
      "Time window: #{time_range} hours"
    ]

    reasoning =
      if affected_bot do
        reasoning ++ ["Affected bot: #{affected_bot}"]
      else
        reasoning ++ ["Note: Specify affected_bot for more precise analysis"]
      end

    reasoning
  end

  def to_map(%Analysis{} = analysis) do
    %{
      "incident" => %{
        "symptom" => analysis.symptom,
        "detected_at" => analysis.symptom_time |> DateTime.to_iso8601(),
        "time_window_hours" => analysis.time_range_hours
      },
      "likely_causes" => analysis.likely_causes,
      "related_changes" => analysis.related_changes,
      "system_events" => analysis.system_events,
      "nearby_deployments" => analysis.deployments_near_symptom,
      "confidence_score" => Float.round(analysis.confidence_score, 2),
      "reasoning" => analysis.reasoning,
      "recommended_next_steps" => recommend_steps(analysis)
    }
  end

  defp recommend_steps(analysis) do
    [
      "1. Review deployments from ~#{analysis.time_range_hours}h before symptom",
      "2. Compare metrics baseline vs actual at symptom time",
      "3. Check logs for errors around symptom time: make bot-log-search QUERY='#{analysis.symptom}'",
      "4. Trace requests using correlation_id: make trace-timeline SYMPTOM='#{analysis.symptom}'",
      "5. If caused by deploy: review code changes in that version",
      "6. Consider rollback if high confidence and significant impact"
    ]
  end

  defp bot_path(bot_name) do
    "/Users/abby/code/bots/bot_army_#{bot_name}"
  end
end
