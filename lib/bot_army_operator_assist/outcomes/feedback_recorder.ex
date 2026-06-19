defmodule BotArmyOperatorAssist.Outcomes.FeedbackRecorder do
  @moduledoc """
  Records deployment outcomes for learning and pattern detection.

  Stores:
    - Which deploys improved which metrics?
    - Which code changes correlate with success?
    - Which bots respond well to which types of changes?
    - Temporal patterns (time of day, day of week effects)

  Used by Phase 4 to build causal models and predictive recommendations.
  """

  require Logger

  @feedback_dir "/tmp/operator_assist_outcomes"

  def record(bot, version, outcome_result) do
    File.mkdir_p!(@feedback_dir)

    record_id = generate_id(bot, version)
    timestamp = DateTime.utc_now() |> DateTime.to_iso8601()

    feedback = %{
      "id" => record_id,
      "timestamp" => timestamp,
      "bot" => bot,
      "version" => version,
      "outcome" => outcome_result
    }

    path = Path.join(@feedback_dir, "#{record_id}.json")

    case File.write(path, Jason.encode!(feedback, pretty: true)) do
      :ok ->
        Logger.info("[FeedbackRecorder] Recorded outcome: #{record_id}")
        {:ok, record_id}

      {:error, reason} ->
        Logger.error("[FeedbackRecorder] Failed to record: #{inspect(reason)}")
        {:error, reason}
    end
  end

  def get_feedback(bot) do
    File.mkdir_p!(@feedback_dir)

    case File.ls(@feedback_dir) do
      {:ok, files} ->
        files
        |> Enum.filter(&String.starts_with?(&1, "#{bot}_"))
        |> Enum.map(&read_feedback/1)
        |> Enum.reject(&is_nil/1)

      {:error, _} ->
        []
    end
  end

  def get_recent_outcomes(bot, limit \\ 10) do
    feedback = get_feedback(bot)

    feedback
    |> Enum.sort_by(
      fn f ->
        case Map.get(f, "timestamp") do
          ts when is_binary(ts) ->
            case DateTime.from_iso8601(ts) do
              {:ok, dt, _} -> dt
              _ -> DateTime.utc_now()
            end

          _ ->
            DateTime.utc_now()
        end
      end,
      {:desc, DateTime}
    )
    |> Enum.take(limit)
  end

  def success_rate(bot) do
    outcomes = get_feedback(bot)

    if Enum.empty?(outcomes) do
      0.0
    else
      successful =
        outcomes
        |> Enum.count(fn f ->
          rec = Map.get(f, "outcome", %{})
          Map.get(rec, "recommendation") == :keep_deployed
        end)

      successful / length(outcomes)
    end
  end

  def metrics_improved_most(bot) do
    outcomes = get_feedback(bot)

    outcomes
    |> Enum.map(fn f ->
      outcome = Map.get(f, "outcome", %{})
      metric = get_in(outcome, ["definition", "metric"])
      improvement = Map.get(outcome, "improvement_pct", 0)
      {metric, improvement}
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.map(fn {metric, improvements} ->
      avg_improvement = Enum.sum(improvements) / length(improvements)
      {metric, avg_improvement}
    end)
    |> Enum.sort_by(&elem(&1, 1), :desc)
    |> Enum.take(5)
  end

  def similar_past_outcomes(bot, metric, similarity_threshold \\ 0.8) do
    outcomes = get_feedback(bot)

    outcomes
    |> Enum.filter(fn f ->
      def_metric = get_in(f, ["outcome", "definition", "metric"])
      def_metric == metric or String.contains?(to_string(def_metric), to_string(metric))
    end)
    |> Enum.map(fn f ->
      recommendation = get_in(f, ["outcome", "recommendation"])
      improvement = get_in(f, ["outcome", "improvement_pct"])
      confidence = get_in(f, ["outcome", "confidence"])
      version = Map.get(f, "version")

      %{
        "version" => version,
        "recommendation" => recommendation,
        "improvement_pct" => improvement,
        "confidence" => confidence
      }
    end)
    |> Enum.sort_by(&Map.get(&1, "confidence", 0), :desc)
  end

  def learning_insights(bot) do
    outcomes = get_feedback(bot)

    if Enum.empty?(outcomes) do
      %{"insights" => "No deployment history yet"}
    else
      success_pct = success_rate(bot) |> Float.round(0)
      improved_metrics = metrics_improved_most(bot)

      %{
        "total_deploys" => length(outcomes),
        "success_rate_pct" => success_pct,
        "most_improved_metrics" => improved_metrics,
        "recommendation" => recommend_next_deploy(success_pct, improved_metrics)
      }
    end
  end

  defp recommend_next_deploy(success_pct, improved_metrics) do
    cond do
      success_pct >= 0.8 ->
        "High success rate (#{success_pct}%). Continue current deployment patterns."

      success_pct >= 0.6 ->
        "Moderate success (#{success_pct}%). Consider focusing on metrics that improved most: #{inspect(improved_metrics)}"

      true ->
        "Low success rate (#{success_pct}%). Recommend more extensive testing before next deploy."
    end
  end

  defp generate_id(bot, version) do
    timestamp = DateTime.utc_now() |> DateTime.to_unix(:millisecond)
    "#{bot}_#{version}_#{timestamp}"
  end

  defp read_feedback(filename) do
    path = Path.join(@feedback_dir, filename)

    case File.read(path) do
      {:ok, content} ->
        Jason.decode!(content)

      {:error, _} ->
        nil
    end
  end
end
