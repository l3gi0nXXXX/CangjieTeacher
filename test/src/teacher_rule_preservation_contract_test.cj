package cangjie_teacher_test

import std.unittest.testmacro.*
import cangjie_teacher.*

private func rpHash(rune: Rune): String { "sha256:${String(Array<Rune>(64, repeat: rune))}" }
private func rpBaseline(lane!: String = "rules"): TeacherFailureAssetReplaceBaseline {
    buildTeacherFailureAssetReplaceBaseline(lane, "root-review", rpHash(r'a'),
        [TeacherContextBaseAssetIdentity("root-review", rpHash(r'a'), title: "Root review",
            conceptId: "root-contract", baselineContent: "Classify finite values before sign decisions.",
            trigger: "Numerical root search", scope: "Public numerical contracts", priority: 100,
            version: "1.0.0", applicability: "Public numerical contracts")])
}
private func rpRows(): Array<TeacherRulePreservationObligation> {
    [TeacherRulePreservationObligation("LC02", "legacy", "Return only certified values.", ["returns"]),
     TeacherRulePreservationObligation("LC01", "legacy", "Check finite values before sign decisions.", ["finite"])]
}
private func rpContract(rows!: Array<TeacherRulePreservationObligation> = rpRows(),
    reviewed!: Bool = true, legacy!: Array<String> = ["LC02", "LC01"],
    fixtures!: Array<String> = ["returns", "finite"]): TeacherRulePreservationContract {
    TeacherRulePreservationContract("root-review", rpHash(r'b'), rpHash(r'a'),
        "sha256:${teacherStableHash(rpBaseline().content)}", "reviewer", reviewed, legacy, fixtures, rows)
}
private func rpDiagnostic(action: () -> Unit): String {
    try { action(); "accepted" } catch (e: Exception) { e.message }
}

