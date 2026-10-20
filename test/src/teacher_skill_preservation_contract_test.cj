package cangjie_teacher_test

import std.unittest.testmacro.*
import cangjie_teacher.*

func spHash(rune: Rune): String { "sha256:${String(Array<Rune>(64, repeat: rune))}" }
func spBaseline(): TeacherFailureAssetReplaceBaseline {
    buildTeacherFailureAssetReplaceBaseline("skill", "numeric-review", spHash(r'a'),
        [TeacherContextBaseAssetIdentity("numeric-review", spHash(r'a'), title: "Numeric review",
            version: "1.0.0", baselineContent: "Preserve checked arithmetic.", applicability: "Numeric contracts")])
}
func spContract(rows!: Array<TeacherSkillPreservationObligation> = [
        TeacherSkillPreservationObligation("LC01", "legacy", "Preserve checked arithmetic.", ["bounds"]),
        TeacherSkillPreservationObligation("NC01", "new", "Compare signed values directly.", ["compare"])],
    reviewed!: Bool = true, fixtures!: Array<String> = ["bounds", "compare"],
    legacy!: Array<String> = ["LC01"]): TeacherSkillPreservationContract {
    TeacherSkillPreservationContract("numeric-review", spHash(r'b'), spHash(r'a'),
        "sha256:${teacherStableHash(spBaseline().content)}", "reviewer", reviewed, legacy, fixtures, rows)
}
func spRequest(policy!: String = "reviewed-semantic-v1", lane!: String = "skill",
    operation!: String = "replace", contract!: ?TeacherSkillPreservationContract = Some(spContract())):
    TeacherFailureAssetGenerationRequest {
    TeacherFailureAssetGenerationRequest(String(Array<Rune>(64, repeat: r'c')),
        String(Array<Rune>(64, repeat: r'd')), lane, "Review arithmetic domains",
        operation: operation, baseline: Some(spBaseline()), preservationPolicy: policy,
        preservationContract: contract)
}
func spDiagnostic(action: () -> Unit): String {
    try { action(); "accepted" } catch (e: Exception) { e.message }
}

private class SpNeverCalledGenerator <: TeacherFailureAssetGenerator {
    public var calls: Int64 = 0
    public func generate(request: TeacherFailureAssetGenerationRequest): String { calls += 1; "{}" }
}

