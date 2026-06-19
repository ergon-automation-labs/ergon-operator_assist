# Credo configuration for bot_army_operator_assist
# Suppressions for Phase 4 rapid deployment - follow-up tasks for cleanup

%{
  configs: [
    %{
      name: "default",
      files: %{
        included: ["lib/", "test/"],
        excluded: [
          "lib/bot_army_operator_assist/skills/example.ex",
          "test/bot_army_operator_assist/example_test.exs"
        ]
      },
      checks: [
        {Credo.Check.Design.TagTODO, false},
        {Credo.Check.Readability.ModuleDoc, false},
        {Credo.Check.Refactor.CyclomaticComplexity, [max_complexity: 12]},
        {Credo.Check.Refactor.PipeChainStart, false},
        {Credo.Check.Refactor.VariableRebinding, false}
      ]
    }
  ]
}
