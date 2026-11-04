package cangjie_teacher_test

import cangjie_teacher.*
import std.collection.*
import std.fs.*
import std.time.*
import std.env.getVariable
import std.unittest.testmacro.*
import stdx.encoding.json.*

private func rrJson(value: String): String { JsonString(value).toJsonString() }
private func rrHash(rune: Rune): String { "sha256:${String(Array<Rune>(64, repeat: rune))}" }
private func rrDiagnostic(action: () -> Unit): String {
    try { action(); "accepted" } catch (e: Exception) { e.message }
}
private func rrProposal(baseline: TeacherFailureAssetReplaceBaseline): TeacherFailureAssetGenerationResponse {
    let body = "Retain the existing context invariant. Reject invalid decoding. 检查中文🙂。"
    let evidence = "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\",\"lane\":\"rules\"," +
        "\"title\":${rrJson(baseline.title)},\"content\":${rrJson(body)},\"trigger\":${rrJson(baseline.trigger)}," +
        "\"scope\":${rrJson(baseline.scope)},\"priority\":${baseline.priority}}"
    TeacherFailureAssetGenerationResponse("rules", baseline.title, body, baseline.trigger, baseline.scope,
        baseline.priority, "sha256:${teacherStableHash(evidence)}")
}
private class RrGenerator <: TeacherFailureAssetGenerator {
    public var calls: Int64 = 0
    public func generate(request: TeacherFailureAssetGenerationRequest): String {
        calls += 1
        renderTeacherFailureAssetGenerationResponse(rrProposal(request.baseline.getOrThrow()))
    }
}
private class RrProvider <: TeacherCommandExecutor {
    public let mode: String
    public var prompt = ""
    public init(mode: String) { this.mode = mode }
    public func execute(spec: TeacherCommandSpec): TeacherProcessResult {
        prompt = spec.args[spec.args.size - 1]
        if (mode == "timeout") { return TeacherProcessResult(1, "ignored", timedOut: true) }
        var output = ""
        for (i in 0..spec.args.size - 1) { if (spec.args[i] == "--output-last-message") { output = spec.args[i + 1] } }
        if (mode == "invalid_utf8") { File.writeTo(Path(output), [UInt8(0xff)]); return TeacherProcessResult(0, "") }
        let request = parseTeacherFailureAssetGenerationRequest(teacherReadUtf8File("${spec.cwd}/request.json").trimAscii())
        let sealed = renderTeacherFailureAssetGenerationResponse(rrProposal(request.baseline.getOrThrow()))
        let business = sealed.split(",\"proposalHash\":")[0] + "}"
        let raw = if (mode == "malformed") { "{" } else if (mode == "oversized") {
            String(Array<Rune>(262145, repeat: r'x'))
        } else { business }
        File.writeTo(Path(output), raw.toArray())
        TeacherProcessResult(0, "ignored")
    }
}
private class RrExecutor <: TeacherAssetFixtureExecutor {
    public var calls: Int64 = 0
    public var fail = false
    public var mismatchedIdentity = false
    private let identity = sealTeacherValidationIdentity("codex", "gpt-5.6-sol", "claude-code-2.1.0",
        "sha256:${teacherStableHash("rule-semantic-fake-runtime")}", "sha256:${teacherStableHash("rule-semantic-fake-control")}",
        "sha256:${teacherStableHash("rule-semantic-fake-prompt")}")
    public func executorKind(): String { "student_completion_non_humaneval" }
    public func providerIdentityHash(): String { if (mismatchedIdentity) { rrHash(r'f') } else { identity.identityHash } }
    public func modelVersion(): String { identity.modelVersion }
    public func validationIdentity(): TeacherValidationIdentity { identity }
    public func execute(target: TeacherAssetValidationTarget, fixture: TeacherAssetFixture): (Int64, String, String) {
        calls += 1
        let actual = if (fail) { "failed" } else { fixture.expectedEvidence }
        let transcript = buildTeacherStudentValidationTranscript(fixture, target, actual,
            "sha256:${teacherStableHash("fake-${fixture.fixtureId}")}", if (fail) { 1 } else { 0 })
        (if (fail) { 1 } else { 0 }, actual, renderTeacherStudentValidationTranscript(transcript))
    }
}
private func rrFixtures(): Array<TeacherAssetFixture> {
    let out = ArrayList<TeacherAssetFixture>()
    for (kind in ["unit", "positive", "negative", "boundary", "generalization", "generalization", "generalization"]) {
        out.add(TeacherAssetFixture("fixture-${out.size}", kind, "non_humaneval_experiment",
            "Review generic Unicode boundary 中文🙂.", "checked-${out.size}"))
    }
    out.toArray()
}
private class RrContext {
    public let root: String
    public let base: TeacherContextBaseStateV2
    public let failure: TeacherCompletionFailureInput
    public let classification: TeacherFailureAssetClassification
    public let closure: TeacherContextSourceClosure
    public let contract: TeacherRulePreservationContract
    public let generator = RrGenerator()
    public let executor = RrExecutor()
    public init() {
        root = "/tmp/teacher-rule-semantic-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        for (path in ["drafts", "source/sources", "protected"]) { Directory.create(Path("${root}/${path}"), recursive: true) }
        teacherCopyTree("fixtures/failure_assets_e2e/base-context", "${root}/base")
        base = loadTeacherContextBaseStateV2(root, "${root}/base")
        failure = parseTeacherCompletionFailureInput(teacherReadUtf8File("fixtures/completion_failure_assets/completion-failure-v1-utf8.json").trimAscii())
        classification = s2InternalClassification("rules_gap", false, false, true, "missing_global_invariant")
        _ = teacherAtomicWrite("${root}/source/source-manifest.json", renderTeacherContextSourceManifest(
            buildTeacherContextSourceManifest("completion_failures", ["sha256:${failure.evidenceHash}"])) + "\n")
        _ = teacherAtomicWrite("${root}/source/sources/failure.json", renderTeacherCompletionFailureInput(failure) + "\n")
        _ = teacherAtomicWrite("${root}/protected/failure.json", renderTeacherCompletionFailureInput(failure) + "\n")
        closure = loadTeacherContextSourceClosure(root, "${root}/source", "${root}/protected")
        let old = base.rulesAssets[0]; let ids = rrFixtures().map({fixture => fixture.fixtureId})
        contract = TeacherRulePreservationContract(old.assetId, base.compositeHash, old.hash,
            "sha256:${teacherStableHash(old.baselineContent)}", "synthetic-reviewer", true, ["LC01"], ids,
            [TeacherRulePreservationObligation("LC01", "legacy", "Preserve the existing context invariant.", ids),
             TeacherRulePreservationObligation("NC01", "new", "Reject invalid decoding.", ids)])
    }
    public func request(policy!: String = "reviewed-rule-semantic-v1",
        contractValue!: ?TeacherRulePreservationContract = None<TeacherRulePreservationContract>): TeacherFailureAssetGenerationRequest {
        TeacherFailureAssetGenerationRequest(classification.failureEvidenceHash, classification.classificationEvidenceHash,
            "rules", "Preserve the existing context invariant and reject invalid decoding", operation: "replace",
            baseline: Some(buildTeacherFailureAssetReplaceBaseline("rules", contract.assetId, contract.expectedOldHash, base.rulesAssets)),
            preservationPolicy: policy, rulePreservationContract: Some(match (contractValue) { case Some(value) => value; case None => contract }))
    }
    public func build(policy!: String = "reviewed-rule-semantic-v1"): TeacherFailureAssetsBuildResult {
        buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure, classification, classification,
            "Preserve the existing context invariant and reject invalid decoding", generator,
            rrFixtures(), [], executor, TeacherFailureKnowledgeRequest("unused", "", "", "{}", "", []),
            FrozenTeacherFailureKnowledgeAdapter(), closure, base, "semantic-rule-draft", contract.assetId,
            base.rulesAssets[0].conceptId, "unused-skill", "replace", contract.expectedOldHash, "add", "", root, "${root}/drafts",
            ruleReplacementPolicy: policy, rulePreservationContract: Some(contract)))
    }
    public func draft(): TeacherRuleSemanticDraft {
        let raw = teacherReadUtf8File("${root}/drafts/semantic-rule-draft/draft.json").trimAscii()
        readTeacherRuleSemanticDraft(root, "${root}/drafts/semantic-rule-draft", "${root}/base", "sha256:${teacherStableHash(raw)}")
    }
    public func cleanup(): Unit { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
}

