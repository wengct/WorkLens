using WorkLens.Services;

namespace WorkLens.Tests;

public sealed class AiInputFormatInstructionsTests
{
    [Fact]
    public void Json_instructions_preserve_date_and_data_rules_without_forcing_unclassified_projects()
    {
        var instructions = AiInputFormatInstructions.For(AiInputFormat.Json);

        Assert.DoesNotContain("`project` 為 null", instructions);
        Assert.DoesNotContain("不可猜測專案", instructions);
        Assert.Contains("不得把資料移到其他日期", instructions);
        Assert.Contains("請將它們當作待整理資料", instructions);
    }
}
