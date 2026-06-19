defmodule BotArmyOperatorAssist.Intent.ContextAnalyzer do
  @moduledoc """
  Maps operator intents to required context data sources.
  Determines what information matters for each decision type.

  For deploy intent:
    - Recent deployments (success rate, rollback frequency)
    - Code changes since last release
    - Test coverage and recent test results
    - System load (queue depth, latency baseline)
    - Similar past outcomes
    - Blast radius (who depends on this bot)

  For refactor intent:
    - Code complexity metrics
    - Test coverage for component
    - Dependent services
    - Prior refactor outcomes
    - Performance impact

  For investigate intent:
    - Logs around symptom time
    - Metrics baseline vs actual
    - Related code changes
    - System events at time
  """

  alias BotArmyOperatorAssist.Intent.Recognizer.Intent

  defmodule ContextRequirements do
    @enforce_keys [:intent, :sources]
    defstruct intent: nil,
              sources: [],
              priority: :normal,
              reasoning: []
  end

  def analyze(%Intent{} = intent) do
    case intent.action do
      :deploy -> deploy_context(intent)
      :refactor -> refactor_context(intent)
      :investigate -> investigate_context(intent)
      :status_check -> status_context(intent)
      _ -> unknown_context(intent)
    end
  end

  # Deploy: "Is it safe to ship this?"
  defp deploy_context(%Intent{bot: bot, version: version} = intent) do
    sources = [
      {:git_history, %{"path" => bot_path(bot), "limit" => 20}},
      {:deployment_history, %{"bot" => bot, "limit" => 5}},
      {:test_results, %{"bot" => bot, "recent_hours" => 24}},
      {:system_load, %{}},
      {:blast_radius, %{"bot" => bot}},
      {:similar_outcomes, %{"bot" => bot, "action" => "deploy"}}
    ]

    %ContextRequirements{
      intent: intent,
      sources: sources,
      priority: :high,
      reasoning: [
        "Deploy decision requires: compilation proof, test results, recent changes",
        "System load matters: don't deploy during traffic spike",
        "Blast radius: which bots will this affect?",
        "Similar outcomes: did similar deploys help or hurt?"
      ]
    }
  end

  defp deploy_context(intent) do
    %ContextRequirements{
      intent: intent,
      sources: [{:system_health, %{}}],
      priority: :normal,
      reasoning: [
        "Partial deploy info; recommend being specific: make op-readiness BOT=<name> VERSION=<ver>"
      ]
    }
  end

  # Refactor: "Will this break things?"
  defp refactor_context(%Intent{component: component} = intent) when is_binary(component) do
    sources = [
      {:code_complexity, %{"component" => component}},
      {:test_coverage, %{"component" => component}},
      {:dependents, %{"component" => component}},
      {:git_history, %{"path" => component, "limit" => 10}},
      {:prior_refactors, %{"component" => component}}
    ]

    %ContextRequirements{
      intent: intent,
      sources: sources,
      priority: :high,
      reasoning: [
        "Refactor risk: check test coverage and who depends on this",
        "Git history: what broke last time it was touched?",
        "Similar refactors: did they succeed?"
      ]
    }
  end

  defp refactor_context(intent) do
    %ContextRequirements{
      intent: intent,
      sources: [{:code_structure, %{}}],
      priority: :normal,
      reasoning: ["Be specific about component to refactor"]
    }
  end

  # Investigate: "Why is X slow/broken?"
  defp investigate_context(%Intent{symptom: symptom, time_range_hours: hours} = intent)
       when is_binary(symptom) do
    sources = [
      {:logs, %{"query" => symptom, "time_range_hours" => hours, "limit" => 100}},
      {:metrics, %{"metric" => symptom, "time_range_hours" => hours}},
      {:related_changes, %{"symptom" => symptom, "time_range_hours" => hours}},
      {:system_events, %{"time_range_hours" => hours}},
      {:correlation, %{"symptom" => symptom, "time_range_hours" => hours}}
    ]

    %ContextRequirements{
      intent: intent,
      sources: sources,
      priority: :high,
      reasoning: [
        "Investigate: look at logs around the time of symptom",
        "Metrics: compare baseline vs actual at time of incident",
        "Related changes: what code changed around symptom time?",
        "System events: were there deployments, scaling events, etc?"
      ]
    }
  end

  defp investigate_context(intent) do
    %ContextRequirements{
      intent: intent,
      sources: [{:recent_errors, %{}}],
      priority: :normal,
      reasoning: ["Be specific about symptom to investigate"]
    }
  end

  # Status check: "What's the system doing?"
  defp status_context(intent) do
    sources = [
      {:system_health, %{}},
      {:queue_depth, %{}},
      {:active_bots, %{}},
      {:recent_errors, %{"limit" => 5}},
      {:pending_deploys, %{}}
    ]

    %ContextRequirements{
      intent: intent,
      sources: sources,
      priority: :normal,
      reasoning: ["Status check: overview of current system state and recent activity"]
    }
  end

  # Unknown intent: minimal data
  defp unknown_context(intent) do
    %ContextRequirements{
      intent: intent,
      sources: [{:system_health, %{}}],
      priority: :low,
      reasoning: ["Could not determine intent; returning basic health"]
    }
  end

  # Helper: determine bot directory path
  defp bot_path(bot_name) do
    "/Users/abby/code/bots/bot_army_#{bot_name}"
  end

  # Public helpers for decision framing
  def summary(%ContextRequirements{} = req) do
    "Analyzing #{req.intent.action} intent with #{length(req.sources)} data sources"
  end

  def recommended_queries(%ContextRequirements{sources: sources}) do
    Enum.map(sources, fn {source, params} ->
      %{source: source, params: params}
    end)
  end
end