@Test public class TeacherRuleSemanticDraftTest {
    @TestCase public func rp09RequestBindsRuleContractAndMetadata(): Unit {
        let ctx = RrContext()
        try {
            let request = ctx.request(); let raw = renderTeacherFailureAssetGenerationRequest(request)
            @Expect(raw.contains("teacher-failure-asset-generation-request-v4"), true)
            @Expect(raw.contains(teacherRulePreservationContractHash(ctx.contract)), true)
            @Expect(renderTeacherFailureAssetGenerationRequest(parseTeacherFailureAssetGenerationRequest(raw)), raw)
            let proposal = rrProposal(request.baseline.getOrThrow())
            validateTeacherFailureAssetReplacement(request, proposal)
            let wrongMetadata = TeacherFailureAssetGenerationResponse("rules", proposal.title, proposal.content,
                "changed trigger", proposal.scope, proposal.priority, "")
            @Expect(rrDiagnostic({ => validateTeacherFailureAssetReplacement(request, wrongMetadata) }), "candidate_replace_preservation_invalid")
            let ordinary = TeacherFailureAssetGenerationRequest(request.failureEvidenceHash, request.classificationEvidenceHash,
                "rules", request.gapDescription, operation: "replace", baseline: request.baseline)
            @Expect(rrDiagnostic({ => validateTeacherFailureAssetReplacement(ordinary, proposal) }), "candidate_replace_preservation_invalid")
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp09ProviderReceivesTrustedRulePolicy(): Unit {
        let ctx = RrContext()
        try {
            Directory.create(Path("${ctx.root}/provider"))
            let parent = canonicalize(Path("${ctx.root}/provider")).toString()
            _ = teacherAtomicWrite("${parent}/request.json", renderTeacherFailureAssetGenerationRequest(ctx.request()) + "\n")
            let provider = RrProvider("valid")
            let result = executeTeacherFailureAssetProviderGenerator(["--request", "${parent}/request.json", "--output", "${parent}/response.json"],
                executor: provider, codexExecutable: "fake", timeoutMillis: 1000)
            @Expect(result.ok, true); @Expect(result.diagnostic, "ok")
            @Expect(provider.prompt.contains("reviewed-rule-semantic-v1 Rule replacement"), true)
            @Expect(provider.prompt.contains("every legacy obligation"), true)
            @Expect(provider.prompt.contains("byte-for-byte as the response content prefix"), false)
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp10PolicyAndStaleBaseRejectBeforeGenerator(): Unit {
        let ctx = RrContext()
        try {
            let valid = ctx.request()
            for ((lane, operation) in [("skill", "replace"), ("rules", "add")]) {
                let request = TeacherFailureAssetGenerationRequest(valid.failureEvidenceHash, valid.classificationEvidenceHash,
                    lane, valid.gapDescription, operation: operation, baseline: valid.baseline,
                    preservationPolicy: "reviewed-rule-semantic-v1", rulePreservationContract: Some(ctx.contract))
                @Expect(rrDiagnostic({ => _ = renderTeacherFailureAssetGenerationRequest(request) }), "rule_preservation_policy_invalid")
            }
            let missing = TeacherFailureAssetGenerationRequest(valid.failureEvidenceHash, valid.classificationEvidenceHash,
                "rules", valid.gapDescription, operation: "replace", baseline: valid.baseline, preservationPolicy: "reviewed-rule-semantic-v1")
            @Expect(rrDiagnostic({ => _ = renderTeacherFailureAssetGenerationRequest(missing) }), "rule_preservation_contract_invalid")
            let skillContract = TeacherSkillPreservationContract(ctx.contract.assetId, ctx.contract.baseCompositeHash,
                ctx.contract.expectedOldHash, ctx.contract.baselineBodyHash, "reviewer", true, ["LC01"], ["fixture-0"],
                [TeacherSkillPreservationObligation("LC01", "legacy", "Preserve context.", ["fixture-0"])])
            let mixedRequest = TeacherFailureAssetGenerationRequest(valid.failureEvidenceHash, valid.classificationEvidenceHash,
                "rules", valid.gapDescription, operation: "replace", baseline: valid.baseline,
                preservationPolicy: "reviewed-rule-semantic-v1", preservationContract: Some(skillContract), rulePreservationContract: Some(ctx.contract))
            @Expect(rrDiagnostic({ => _ = renderTeacherFailureAssetGenerationRequest(mixedRequest) }), "rule_preservation_policy_invalid")
            let raw = renderTeacherRulePreservationContract(ctx.contract)
            let stale = parseTeacherRulePreservationContract(raw.replace(ctx.contract.expectedOldHash, rrHash(r'e')))
            @Expect(rrDiagnostic({ => _ = renderTeacherFailureAssetGenerationRequest(ctx.request(contractValue: Some(stale))) }), "rule_preservation_baseline_mismatch")
            let all = s2InternalClassification("all_assets_gap", true, true, true, "multiple_reusable_gaps")
            @Expect(rrDiagnostic({ => _ = generateTeacherFailureAssetProposals(reconcileTeacherFailureAssetClassifications(all, all),
                valid.gapDescription, ctx.generator, base: Some(ctx.base), ruleId: ctx.contract.assetId,
                ruleConceptId: ctx.base.rulesAssets[0].conceptId, ruleOperation: "replace", ruleExpectedOldHash: ctx.contract.expectedOldHash,
                ruleReplacementPolicy: "reviewed-rule-semantic-v1", rulePreservationContract: Some(ctx.contract)) }), "rule_preservation_policy_invalid")
            let staleBase = parseTeacherRulePreservationContract(raw.replace(ctx.contract.baseCompositeHash, rrHash(r'e')))
            @Expect(rrDiagnostic({ => _ = generateTeacherFailureAssetProposals(reconcileTeacherFailureAssetClassifications(ctx.classification, ctx.classification),
                valid.gapDescription, ctx.generator, base: Some(ctx.base), ruleId: ctx.contract.assetId,
                ruleConceptId: ctx.base.rulesAssets[0].conceptId, ruleOperation: "replace", ruleExpectedOldHash: ctx.contract.expectedOldHash,
                ruleReplacementPolicy: "reviewed-rule-semantic-v1", rulePreservationContract: Some(staleBase)) }), "rule_preservation_baseline_mismatch")
            @Expect(rrDiagnostic({ => _ = ctx.build(policy: "unknown") }), "rule_preservation_policy_invalid")
            @Expect(ctx.generator.calls, 0); @Expect(ctx.executor.calls, 0)
            @Expect(exists(Path("${ctx.root}/drafts/semantic-rule-draft")), false)
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp10ProviderFailuresKeepExistingDiagnostics(): Unit {
        let ctx = RrContext()
        try {
            for ((mode, expected) in [("malformed", "malformed_json"), ("timeout", "provider_timeout"),
                ("oversized", "payload_too_large"), ("invalid_utf8", "invalid_response_encoding")]) {
                Directory.create(Path("${ctx.root}/provider-${mode}"))
                let parent = canonicalize(Path("${ctx.root}/provider-${mode}")).toString()
                _ = teacherAtomicWrite("${parent}/request.json", renderTeacherFailureAssetGenerationRequest(ctx.request()) + "\n")
                let result = executeTeacherFailureAssetProviderGenerator(["--request", "${parent}/request.json", "--output", "${parent}/response.json"],
                    executor: RrProvider(mode), codexExecutable: "fake", timeoutMillis: 1000)
                @Expect(result.diagnostic, expected); @Expect(result.ok, false)
                @Expect(exists(Path("${parent}/response.json")), false)
            }
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp11DraftCannotBeApprovedOrUnwrapped(): Unit {
        let ctx = RrContext()
        try {
            let result = ctx.build()
            @Expect(result.candidateSetV2.isNone(), true); @Expect(ctx.generator.calls, 1); @Expect(ctx.executor.calls, 7)
            @Expect(ctx.draft().status, "pending_preservation_review"); @Expect(ctx.draft().ruleCount, ctx.base.rulesCount)
            @Expect(exists(Path("${ctx.root}/drafts/semantic-rule-draft/candidate-set-manifest.json")), false)
            @Expect(rrDiagnostic({ => _ = approveTeacherContextCandidateSetV2(ctx.root, "${ctx.root}/drafts/semantic-rule-draft",
                "${ctx.root}/source", "${ctx.root}/protected", "${ctx.root}/base", "approve", "reviewer", "review", "2026-11-04T00:00:00Z") }), "candidate_set_schema_invalid")
            let payload = JsonValue.fromStr(teacherReadUtf8File("${ctx.root}/drafts/semantic-rule-draft/draft.json").trimAscii()).asObject()
            let evidence = payload.get("candidateEvidence").getOrThrow().asString().getValue()
            @Expect(evidence.contains("teacher-rule-semantic-evidence-v1"), true)
            for (lane in ["rules", "skills", "knowledge", "audit"]) { Directory.create(Path("${ctx.root}/unwrapped/${lane}"), recursive: true) }
            for (item in payload.get("files").getOrThrow().asArray().getItems()) {
                let file = item.asObject()
                _ = teacherAtomicWrite("${ctx.root}/unwrapped/${file.get("path").getOrThrow().asString().getValue()}", file.get("content").getOrThrow().asString().getValue())
            }
            _ = teacherAtomicWrite("${ctx.root}/unwrapped/candidate-set-manifest.json", evidence + "\n")
            @Expect(rrDiagnostic({ => _ = parseTeacherContextCandidateSetDirectoryV2(ctx.root, "${ctx.root}/unwrapped", baseContextRoot: "${ctx.root}/base") }), "candidate_set_schema_invalid")
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp11ExternalSdkCannotAccessCandidate(): Unit {
        let root = "/tmp/teacher-rule-sdk-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root))
            let library = canonicalize(Path("target/release/cangjie_teacher")).toString()
            let stdx = getVariable("MAGIC_PATH").getOrThrow() + "/libs/cangjie-stdx-mac-aarch64-1.0.0.1/darwin_aarch64_llvm/dynamic/stdx"
            let fixtures = canonicalize(Path("fixtures/rule_preservation_sdk_visibility")).toString()
            let compiler = NativeTeacherCommandExecutor()
            let positive = compiler.execute(TeacherCommandSpec("cjc", ["--import-path", library, "--import-path", stdx,
                "--output-type", "staticlib", "-o", "${root}/positive.a", "${fixtures}/positive.cj"], root, timeoutMillis: 60000))
            @Expect(positive.timedOut, false); @Expect(positive.exitCode, 0)
            let negative = compiler.execute(TeacherCommandSpec("cjc", ["--import-path", library, "--import-path", stdx,
                "--output-type", "staticlib", "-o", "${root}/negative.a", "${fixtures}/negative.cj"], root, timeoutMillis: 60000))
            @Expect(negative.timedOut, false); @Expect(negative.exitCode != 0, true)
            @Expect(negative.output.contains("can not access field 'candidate'"), true)
            @Expect(exists(Path("${root}/negative.a")), false)
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }
    @TestCase public func rp12FailedFixtureIdentityAndOutputConflict(): Unit {
        let ctx = RrContext()
        try {
            ctx.executor.fail = true
            @Expect(rrDiagnostic({ => _ = ctx.build() }), "candidate_rules_execution_invalid")
            @Expect(exists(Path("${ctx.root}/drafts/semantic-rule-draft")), false)
            ctx.executor.fail = false; ctx.executor.mismatchedIdentity = true
            @Expect(rrDiagnostic({ => _ = ctx.build() }), "student_validation_identity_mismatch")
            @Expect(exists(Path("${ctx.root}/drafts/semantic-rule-draft")), false)
            ctx.executor.mismatchedIdentity = false
            _ = ctx.build(); let before = ctx.draft().draftHash
            @Expect(rrDiagnostic({ => _ = ctx.build() }), "rule_preservation_output_exists")
            @Expect(ctx.draft().draftHash, before)
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp12ProjectionBoundaryAndDraftTamper(): Unit {
        let ctx = RrContext()
        try {
            let identity = ctx.executor.validationIdentity()
            _ = buildTeacherAssetValidationTarget("rules", String(Array<Rune>(65536, repeat: r'x')), ctx.base.compositeHash, identity)
            @Expect(rrDiagnostic({ => _ = buildTeacherAssetValidationTarget("rules", String(Array<Rune>(65537, repeat: r'x')),
                ctx.base.compositeHash, identity) }), "candidate_test_evidence_invalid")
            _ = ctx.build()
            let path = "${ctx.root}/drafts/semantic-rule-draft/draft.json"
            let raw = teacherReadUtf8File(path).trimAscii()
            for (bad in [raw.replace("fixture-0", "changed-fixture"), raw.replace("pending_preservation_review", "student_validated"),
                raw.replace("existing-rule", "changed-rule")]) {
                @Expect(rrDiagnostic({ => _ = parseTeacherRuleSemanticDraft(bad, ctx.base) }) != "accepted", true)
            }
            @Expect(rrDiagnostic({ => _ = readTeacherRuleSemanticDraft(ctx.root, "${ctx.root}/drafts/semantic-rule-draft", "${ctx.root}/base", rrHash(r'e')) }), "rule_preservation_draft_mismatch")
            let link = "${ctx.root}/draft-link"
            SymbolicLink.create(Path(link), to: Path("${ctx.root}/drafts/semantic-rule-draft"))
            @Expect(rrDiagnostic({ => _ = readTeacherRuleSemanticDraft(ctx.root, link, "${ctx.root}/base", ctx.draft().draftHash) }), "artifact_input_invalid")
            @Expect(rrDiagnostic({ => _ = readTeacherRuleSemanticDraft(ctx.root, "${ctx.root}/drafts/../drafts/semantic-rule-draft",
                "${ctx.root}/base", ctx.draft().draftHash) }), "artifact_input_invalid")
            File.writeTo(Path(path), [UInt8(0xff)])
            @Expect(rrDiagnostic({ => _ = readTeacherRuleSemanticDraft(ctx.root, "${ctx.root}/drafts/semantic-rule-draft", "${ctx.root}/base", "sha256:${teacherStableHash(raw)}") }), "invalid_response_encoding")
        } finally { ctx.cleanup() }
    }
}
