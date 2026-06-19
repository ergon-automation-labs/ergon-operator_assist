defmodule BotArmyOperatorAssist.Outcomes.Analyzer do
  @moduledoc """
  Analyzes actual outcomes vs expected outcomes.
  Generates decision: keep, flag for review, or recommend rollback.

  Factors considered:
    - Did we hit the target? (actual vs target)
    - How confident are we? (signal vs noise)
    - How significant is the change? (>5% threshold)
    - Are there side effects? (other metrics degraded?)
  """

  require Logger

  alias BotArmyOperatorAssist.Outcomes.{Definition, Measurer}

  defmodule Result do
    @enforce_keys [:definition, :baseline, :actual, :improvement_pct, :confidence]
    defstruct definition: nil,
              baseline: nil,
              actual: nil,
              improvement_pct: 0.0,
              confidence: 0.0,
              meets_target: false,
              recommendation: :flag_for_review,
              reasoning: [],
              decision_summary: ""
  end

  def analyze(%Definition{} = definition) do
    with {:ok, {actual, _unit, _ts, _count, _conf}} <- Measurer.measure(definition),
         baseline when is_float(baseline) <- definition.baseline do
      improvement = Measurer.improvement_pct(baseline, actual, definition.direction)
      confidence = Measurer.confidence_score(baseline, actual, definition.direction)

      meets_target =
        Measurer.meets_target?(
          actual,
          definition.target,
          baseline,
          definition.direction,
          definition.confidence_threshold
        )

      result = %Result{
        definition: definition,
        baseline: baseline,
        actual: actual,
        improvement_pct: improvement,
        confidence: confidence,
        meets_target: meets_target,
        recommendation: decide_recommendation(meets_target, confidence, improvement),
        reasoning:
          build_reasoning(baseline, actual, definition, improvement, confidence, meets_target),
        decision_summary: build_summary(definition, improvement, meets_target, confidence)
      }

      {:ok, result}
    else
      error ->
        Logger.error("[Analyzer] Error analyzing outcome: #{inspect(error)}")
        {:error, "Failed to analyze outcome"}
    end
  end

  defp decide_recommendation(meets_target, confidence, improvement) do
    cond do
      # Success: hit target with high confidence
      meets_target and confidence >= 0.75 ->
        :keep_deployed

      # Neutral: no significant change, or low confidence
      abs(improvement) < 5 or confidence < 0.5 ->
        :flag_for_review

      # Regression: moved wrong direction with high confidence
      improvement < 0 and confidence >= 0.75 ->
        :recommend_rollback

      # Partial success: moving right direction but didn't hit target
      meets_target or (improvement > 0 and confidence >= 0.6) ->
        :keep_deployed

      # Unclear: keep but monitor
      true ->
        :flag_for_review
    end
  end

  defp build_reasoning(baseline, actual, definition, improvement, confidence, meets_target) do
    reasoning = []

    reasoning =
      if meets_target do
        reasoning ++
          [
            "✓ Hit target: #{actual} #{definition.unit} (target: #{definition.target})"
          ]
      else
        reasoning ++
          [
            "⚠️ Missed target: #{actual} #{definition.unit} (target: #{definition.target})"
          ]
      end

    reasoning =
      if abs(improvement) >= 5 do
        reasoning ++
          [
            "✓ Significant improvement: #{improvement}%"
          ]
      else
        reasoning ++
          [
            "ℹ️ Small change: #{improvement}% (threshold: 5%)"
          ]
      end

    reasoning =
      if confidence >= 0.75 do
        reasoning ++
          [
            "✓ High confidence: #{(confidence * 100) |> round()}% (change is real, not noise)"
          ]
      else
        reasoning ++
          [
            "⚠️ Moderate confidence: #{(confidence * 100) |> round()}% (could be noise)"
          ]
      end

    reasoning
  end

  defp build_summary(definition, improvement, meets_target, confidence) do
    case {meets_target, improvement < 0, confidence} do
      {true, _, conf} when conf >= 0.75 ->
        "✅ Success: #{definition.metric} improved #{abs(improvement) |> round()}%. Keep deployed."

      {_, true, conf} when conf >= 0.75 ->
        "🔴 Regression: #{definition.metric} degraded #{abs(improvement) |> round()}%. Recommend rollback."

      {_, false, conf} when conf >= 0.75 and improvement >= 5 ->
        "✅ Good: #{definition.metric} improved #{improvement |> round()}%. Keep deployed. Monitor for further gains."

      {_, false, conf} when conf < 0.6 ->
        "⚠️ Unclear: Change may be noise. Flag for manual review or measure longer."

      _ ->
        "⏸️ Neutral: No significant change detected. Flag for review."
    end
  end

  def to_map(%Result{} = result) do
    %{
      "definition" => Definition.to_map(result.definition),
      "measurement" => %{
        "baseline" => result.baseline,
        "actual" => result.actual,
        "improvement_pct" => result.improvement_pct,
        "unit" => result.definition.unit,
        "meets_target" => result.meets_target
      },
      "confidence" => %{
        "score" => Float.round(result.confidence, 2),
        "threshold_required" => result.definition.confidence_threshold,
        "meets_threshold" => result.confidence >= result.definition.confidence_threshold
      },
      "recommendation" => result.recommendation |> to_string(),
      "reasoning" => result.reasoning,
      "decision_summary" => result.decision_summary
    }
  end
end