@Test
public class TeacherSkillPreservationContractTest {
    @TestCase public func spv03ExplicitRequestBindsContractAndBaseline(): Unit {
        let request = spRequest()
        let raw = renderTeacherFailureAssetGenerationRequest(request)
        @Expect(raw.contains("teacher-failure-asset-generation-request-v3"), true)
        @Expect(raw.contains(teacherSkillPreservationContractHash(spContract())), true)
        @Expect(renderTeacherFailureAssetGenerationRequest(parseTeacherFailureAssetGenerationRequest(raw)), raw)
        validateTeacherSkillPreservationContract(spContract(), spBaseline(), spHash(r'b'), ["compare", "bounds"])
        let proposal = TeacherFailureAssetGenerationResponse("skill", spBaseline().title,
            "Compare signed values; retain checked arithmetic.", "Review arithmetic", spBaseline().applicability, 1, "")
        validateTeacherFailureAssetReplacement(request, proposal)
        let legacy = TeacherFailureAssetGenerationRequest(request.failureEvidenceHash, request.classificationEvidenceHash,
            "skill", request.gapDescription, operation: "replace", baseline: request.baseline)
        @Expect(spDiagnostic({=> validateTeacherFailureAssetReplacement(legacy, proposal)}),
            "candidate_replace_preservation_invalid")
    }
    @TestCase public func spv04PolicyCannotBeSelectedByProviderOrWrongLane(): Unit {
        for (request in [spRequest(policy: "unknown"), spRequest(lane: "rules"), spRequest(operation: "add")]) {
            @Expect(spDiagnostic({=> _ = renderTeacherFailureAssetGenerationRequest(request)}),
                "skill_preservation_policy_invalid")
        }
        @Expect(spDiagnostic({=> _ = renderTeacherFailureAssetGenerationRequest(spRequest(contract: None))}),
            "skill_preservation_contract_invalid")
        let generator = SpNeverCalledGenerator()
        let internal = s2InternalClassification("procedure_gap", false, true, false, "missing_reusable_procedure")
        let classification = reconcileTeacherFailureAssetClassifications(internal, internal)
        @Expect(spDiagnostic({=> _ = generateTeacherFailureAssetProposals(classification, "Review domains", generator,
            skillId: "numeric-review", skillOperation: "replace", skillExpectedOldHash: spHash(r'a'),
            skillReplacementPolicy: "reviewed-semantic-v1", skillPreservationContract: Some(spContract()))}),
            "skill_preservation_baseline_mismatch")
        @Expect(generator.calls, 0)
        let raw = renderTeacherFailureAssetGenerationRequest(spRequest())
        @Expect(spDiagnostic({=> _ = parseTeacherFailureAssetGenerationRequest(raw.replace(
            "reviewed-semantic-v1", "provider-selected-v1"))}), "skill_preservation_policy_invalid")
    }
    @TestCase public func spv05ExactBaseAndProcedureHashesAreRequired(): Unit {
        @Expect(spDiagnostic({=> validateTeacherSkillPreservationContract(spContract(), spBaseline(),
            spHash(r'e'), ["bounds", "compare"])}), "skill_preservation_baseline_mismatch")
        let raw = renderTeacherSkillPreservationContract(spContract())
        for (changed in [raw.replace(spHash(r'a'), spHash(r'e')),
            raw.replace("sha256:${teacherStableHash(spBaseline().content)}", spHash(r'e'))]) {
            let contract = parseTeacherSkillPreservationContract(changed)
            @Expect(spDiagnostic({=> validateTeacherSkillPreservationContract(contract, spBaseline(),
                spHash(r'b'), ["bounds", "compare"])}), "skill_preservation_baseline_mismatch")
        }
    }
    @TestCase public func spv06DuplicateMissingAndUnreviewedCoverageReject(): Unit {
        let row = TeacherSkillPreservationObligation("LC01", "legacy", "Keep arithmetic", ["bounds", "compare"])
        for (contract in [spContract(rows: [row, row]), spContract(rows: []), spContract(reviewed: false),
            spContract(legacy: ["LC01", "LC02"])]) {
            @Expect(spDiagnostic({=> _ = renderTeacherSkillPreservationContract(contract)}),
                "skill_preservation_contract_invalid")
        }
    }
    @TestCase public func spv07FixtureMappingsMustBeCompleteAndKnown(): Unit {
        for (row in [TeacherSkillPreservationObligation("LC01", "legacy", "", ["bounds", "compare"]),
            TeacherSkillPreservationObligation("LC01", "legacy", "Keep arithmetic", [])]) {
            @Expect(spDiagnostic({=> _ = renderTeacherSkillPreservationContract(spContract(rows: [row]))}),
                "skill_preservation_contract_invalid")
        }
        let unknown = spContract(rows: [TeacherSkillPreservationObligation("LC01", "legacy", "Keep arithmetic", ["unknown"])])
        @Expect(spDiagnostic({=> _ = renderTeacherSkillPreservationContract(unknown)}),
            "skill_preservation_fixture_mismatch")
        @Expect(spDiagnostic({=> validateTeacherSkillPreservationContract(spContract(), spBaseline(),
            spHash(r'b'), ["bounds"])}), "skill_preservation_fixture_mismatch")
    }
    @TestCase public func spv08ReviewerPinnedLegacyListCannotLoseRows(): Unit {
        @Expect(spDiagnostic({=> validateTeacherSkillPreservationContract(spContract(), spBaseline(),
            spHash(r'b'), ["bounds", "compare"], requiredLegacyIds: ["LC01", "LC02"])}),
            "skill_preservation_coverage_mismatch")
    }
    @TestCase public func spv09UnicodeCanonicalTextIsNeverRewritten(): Unit {
        let contract = spContract(rows: [TeacherSkillPreservationObligation("LC01", "legacy",
            "检查中文🙂\n完整保留 ] } 字符和 Rune 边界。", ["bounds", "compare"])])
        let raw = renderTeacherSkillPreservationContract(contract)
        let parsed = parseTeacherSkillPreservationContract(raw)
        @Expect(parsed.obligations[0].requirement, contract.obligations[0].requirement)
        @Expect(teacherSkillPreservationContractHash(parsed), teacherSkillPreservationContractHash(contract))
    }
    @TestCase public func spv10MalformedDuplicateAndUnknownFieldsReject(): Unit {
        let raw = renderTeacherSkillPreservationContract(spContract())
        for (bad in ["{", "[]", raw.replace("\"assetId\":", "\"extra\":0,\"assetId\":"),
            raw.replace("\"assetId\":", "\"assetId\":\"duplicate\",\"assetId\":")]) {
            @Expect(spDiagnostic({=> _ = parseTeacherSkillPreservationContract(bad)}) != "accepted", true)
        }
    }
    @TestCase public func spv10InvalidUtf8HasStableDiagnostic(): Unit {
        let invalid: Array<Array<UInt8>> = [[0xff], [0xf0, 0x9f, 0x99], [0xc0, 0xaf]]
        for (bytes in invalid) {
            @Expect(spDiagnostic({=> _ = parseTeacherSkillPreservationContractBytes(bytes)}),
                "invalid_response_encoding")
        }
        @Expect(renderTeacherSkillPreservationContract(parseTeacherSkillPreservationContractBytes(
            renderTeacherSkillPreservationContract(spContract()).toArray())), renderTeacherSkillPreservationContract(spContract()))
    }
    @TestCase public func spv12DefaultBuildOutputIsHumanAndJsonExplicit(): Unit {
        let human = renderTeacherFailureAssetsBuildOutput("reviewed-skill", spHash(r'a'), false, "student_validated", "skills")
        @Expect(human.contains("failure assets built"), true)
        @Expect(human.contains("\"ok\""), false)
        let machine = renderTeacherFailureAssetsBuildOutput("reviewed-skill", spHash(r'a'), true, "student_validated", "skills")
        @Expect(machine.contains("\"ok\":true"), true)
    }
    @TestCase public func spv11OversizeContractAndRequirementReject(): Unit {
        @Expect(spDiagnostic({=> _ = parseTeacherSkillPreservationContract(String(Array<Rune>(131073, repeat: r'x')))}),
            "skill_preservation_payload_too_large")
        let row = TeacherSkillPreservationObligation("LC01", "legacy", String(Array<Rune>(4097, repeat: r'x')), ["bounds", "compare"])
        @Expect(spDiagnostic({=> _ = renderTeacherSkillPreservationContract(spContract(rows: [row]))}),
            "skill_preservation_contract_invalid")
    }
}
