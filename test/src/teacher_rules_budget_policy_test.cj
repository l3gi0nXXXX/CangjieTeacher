package cangjie_teacher_test

import std.collection.*
import std.unittest.testmacro.*
import cangjie_teacher.*

private func rbmCandidate(id: String, body: String): TeacherRuleCandidate {
    let internal = s2InternalClassification("rules_gap", false, false, true,
        "missing_global_invariant")
    let shared = reconcileTeacherFailureAssetClassifications(internal, internal)
    buildTeacherRuleCandidate(shared, id, "concept-${id}", "Title ${id}", body,
        "Trigger ${id}", "Scope ${id}", 100, "completion_failure",
        shared.failureEvidenceHash, TeacherRuleTestBundle(executeTeacherAssetFixtureBundle(
            s2Fixtures(), FakeTeacherAssetFixtureExecutor())))
}

private func rbmSeventeenCandidates(): Array<TeacherRuleCandidate> {
    let values = ArrayList<TeacherRuleCandidate>()
    for (i in 0..17) {
        let body = if (i == 16) {
            String(Array<Rune>(12000, repeat: r'x')) + " 中文🙂"
        } else { "Body ${i}." }
        values.add(rbmCandidate("rule-${i}", body))
    }
    values.toArray()
}

private func rbmExact8193(): Array<TeacherRuleCandidate> {
    let first = rbmCandidate("rule-a", String(Array<Rune>(3000, repeat: r'a')))
    let second = rbmCandidate("rule-b", String(Array<Rune>(3000, repeat: r'b')))
    let seed = rbmCandidate("rule-c", "界🙂")
    let seedSize = renderTeacherAgentsMarkdown([first, second, seed]).toArray().size
    let fill = Int64(8193) - seedSize
    [first, second,
     rbmCandidate("rule-c", "界🙂" + String(Array<Rune>(fill, repeat: r'c')))]
}

private func rbmExact12557(): Array<TeacherRuleCandidate> {
    let first = rbmCandidate("rule-a", String(Array<Rune>(3000, repeat: r'a')))
    let second = rbmCandidate("rule-b", String(Array<Rune>(3000, repeat: r'b')))
    let third = rbmCandidate("rule-c", String(Array<Rune>(3000, repeat: r'c')))
    let seed = rbmCandidate("rule-d", "中文🙂")
    let seedSize = renderTeacherAgentsMarkdown([first, second, third, seed]).toArray().size
    let fill = Int64(12557) - seedSize
    [first, second, third,
     rbmCandidate("rule-d", "中文🙂" + String(Array<Rune>(fill, repeat: r'd')))]
}

@Test
public class TeacherRulesBudgetPolicyTest {
    // RBM-T-U01: retired aggregate cap accepts exact UTF-8 projections above 8192.
    @TestCase public func rulesAggregateHasNoFixed8192ByteCap(): Unit {
        let first = renderTeacherAgentsMarkdown(rbmExact8193())
        let second = renderTeacherAgentsMarkdown(rbmExact12557())
        @Expect(first.toArray().size, Int64(8193))
        @Expect(second.toArray().size, Int64(12557))
        @Expect(first.contains("界🙂"), true)
        @Expect(second.contains("中文🙂"), true)
        @Expect(renderTeacherAgentsMarkdown(rbmExact12557()), second)
    }

    // TRCU-UT-01/TRCU-BND-01: Rules have no fixed count or aggregate-byte cap.
    @TestCase public func seventeenRulesRenderWithLongUtf8Content(): Unit {
        let values = rbmSeventeenCandidates()
        let first = renderTeacherAgentsMarkdown(values)
        let second = renderTeacherAgentsMarkdown(values)
        @Expect(values.size, Int64(17))
        @Expect(first.contains("Title rule-16"), true)
        @Expect(first.contains("中文🙂"), true)
        @Expect(first.toArray().size > 12000, true)
        @Expect(second, first)
    }

    // TRCU-POS-01: the pipeline budget accepts more than 16 Rule assets.
    @TestCase public func seventeenRulesPassPipelineBudget(): Unit {
        let identities = ArrayList<TeacherContextBaseAssetIdentity>()
        for (candidate in rbmSeventeenCandidates()) {
            identities.add(TeacherContextBaseAssetIdentity(candidate.ruleId,
                candidate.canonicalHash, content: candidate.body))
        }
        validateTeacherFailureAssetLaneBudget("rules", identities.toArray(),
            renderTeacherAgentsMarkdown(rbmSeventeenCandidates()))
    }

    // TRCU-NEG-01: Skills count/byte caps, sensitive text, and Rule conflicts remain closed.
    @TestCase public func unrelatedSafetyAndConflictGatesRemainClosed(): Unit {
        let skillIdentities = ArrayList<TeacherContextBaseAssetIdentity>()
        for (i in 0..17) {
            skillIdentities.add(TeacherContextBaseAssetIdentity("skill-${i}",
                "sha256:${String(Array<Rune>(64, repeat: r'a'))}", content: "x"))
        }
        var skillCount = ""
        try { validateTeacherFailureAssetLaneBudget("skills", skillIdentities.toArray(), "x") }
        catch (e: Exception) { skillCount = e.message }
        @Expect(skillCount, "candidate_lane_budget_exceeded")

        var skill = ""
        try { validateTeacherFailureAssetLaneBudget("skills", [skillIdentities[0]],
            String(Array<Rune>(24577, repeat: r'x'))) }
        catch (e: Exception) { skill = e.message }
        @Expect(skill, "candidate_lane_budget_exceeded")
        validateTeacherFailureAssetLaneBudget("skills", [skillIdentities[0]],
            String(Array<Rune>(24576, repeat: r'x')))

        var sensitive = ""
        try { _ = rbmCandidate("unsafe-rule", "token=secret") }
        catch (e: Exception) { sensitive = e.message }
        @Expect(sensitive, "candidate_test_evidence_invalid")

        let duplicateA = rbmCandidate("duplicate-a", "Same safe body.")
        let duplicateB = rbmCandidate("duplicate-b", "Same safe body.")
        var conflict = ""
        try { _ = renderTeacherAgentsMarkdown([duplicateA, duplicateB]) }
        catch (e: Exception) { conflict = e.message }
        @Expect(conflict, "candidate_generation_invalid")
    }

    // TRCU-HIST-01: legacy <=16 canonical rendering remains byte-for-byte unchanged.
    @TestCase public func legacyRuleRenderingBytesStayUnchanged(): Unit {
        let candidate = s2RuleCandidate()
        let expected = "# Student Rules\n\n## Preserve Rune boundaries\n\n" +
            "Bounded user-visible text must end at a complete Rune boundary. 中文🙂\n\n" +
            "Trigger: When rendering bounded user-visible text.\n" +
            "Scope: Cangjie text rendering\n"
        @Expect(renderTeacherAgentsMarkdown([candidate]), expected)
        @Expect(teacherStableHash(renderTeacherAgentsMarkdown([candidate])),
            teacherStableHash(expected))
    }
}
