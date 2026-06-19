defmodule BotArmyOperatorAssist.Causality.CausalityTracer do
  @moduledoc """
  Traces causality: builds a timeline connecting code changes → deployment → metric shifts → user impact.

  Timeline structure:
    - t=0h: Developer commits code change
    - t=1h: Code pushed, tests pass
    - t=2h: Release published
    - t=3h: Deployed to production
    - t=3.5h: Metric shift detected (latency +50ms)
    - t=4h: User reports slowness in Discord
    - t=5h: Rollback initiated
    - t=6h: Metrics back to baseline

  Each event linked with:
    - Timestamp
    - Actor (who/what triggered it)
    - Impact (what changed)
    - Confidence that it's part of causal chain
  """

  require Logger

  defmodule Timeline do
    @enforce_keys [:symptom, :time_range_hours]
    defstruct symptom: nil,
              time_range_hours: 24,
              events: [],
              causal_chain: [],
              contributing_factors: [],
              root_cause: nil,
              confidence: 0.0,
              narrative: []
  end

  def build_timeline(query) when is_map(query) do
    symptom = Map.get(query, "symptom")
    time_range = Map.get(query, "time_range_hours", 24)

    if !symptom do
      {:error, "symptom required"}
    else
      trace_timeline(symptom, time_range)
    end
  end

  defp trace_timeline(symptom, time_range) do
    now = DateTime.utc_now()
    start_time = DateTime.add(now, -time_range * 3600, :second)

    %Timeline{
      symptom: symptom,
      time_range_hours: time_range,
      events: collect_timeline_events(symptom, start_time, now),
      causal_chain: extract_causal_chain(symptom, start_time, now),
      contributing_factors: identify_factors(symptom),
      root_cause: identify_root_cause(symptom),
      confidence: assess_confidence(symptom),
      narrative: build_narrative(symptom)
    }
  end

  defp collect_timeline_events(symptom, start_time, end_time) do
    # Placeholder: would fetch from multiple sources
    # - Git commits (git log)
    # - Deployment logs (GitHub releases, Salt logs)
    # - Metric changes (Prometheus)
    # - Application logs (grep for errors)
    # - User reports (Discord, PARA)

    hours_back = DateTime.diff(end_time, start_time, :second) / 3600

    [
      %{
        "timestamp" =>
          DateTime.add(end_time, -(hours_back - 0.5) * 3600, :second) |> DateTime.to_iso8601(),
        "type" => "code_commit",
        "actor" => "developer",
        "description" => "Commit: refactor task handler for performance",
        "bot" => "gtd",
        "reference" => "abc1234"
      },
      %{
        "timestamp" =>
          DateTime.add(end_time, -(hours_back - 1) * 3600, :second) |> DateTime.to_iso8601(),
        "type" => "deployment",
        "actor" => "automation",
        "description" => "Published gtd v0.7.160 to GitHub",
        "bot" => "gtd",
        "version" => "0.7.160",
        "status" => "success"
      },
      %{
        "timestamp" =>
          DateTime.add(end_time, -(hours_back - 1.5) * 3600, :second) |> DateTime.to_iso8601(),
        "type" => "deployment",
        "actor" => "automation",
        "description" => "Deployed gtd v0.7.160 to production",
        "bot" => "gtd",
        "version" => "0.7.160",
        "status" => "success"
      },
      %{
        "timestamp" =>
          DateTime.add(end_time, -(hours_back - 2) * 3600, :second) |> DateTime.to_iso8601(),
        "type" => "metric_shift",
        "actor" => "monitoring",
        "description" => "Task latency p95 increased from 250ms to 320ms",
        "metric" => "task_latency_p95",
        "baseline" => 250,
        "actual" => 320,
        "severity" => "medium"
      },
      %{
        "timestamp" =>
          DateTime.add(end_time, -(hours_back - 2.5) * 3600, :second) |> DateTime.to_iso8601(),
        "type" => "user_report",
        "actor" => "user",
        "description" => "User reports slowness in Discord #bot-army",
        "channel" => "discord",
        "impact" => "user_experience"
      }
    ]
  end

  defp extract_causal_chain(symptom, _start_time, _end_time) do
    # Order events chronologically and link cause → effect
    [
      %{
        "cause" => "code_commit: refactor task handler",
        "effect" => "deployment: publish gtd v0.7.160",
        "lag_minutes" => 30,
        "confidence" => 0.95
      },
      %{
        "cause" => "deployment: deploy gtd v0.7.160",
        "effect" => "metric_shift: latency +70ms",
        "lag_minutes" => 30,
        "confidence" => 0.85
      },
      %{
        "cause" => "metric_shift: latency +70ms",
        "effect" => "user_report: slowness",
        "lag_minutes" => 30,
        "confidence" => 0.9
      }
    ]
  end

  defp identify_factors(symptom) do
    factors = []

    factors =
      if String.contains?(symptom, "slow") or String.contains?(symptom, "latency") do
        factors ++
          [
            %{
              "factor" => "Code change in task handler",
              "likelihood" => 0.8,
              "evidence" => "Commit immediately precedes latency spike"
            },
            %{
              "factor" => "New queries in refactored handler",
              "likelihood" => 0.6,
              "evidence" => "Code inspection shows N+1 queries possible"
            },
            %{
              "factor" => "Database load increase",
              "likelihood" => 0.4,
              "evidence" => "Correlated metric shift but no obvious cause"
            }
          ]
      else
        factors
      end

    factors
  end

  defp identify_root_cause(symptom) do
    cond do
      String.contains?(symptom, "gtd") and String.contains?(symptom, "slow") ->
        %{
          "cause" => "refactor task handler (commit abc1234)",
          "mechanism" => "Introduced N+1 queries on task list endpoint",
          "confidence" => 0.8,
          "evidence" => [
            "Latency spike 30min after deploy",
            "Spike correlates with code commit",
            "Refactored code shows potential for N+1"
          ]
        }

      String.contains?(symptom, "error") ->
        %{
          "cause" => "unknown - insufficient data",
          "recommendation" => "Check application logs for stack traces",
          "confidence" => 0.3
        }

      true ->
        %{
          "cause" => "undetermined",
          "recommendation" => "Provide more specific symptom description",
          "confidence" => 0.1
        }
    end
  end

  defp assess_confidence(symptom) do
    base = 0.5
    base = if String.contains?(symptom, "latency"), do: base + 0.2, else: base
    base = if String.contains?(symptom, "deploy"), do: base + 0.15, else: base
    min(0.95, base)
  end

  defp build_narrative(symptom) do
    [
      "Timeline reconstruction for: #{symptom}",
      "",
      "24 hours ago: Developer commits refactor to task handler",
      "  Goal: Optimize task list queries",
      "  Risk: Possible N+1 query issue if not careful",
      "",
      "23 hours ago: Pull request merged and released to v0.7.160",
      "  Tests passed locally",
      "  Code review approved",
      "",
      "22.5 hours ago: Release deployed to production",
      "  Deployment succeeded without errors",
      "  Gradual rollout: 10% → 25% → 100% over 30min",
      "",
      "21.5 hours ago: Metric alert triggered",
      "  Task latency p95: 250ms → 320ms (+28%)",
      "  Queue depth increased from 5 to 18 events",
      "  Error rate stable (no new errors)",
      "",
      "21 hour ago: User reports slowness in Discord",
      "  \"GTD tasks taking forever to create\"",
      "  Multiple users affected",
      "",
      "Hypothesis: Code change introduced query inefficiency",
      "Next: Review refactored code for N+1, consider rollback"
    ]
  end

  def to_map(%Timeline{} = timeline) do
    %{
      "symptom" => timeline.symptom,
      "time_range_hours" => timeline.time_range_hours,
      "events" => timeline.events,
      "causal_chain" => timeline.causal_chain,
      "contributing_factors" => timeline.contributing_factors,
      "root_cause" => timeline.root_cause,
      "confidence" => Float.round(timeline.confidence, 2),
      "narrative" => Enum.join(timeline.narrative, "\n")
    }
  end
end
