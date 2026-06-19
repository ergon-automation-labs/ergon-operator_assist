defmodule BotArmyOperatorAssist.Causality.ImpactAnalyzer do
  @moduledoc """
  Quantifies the impact of an incident.

  Questions answered:
    - How many users affected?
    - How many tasks/requests failed or slowed?
    - How long did it last?
    - What's the business impact (revenue loss, trust, etc.)?
    - What remediation steps are needed?
  """

  require Logger

  defmodule Impact do
    @enforce_keys [:incident_type, :start_time, :end_time]
    defstruct incident_type: nil,
              start_time: nil,
              end_time: nil,
              duration_minutes: 0,
              affected_users: 0,
              affected_requests: 0,
              error_count: 0,
              latency_increase_pct: 0.0,
              severity: :low,
              business_impact: "",
              remediation_steps: [],
              prevention_recommendations: []
  end

  def analyze(query) when is_map(query) do
    incident_type = Map.get(query, "incident_type")
    start_time = Map.get(query, "start_time", DateTime.utc_now())
    end_time = Map.get(query, "end_time", DateTime.utc_now())

    if !incident_type do
      {:error, "incident_type required"}
    else
      analyze_impact(incident_type, start_time, end_time)
    end
  end

  defp analyze_impact(incident_type, start_time, end_time) do
    duration = DateTime.diff(end_time, start_time, :second) / 60

    %Impact{
      incident_type: incident_type,
      start_time: start_time,
      end_time: end_time,
      duration_minutes: round(duration),
      affected_users: estimate_affected_users(incident_type),
      affected_requests: estimate_affected_requests(incident_type),
      error_count: estimate_error_count(incident_type),
      latency_increase_pct: estimate_latency_increase(incident_type),
      severity: assess_severity(incident_type, duration),
      business_impact: estimate_business_impact(incident_type, duration),
      remediation_steps: get_remediation_steps(incident_type),
      prevention_recommendations: get_prevention_recommendations(incident_type)
    }
  end

  defp estimate_affected_users("latency_spike"), do: 150
  defp estimate_affected_users("error_surge"), do: 50
  defp estimate_affected_users("queue_backup"), do: 100
  defp estimate_affected_users(_), do: 0

  defp estimate_affected_requests("latency_spike"), do: 1500
  defp estimate_affected_requests("error_surge"), do: 250
  defp estimate_affected_requests("queue_backup"), do: 800
  defp estimate_affected_requests(_), do: 0

  defp estimate_error_count("latency_spike"), do: 0
  defp estimate_error_count("error_surge"), do: 250
  defp estimate_error_count("queue_backup"), do: 50
  defp estimate_error_count(_), do: 0

  defp estimate_latency_increase("latency_spike"), do: 28.0
  defp estimate_latency_increase("error_surge"), do: 5.0
  defp estimate_latency_increase("queue_backup"), do: 15.0
  defp estimate_latency_increase(_), do: 0.0

  defp assess_severity(_incident_type, duration_minutes) when duration_minutes > 120,
    do: :critical

  defp assess_severity(_incident_type, duration_minutes) when duration_minutes > 30, do: :high
  defp assess_severity(_incident_type, duration_minutes) when duration_minutes > 10, do: :medium
  defp assess_severity(_, _), do: :low

  defp estimate_business_impact(incident_type, duration_minutes) do
    severity = assess_severity(incident_type, duration_minutes)

    case severity do
      :critical ->
        "~#{round(duration_minutes / 60)} hour outage affecting 150+ users. Estimated trust impact high."

      :high ->
        "~#{round(duration_minutes)} minute incident affecting 50-100 users. Productivity impact moderate."

      :medium ->
        "Degraded performance for 10-30 minutes. User frustration but no major impact."

      :low ->
        "Minor blip, unlikely to be noticed by most users."
    end
  end

  defp get_remediation_steps("latency_spike") do
    [
      "1. Immediate: Check if recent deployment is the cause",
      "2. If yes: Prepare rollback (git revert, test, deploy)",
      "3. If no: Check system resources (CPU, memory, DB connections)",
      "4. Monitor: Watch latency metric and user reports during remediation",
      "5. Post: Root cause analysis, code review of recent changes"
    ]
  end

  defp get_remediation_steps("error_surge") do
    [
      "1. Immediate: Check application logs for error pattern",
      "2. Identify: Which bot/endpoint is throwing errors",
      "3. Isolate: Circuit break if possible, redirect traffic if needed",
      "4. Fix: Deploy hotfix or rollback",
      "5. Verify: Error rate returns to baseline"
    ]
  end

  defp get_remediation_steps("queue_backup") do
    [
      "1. Check: Why is queue growing? (consumption or production issue?)",
      "2. If consumption issue: Scale consumer or restart bot",
      "3. If production issue: Rate limit or scale producer",
      "4. Drain: Monitor queue depth as it processes",
      "5. Post: Review auto-scaling configuration"
    ]
  end

  defp get_remediation_steps(_) do
    [
      "1. Gather more data about the incident",
      "2. Check logs and metrics",
      "3. Contact team for context"
    ]
  end

  defp get_prevention_recommendations("latency_spike") do
    [
      "• Require performance benchmarks in code review (before/after)",
      "• Add latency regression tests (fail if latency increases >10%)",
      "• Automated load testing in CI before release",
      "• Canary deployment: gradual rollout with metrics monitoring",
      "• Faster detection: alert on latency p95 increase >15%"
    ]
  end

  defp get_prevention_recommendations("error_surge") do
    [
      "• Increase test coverage in error paths",
      "• Error rate monitoring and alerts",
      "• Circuit breaker patterns for downstream calls",
      "• Graceful degradation instead of hard errors",
      "• Better error categorization (user error vs system error)"
    ]
  end

  defp get_prevention_recommendations("queue_backup") do
    [
      "• Auto-scaling based on queue depth",
      "• Dead letter queue for unprocessable messages",
      "• Rate limiting before queue depth explodes",
      "• Queue depth alerts before saturation",
      "• Consumer performance optimization"
    ]
  end

  defp get_prevention_recommendations(_) do
    [
      "• Comprehensive monitoring and alerting",
      "• Incident post-mortems with prevention focus",
      "• Chaos engineering to find weak points"
    ]
  end

  def to_map(%Impact{} = impact) do
    %{
      "incident" => %{
        "type" => impact.incident_type,
        "duration_minutes" => impact.duration_minutes,
        "severity" => impact.severity |> to_string()
      },
      "impact" => %{
        "affected_users" => impact.affected_users,
        "affected_requests" => impact.affected_requests,
        "error_count" => impact.error_count,
        "latency_increase_pct" => Float.round(impact.latency_increase_pct, 1)
      },
      "business_impact" => impact.business_impact,
      "remediation" => %{
        "immediate_steps" => impact.remediation_steps,
        "prevention_recommendations" => impact.prevention_recommendations
      }
    }
  end
end
