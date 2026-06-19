defmodule BotArmyOperatorAssist.Handlers.OutcomeHandler do
  @moduledoc """
  Handles outcome-driven deployment workflows.

  Operators define what success looks like upfront, we measure it post-deploy,
  and recommend keep or rollback based on actual vs intended outcomes.

  Flow:
    1. Operator: "Deploy gtd v0.7.160 to reduce task latency p95 from 250ms to 200ms"
    2. System: Records the intent + metrics
    3. Post-deploy: Auto-measures actual latency every minute
    4. Analysis: Did we hit the target? How confident?
    5. Recommendation: Keep deployed, flag for review, or recommend rollback
    6. Learning: Store outcome for future reference

  Bridge subjects:
    - bridge.operator.outcome.define — Define success metrics for a deploy
    - bridge.operator.outcome.measure — Measure actual outcomes (call post-deploy)
    - bridge.operator.outcome.analyze — Analyze actual vs expected
    - bridge.operator.outcome.feedback — Query learning from past deploys
  """

  require Logger

  alias BotArmyOperatorAssist.Outcomes.{Definition, Measurer, Analyzer, FeedbackRecorder}

  def handle_define(query) do
    try do
      definition = Definition.from_query(query)
      definition = Definition.with_deployment_time(definition)

      %{
        "status" => "defined",
        "definition" => Definition.to_map(definition),
        "message" =>
          "Success metrics defined for #{definition.bot}:#{definition.version}. Measuring will start after deployment.",
        "instructions" =>
          "Call bridge.operator.outcome.measure after deployment to check actual metrics."
      }
    rescue
      e ->
        Logger.error("[OutcomeHandler] Error defining outcome: #{inspect(e)}")
        %{"error" => "outcome_definition_failed", "reason" => inspect(e)}
    end
  end

  def handle_measure(query) do
    try do
      definition = Definition.from_query(query)

      case Analyzer.analyze(definition) do
        {:ok, result} ->
          FeedbackRecorder.record(definition.bot, definition.version, Analyzer.to_map(result))

          %{
            "status" => "measured",
            "analysis" => Analyzer.to_map(result),
            "recommendation" => result.recommendation |> to_string(),
            "decision_summary" => result.decision_summary,
            "next_steps" => build_next_steps(result.recommendation, definition)
          }

        {:error, reason} ->
          %{"error" => "measurement_failed", "reason" => reason}
      end
    rescue
      e ->
        Logger.error("[OutcomeHandler] Error measuring outcome: #{inspect(e)}")
        %{"error" => "measurement_failed", "reason" => inspect(e)}
    end
  end

  def handle_analyze(query) do
    try do
      definition = Definition.from_query(query)

      case Analyzer.analyze(definition) do
        {:ok, result} ->
          %{
            "analysis" => Analyzer.to_map(result),
            "recommendation" => result.recommendation |> to_string(),
            "decision_summary" => result.decision_summary
          }

        {:error, reason} ->
          %{"error" => "analysis_failed", "reason" => reason}
      end
    rescue
      e ->
        Logger.error("[OutcomeHandler] Error analyzing outcome: #{inspect(e)}")
        %{"error" => "analysis_failed", "reason" => inspect(e)}
    end
  end

  def handle_feedback(query) do
    try do
      bot = Map.get(query, "bot")
      action = Map.get(query, "action", "summary")

      case action do
        "summary" ->
          insights = FeedbackRecorder.learning_insights(bot)
          insights

        "recent" ->
          limit = Map.get(query, "limit", 5)
          outcomes = FeedbackRecorder.get_recent_outcomes(bot, limit)
          %{"bot" => bot, "recent_outcomes" => outcomes}

        "similar" ->
          metric = Map.get(query, "metric")

          if metric do
            similar = FeedbackRecorder.similar_past_outcomes(bot, metric)
            %{"bot" => bot, "metric" => metric, "similar_outcomes" => similar}
          else
            %{"error" => "metric required for similar outcomes query"}
          end

        _ ->
          %{"error" => "Unknown feedback action: #{action}"}
      end
    rescue
      e ->
        Logger.error("[OutcomeHandler] Error fetching feedback: #{inspect(e)}")
        %{"error" => "feedback_query_failed", "reason" => inspect(e)}
    end
  end

  defp build_next_steps(:keep_deployed, definition) do
    [
      "✓ Outcome achieved. Keep #{definition.bot}:#{definition.version} deployed.",
      "• Monitor key metrics for next 24 hours",
      "• Run: make bridge-check-status",
      "• Query learnings: make op-feedback BOT=#{definition.bot}"
    ]
  end

  defp build_next_steps(:recommend_rollback, definition) do
    [
      "🔴 Outcome degraded. Recommend rollback of #{definition.bot}:#{definition.version}",
      "• Rollback: git revert <commit> && git push && make publish-release && make deploy",
      "• Investigate: make op-decide QUERY='why did #{definition.metric} regress?'",
      "• Post-mortem: Review code changes to understand impact"
    ]
  end

  defp build_next_steps(:flag_for_review, definition) do
    [
      "⚠️ Outcome unclear. Flag for manual review.",
      "• Measurement may be noisy or time window too short",
      "• Recommend: Measure for another hour, then re-analyze",
      "• Or: Make decision manually based on logs/alerts"
    ]
  end

  defp build_next_steps(_, definition) do
    [
      "Review the full analysis above and decide: keep or rollback #{definition.bot}:#{definition.version}"
    ]
  end
end