@Test public class TeacherRulePreservationContractTest {
    @TestCase public func rp01CanonicalRuleSchemaAndStableOrder(): Unit {
        let contract = rpContract()
        let raw = renderTeacherRulePreservationContract(contract)
        let parsed = parseTeacherRulePreservationContract(raw)
        @Expect(raw.startsWith("{\"schemaVersion\":\"teacher-rule-preservation-contract-v1\""), true)
        @Expect(raw.contains("\"baselineBodyHash\":"), true)
        @Expect(raw.contains("baselineProcedureHash"), false)
        @Expect(parsed.obligations[0].obligationId, "LC01")
        @Expect(parsed.legacyObligationIds, ["LC01", "LC02"])
        @Expect(parsed.fixtureIds, ["finite", "returns"])
        @Expect(renderTeacherRulePreservationContract(parsed), raw)
        @Expect(teacherRulePreservationContractHash(parsed), "sha256:${teacherStableHash(raw)}")
        @Expect(renderTeacherRulePreservationContract(rpContract(rows: [rpRows()[1], rpRows()[0]],
            legacy: ["LC01", "LC02"], fixtures: ["finite", "returns"])), raw)
    }
    @TestCase public func rp02ExactRuleBaselineAndRequiredCoverage(): Unit {
        validateTeacherRulePreservationContract(rpContract(), rpBaseline(), rpHash(r'b'),
            ["finite", "returns"], requiredLegacyIds: ["LC01", "LC02"])
        @Expect(rpDiagnostic({ => validateTeacherRulePreservationContract(rpContract(), rpBaseline(lane: "skill"),
            rpHash(r'b'), ["finite", "returns"]) }), "rule_preservation_baseline_mismatch")
    }
    @TestCase public func rp03BaselineCasBodyAndCompositeDriftReject(): Unit {
        let raw = renderTeacherRulePreservationContract(rpContract())
        for (changed in [raw.replace("root-review", "other-review"), raw.replace(rpHash(r'a'), rpHash(r'e')),
            raw.replace(rpHash(r'b'), rpHash(r'e')),
            raw.replace("sha256:${teacherStableHash(rpBaseline().content)}", rpHash(r'e'))]) {
            let contract = parseTeacherRulePreservationContract(changed)
            @Expect(rpDiagnostic({ => validateTeacherRulePreservationContract(contract, rpBaseline(),
                rpHash(r'b'), ["finite", "returns"]) }), "rule_preservation_baseline_mismatch")
        }
    }
    @TestCase public func rp04UnreviewedDuplicateOrMissingObligationsReject(): Unit {
        let row = TeacherRulePreservationObligation("LC01", "legacy", "Retain finite signs.", ["finite", "returns"])
        for (contract in [rpContract(reviewed: false), rpContract(rows: []), rpContract(rows: [row, row]),
            rpContract(legacy: ["LC01"]), rpContract(legacy: []),
            rpContract(rows: [TeacherRulePreservationObligation("LC01", "removed", "Retain finite signs.", ["finite", "returns"])])]) {
            @Expect(rpDiagnostic({ => _ = renderTeacherRulePreservationContract(contract) }),
                "rule_preservation_contract_invalid")
        }
    }
    @TestCase public func rp05FixtureAndLegacyClosureMustBeExact(): Unit {
        let unknown = rpContract(rows: [TeacherRulePreservationObligation("LC01", "legacy", "Retain signs.", ["unknown"])])
        @Expect(rpDiagnostic({ => _ = renderTeacherRulePreservationContract(unknown) }), "rule_preservation_fixture_mismatch")
        for (contract in [rpContract(fixtures: ["finite", "returns", "unused"]),
            rpContract(rows: [TeacherRulePreservationObligation("LC01", "legacy", "Retain signs.", [])])]) {
            @Expect(rpDiagnostic({ => _ = renderTeacherRulePreservationContract(contract) }),
                "rule_preservation_contract_invalid")
        }
        @Expect(rpDiagnostic({ => validateTeacherRulePreservationContract(rpContract(), rpBaseline(), rpHash(r'b'),
            ["finite"]) }), "rule_preservation_fixture_mismatch")
        @Expect(rpDiagnostic({ => validateTeacherRulePreservationContract(rpContract(), rpBaseline(), rpHash(r'b'),
            ["finite", "returns"], requiredLegacyIds: ["LC01", "LC02", "LC03"]) }), "rule_preservation_coverage_mismatch")
    }
    @TestCase public func rp06CanonicalJsonAndPayloadBounds(): Unit {
        let raw = renderTeacherRulePreservationContract(rpContract())
        @Expect(rpDiagnostic({ => _ = parseTeacherRulePreservationContract("{") }), "malformed_json")
        @Expect(rpDiagnostic({ => _ = parseTeacherRulePreservationContract("[]") }), "malformed_json")
        for (bad in [raw + "\n", raw.replace("\"assetId\":", "\"unknown\":0,\"assetId\":"),
            raw.replace("\"assetId\":", "\"assetId\":\"duplicate\",\"assetId\":"),
            raw.replace("teacher-rule-preservation-contract-v1", "unsupported-contract-v1")]) {
            @Expect(rpDiagnostic({ => _ = parseTeacherRulePreservationContract(bad) }), "rule_preservation_contract_invalid")
        }
        let oversized = String(Array<Rune>(131073, repeat: r'x'))
        @Expect(rpDiagnostic({ => _ = parseTeacherRulePreservationContract(oversized) }), "rule_preservation_payload_too_large")
        @Expect(rpDiagnostic({ => _ = parseTeacherRulePreservationContractBytes(oversized.toArray()) }), "rule_preservation_payload_too_large")
        let largeRequirement = rpContract(rows: [TeacherRulePreservationObligation("LC01", "legacy",
            String(Array<Rune>(4097, repeat: r'x')), ["finite", "returns"])])
        @Expect(rpDiagnostic({ => _ = renderTeacherRulePreservationContract(largeRequirement) }), "rule_preservation_contract_invalid")
    }
    @TestCase public func rp07UnicodeEncodingAndPrivacy(): Unit {
        let row = TeacherRulePreservationObligation("LC01", "legacy", "先判断有限值，再比较符号😀；完整保留。", ["finite", "returns"])
        let contract = rpContract(rows: [row], legacy: ["LC01"])
        let raw = renderTeacherRulePreservationContract(contract)
        let parsed = parseTeacherRulePreservationContractBytes(raw.toArray())
        @Expect(parsed.obligations[0].requirement, row.requirement)
        @Expect(renderTeacherRulePreservationContract(parsed), raw)
        @Expect(teacherRulePreservationContractHash(parsed), teacherRulePreservationContractHash(contract))
        let invalid: Array<Array<UInt8>> = [[0xff], [0x00, 0xff], [0xf0, 0x9f, 0x99], [0xc0, 0xaf]]
        for (bytes in invalid) {
            @Expect(rpDiagnostic({ => _ = parseTeacherRulePreservationContractBytes(bytes) }), "invalid_response_encoding")
        }
        for (requirement in ["CJ-HUMANEVAL-999", "/Users/synthetic/private", "token=synthetic", "Authorization: synthetic", "hidden_test"]) {
            let rejectedContract = rpContract(rows: [TeacherRulePreservationObligation("LC01", "legacy", requirement, ["finite", "returns"])], legacy: ["LC01"])
            @Expect(rpDiagnostic({ => _ = renderTeacherRulePreservationContract(rejectedContract) }), "rule_preservation_contract_invalid")
        }
    }
    @TestCase public func rp08SkillSchemaAndDefaultReplaceRemainSeparate(): Unit {
        let skill = TeacherSkillPreservationContract("root-review", rpHash(r'b'), rpHash(r'a'),
            "sha256:${teacherStableHash(rpBaseline().content)}", "reviewer", true, ["LC01"], ["finite"],
            [TeacherSkillPreservationObligation("LC01", "legacy", "Check finite values.", ["finite"])])
        let skillRaw = renderTeacherSkillPreservationContract(skill)
        @Expect(skillRaw.contains("\"baselineProcedureHash\":"), true)
        @Expect(renderTeacherSkillPreservationContract(parseTeacherSkillPreservationContract(skillRaw)), skillRaw)
        @Expect(rpDiagnostic({ => _ = parseTeacherRulePreservationContract(skillRaw) }), "rule_preservation_contract_invalid")
        @Expect(rpDiagnostic({ => _ = parseTeacherSkillPreservationContract(renderTeacherRulePreservationContract(rpContract())) }), "skill_preservation_contract_invalid")
        let baseline = rpBaseline()
        let request = TeacherFailureAssetGenerationRequest(String(Array<Rune>(64, repeat: r'c')),
            String(Array<Rune>(64, repeat: r'd')), "rules", "Review numerical contracts",
            operation: "replace", baseline: Some(baseline))
        let rewrite = TeacherFailureAssetGenerationResponse("rules", baseline.title, "A compact rewritten invariant.",
            baseline.trigger, baseline.scope, baseline.priority, "")
        @Expect(rpDiagnostic({ => validateTeacherFailureAssetReplacement(request, rewrite) }), "candidate_replace_preservation_invalid")
        let append = TeacherFailureAssetGenerationResponse("rules", baseline.title, baseline.content + "\n\nRetain checked progress.",
            baseline.trigger, baseline.scope, baseline.priority, "")
        validateTeacherFailureAssetReplacement(request, append)
    }
}
