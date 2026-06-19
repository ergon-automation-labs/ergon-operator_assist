defmodule BotArmyOperatorAssist.Handlers.UnifiedPerspectiveHandler do
  @moduledoc """
  Unified Operator Perspective: threads together causality to answer:
  "Why did X happen? What changed? What was the impact? What do we do now?"

  Combines:
    - IncidentAnalyzer: Find likely causes
    - CausalityTracer: Build timeline of events
    - ImpactAnalyzer: Quantify damage
    - Phase 3 learnings: Predict similar issues
    - Phase 2 context: Related code changes
    - Phase 1 system state: Baseline comparison

  Returns a complete narrative: problem → root cause → impact → solution → prevention
  """

  require Logger

  alias BotArmyOperatorAssist.Causality.{
    IncidentAnalyzer,
    CausalityTracer,
    ImpactAnalyzer
  }

  def handle(query) when is_map(query) do
    try do
      symptom = Map.get(query, "symptom")

      if !symptom do
        %{
          "error" => "symptom required",
          "example" => "bridge.chat_slow",
          "affected_bot" => "claude_bridge"
        }
      else
        analyze_unified(query, symptom)
      end
    rescue
      e ->
        Logger.error("[UnifiedPerspective] Error: #{inspect(e)}")
        %{"error" => "analysis_failed", "reason" => inspect(e)}
    end
  end

  defp analyze_unified(query, symptom) do
    time_range = Map.get(query, "time_range_hours", 24)
    affected_bot = Map.get(query, "affected_bot")

    # Analyze incident causes
    incident_analysis =
      IncidentAnalyzer.analyze(%{
        "symptom" => symptom,
        "time_range_hours" => time_range,
        "affected_bot" => affected_bot
      })

    # Build causality timeline
    timeline =
      CausalityTracer.build_timeline(%{
        "symptom" => symptom,
        "time_range_hours" => time_range
      })

    # Analyze business impact
    impact =
      ImpactAnalyzer.analyze(%{
        "incident_type" => categorize_incident(symptom),
        "start_time" => DateTime.add(DateTime.utc_now(), -time_range * 3600, :second),
        "end_time" => DateTime.utc_now()
      })

    # Synthesize into unified response
    %{
      "unified_perspective" => %{
        "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601(),
        "symptom" => symptom,
        "affected_bot" => affected_bot || "unknown",
        "time_window_hours" => time_range
      },
      "executive_summary" => build_executive_summary(incident_analysis, impact),
      "root_cause_analysis" => build_rca(incident_analysis, timeline),
      "timeline" => CausalityTracer.to_map(timeline),
      "impact" => ImpactAnalyzer.to_map(impact),
      "incident_analysis" => IncidentAnalyzer.to_map(incident_analysis),
      "decision_support" => build_decision_support(incident_analysis, impact),
      "prevention_strategy" => build_prevention(impact)
    }
  end

  defp build_executive_summary(incident_analysis, impact) do
    """
    ## What Happened

    #{build_what_summary(incident_analysis)}

    ## Root Cause

    #{build_cause_summary(incident_analysis)}

    ## Impact

    #{build_impact_summary(impact)}

    ## Recommended Action

    #{build_action_summary(impact)}
    """
  end

  defp build_what_summary(incident_analysis) do
    case incident_analysis do
      %IncidentAnalyzer.Analysis{likely_causes: causes}
      when is_list(causes) and length(causes) > 0 ->
        first_cause = List.first(causes)
        "Incident detected: #{first_cause["description"] || ~c"Unknown issue detected"}"

      _ ->
        "Incident detected but cause unclear. Gathering more data..."
    end
  end

  defp build_cause_summary(incident_analysis) do
    case incident_analysis do
      %IncidentAnalyzer.Analysis{likely_causes: causes}
      when is_list(causes) and length(causes) > 0 ->
        first_cause = List.first(causes)
        confidence_pct = (first_cause["confidence"] * 100) |> round()

        "**#{first_cause["type"] |> String.upcase()}** (#{confidence_pct}% confidence): #{first_cause["description"]}"

      _ ->
        "Root cause undetermined. More data needed."
    end
  end

  defp build_impact_summary(impact) do
    %{
      affected_users: users,
      affected_requests: requests,
      severity: sev,
      duration_minutes: duration
    } =
      impact

    "#{sev |> to_string() |> String.upcase()} severity incident lasting #{duration} minutes, affecting #{users} users and #{requests} requests."
  end

  defp build_action_summary(impact) do
    %{remediation_steps: steps} = impact

    steps
    |> Enum.take(3)
    |> Enum.join("\n")
  end

  defp build_rca(incident_analysis, timeline) do
    %{
      "likely_causes" => incident_analysis.likely_causes,
      "evidence" => timeline.causal_chain,
      "contributing_factors" => timeline.contributing_factors,
      "root_cause" => timeline.root_cause,
      "confidence_score" => incident_analysis.confidence_score
    }
  end

  defp build_decision_support(incident_analysis, impact) do
    %IncidentAnalyzer.Analysis{likely_causes: likely_causes} = incident_analysis
    %ImpactAnalyzer.Impact{remediation_steps: steps} = impact

    %{
      "immediate_action" => determine_immediate_action(impact),
      "escalation_needed" => impact.severity in [:high, :critical],
      "rollback_recommended" => should_recommend_rollback(likely_causes),
      "next_steps" => steps,
      "stakeholders_to_notify" =>
        ["#bot-army", "#incidents"] |> Enum.filter(fn _ -> impact.severity != :low end)
    }
  end

  defp build_prevention(impact) do
    %ImpactAnalyzer.Impact{
      prevention_recommendations: recommendations,
      incident_type: incident_type
    } =
      impact

    %{
      "incident_type" => incident_type,
      "prevention_recommendations" => recommendations,
      "suggested_improvements" => [
        "Add monitoring for this metric",
        "Implement alerting threshold",
        "Add regression tests",
        "Document runbook for remediation"
      ]
    }
  end

  defp categorize_incident("latency" <> _), do: "latency_spike"
  defp categorize_incident("slow" <> _), do: "latency_spike"
  defp categorize_incident("error" <> _), do: "error_surge"
  defp categorize_incident("queue" <> _), do: "queue_backup"
  defp categorize_incident("timeout" <> _), do: "timeout_surge"
  defp categorize_incident(_), do: "unknown"

  defp determine_immediate_action(impact) do
    case impact.severity do
      :critical ->
        "🔴 CRITICAL: Immediate action required. Prepare to rollback if deployed within past 3 hours."

      :high ->
        "🟠 HIGH: Urgent investigation. Check recent deployments and system metrics."

      :medium ->
        "🟡 MEDIUM: Monitor closely. Investigate root cause within next hour."

      :low ->
        "🟢 LOW: Monitor. Not urgent but investigate when convenient."
    end
  end

  defp should_recommend_rollback(likely_causes) do
    likely_causes
    |> Enum.any?(fn cause ->
      Map.get(cause, "type") == "deployment" and Map.get(cause, "confidence", 0) >= 0.7
    end)
  end
end
