defmodule BotArmyOperatorAssist.Handlers.ProactiveHandler do
  @moduledoc """
  Proactive decision support: analyze operator intent, fetch relevant context,
  and return actionable recommendations before the operator asks for each piece.

  Flow:
    1. Parse query → Intent (what is the operator trying to do?)
    2. Analyze intent → Context requirements (what data matters?)
    3. Fetch context → Aggregated data (git history, deployments, system health, etc.)
    4. Frame decision → Recommendations with reasoning
    5. Return enriched response
  """

  require Logger

  alias BotArmyOperatorAssist.Intent.{Recognizer, ContextAnalyzer}
  alias BotArmyOperatorAssist.Context.Aggregator

  def handle(query) do
    with intent <- Recognizer.recognize(query),
         context_req <- ContextAnalyzer.analyze(intent),
         {:ok, context_data} <- Aggregator.fetch_context(context_req.sources) do
      build_response(intent, context_req, context_data)
    else
      {:error, reason} ->
        Logger.error("[ProactiveHandler] Error: #{inspect(reason)}")
        %{"error" => "proactive_analysis_failed", "reason" => inspect(reason)}

      error ->
        Logger.error("[ProactiveHandler] Unhandled error: #{inspect(error)}")
        %{"error" => "unexpected_error"}
    end
  end

  defp build_response(intent, context_req, context_data) do
    %{
      "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "intent" => %{
        "action" => intent.action |> to_string(),
        "confidence" => intent.confidence,
        "reasoning" => intent.reasoning
      },
      "context_analyzed" => %{
        "sources" => Enum.map(context_req.sources, &elem(&1, 0)) |> Enum.map(&to_string/1),
        "priority" => context_req.priority |> to_string()
      },
      "context" => context_data,
      "recommendations" => generate_recommendations(intent, context_data),
      "decision_summary" => generate_decision_summary(intent, context_data)
    }
  end

  defp generate_recommendations(intent, context) do
    case intent.action do
      :deploy -> deploy_recommendations(intent, context)
      :refactor -> refactor_recommendations(intent, context)
      :investigate -> investigate_recommendations(intent, context)
      :status_check -> status_recommendations(context)
      _ -> ["Unable to generate specific recommendations for this intent"]
    end
  end

  defp deploy_recommendations(%{bot: bot, version: version}, context) do
    checks = []

    # Git analysis
    checks =
      case Map.get(context, :git_history) do
        %{"commits" => commits} when is_list(commits) and length(commits) > 0 ->
          checks ++ ["✓ Recent changes detected (#{length(commits)} commits)"]

        %{"error" => _} ->
          checks ++ ["⚠️ Could not fetch git history"]

        _ ->
          checks
      end

    # Deployment success
    checks =
      case Map.get(context, :deployment_history) do
        %{"success_rate" => rate} when rate >= 0.9 ->
          checks ++ ["✓ High deployment success rate (#{(rate * 100) |> round()}%)"]

        %{"success_rate" => rate} ->
          checks ++
            ["⚠️ Moderate success rate (#{(rate * 100) |> round()}%). Check recent failures."]

        %{"error" => _} ->
          checks ++ ["⚠️ Could not fetch deployment history"]

        _ ->
          checks
      end

    # System health
    checks =
      case Map.get(context, :system_health) do
        %{"overall" => "healthy"} ->
          checks ++ ["✓ System is healthy. Safe to deploy."]

        %{"nats" => %{"status" => "degraded"}} ->
          checks ++ ["⚠️ NATS showing degradation. Consider waiting."]

        _ ->
          checks
      end

    # Blast radius
    checks =
      case Map.get(context, :blast_radius) do
        %{"risk_level" => "low"} ->
          checks ++ ["✓ Low blast radius. Independent deployment is safe."]

        %{"risk_level" => "medium"} ->
          checks ++ ["ℹ️ Medium blast radius. Consider coordinating with dependent bots."]

        %{"risk_level" => "high"} ->
          checks ++
            ["⚠️ High blast radius. Multiple bots depend on this. Staged rollout recommended."]

        _ ->
          checks
      end

    checks ++
      [
        "→ Run: make op-readiness BOT=#{bot} VERSION=#{version}",
        "→ Deploy with: git push && make publish-release && make deploy BOT=#{bot}"
      ]
  end

  defp deploy_recommendations(intent, context) do
    ["Specify bot and version for detailed deploy recommendations"] ++
      generate_recommendations(%{intent | bot: "unknown", version: "unknown"}, context)
  end

  defp refactor_recommendations(%{component: component}, context) do
    [
      "Refactoring: #{component}",
      "• Review test coverage before refactoring",
      "• Check for dependent code via: grep -r #{component} .",
      "• Run full test suite after changes",
      "→ Recommended: git branch feature/refactor-#{component}"
    ]
  end

  defp refactor_recommendations(_intent, _context) do
    ["Specify component name for refactor recommendations"]
  end

  defp investigate_recommendations(%{symptom: symptom, time_range_hours: hours}, _context) do
    [
      "Investigating: #{symptom}",
      "• Time range: last #{hours} hours",
      "• Check logs: make bot-log-search BOT=all QUERY='#{symptom}' LIMIT=50",
      "• Check metrics: make bridge-check-status",
      "• Trace requests: make trace-timeline SYMPTOM='#{symptom}'"
    ]
  end

  defp investigate_recommendations(_intent, _context) do
    ["Specify symptom for investigation recommendations"]
  end

  defp status_recommendations(context) do
    case Map.get(context, :system_health) do
      %{"overall" => "healthy"} ->
        [
          "✓ System is healthy",
          "• All critical services online",
          "• Ready for deployments"
        ]

      health ->
        [
          "System status: #{Map.get(health, "overall", "unknown")}",
          "• Review alerts and metrics"
        ]
    end
  end

  defp generate_decision_summary(intent, context) do
    case intent.action do
      :deploy ->
        case Map.get(context, :system_health) do
          %{"overall" => "healthy"} ->
            "✓ System is healthy. Safe to deploy. Monitor queue and bot health during rollout."

          _ ->
            "⚠️ Check system health before deploying. See recommendations above."
        end

      :refactor ->
        "Review test coverage and dependents before starting refactor."

      :investigate ->
        "Gathering logs and metrics. Check recommendations for next steps."

      :status_check ->
        "System appears operational. Proceed with normal operations."

      _ ->
        "Analysis complete. Review recommendations above."
    end
  end
end
