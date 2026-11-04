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
private class RrSiblingGenerator <: TeacherFailureAssetGenerator {
    public func generate(request: TeacherFailureAssetGenerationRequest): String {
        let evidence = "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\",\"lane\":\"rules\"," +
            "\"title\":\"Sibling contract\",\"content\":\"Preserve distinct checked control data.\"," +
            "\"trigger\":\"Control data review\",\"scope\":\"Reusable control data\",\"priority\":90}"
        renderTeacherFailureAssetGenerationResponse(TeacherFailureAssetGenerationResponse("rules", "Sibling contract",
            "Preserve distinct checked control data.", "Control data review", "Reusable control data", 90,
            "sha256:${teacherStableHash(evidence)}"))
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
    public var changedCompletion = false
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
            "sha256:${teacherStableHash(if (changedCompletion) { "changed-${fixture.fixtureId}" } else { "fake-${fixture.fixtureId}" })}", if (fail) { 1 } else { 0 })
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
        for (path in ["drafts", "final", "source/sources", "protected"]) { Directory.create(Path("${root}/${path}"), recursive: true) }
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
    public func witnesses(): Array<TeacherRulePreservationWitness> {
        let text = draft().proposal.content
        [TeacherRulePreservationWitness("LC01", "retained", 0, text.toRuneArray().size, text),
         TeacherRulePreservationWitness("NC01", "retained", 0, text.toRuneArray().size, text)]
    }
    public func reviewRows(rows: Array<TeacherRulePreservationWitness>): String {
        writeTeacherRulePreservationReview(root, "${root}/drafts/semantic-rule-draft", "${root}/base", draft().draftHash,
            rows, "synthetic-reviewer", "2026-11-04T00:00:00Z", "${root}/preservation-review.json")
    }
    public func review(): String { reviewRows(witnesses()) }
    public func finalize(reviewHash: String): TeacherContextCandidateSetV2 {
        finalizeTeacherRuleSemanticDraft(root, "${root}/drafts/semantic-rule-draft", "${root}/base", draft().draftHash,
            "${root}/preservation-review.json", reviewHash, "${root}/source", "${root}/protected", "${root}/final")
    }
    public func sibling(): String {
        Directory.create(Path("${root}/siblings"))
        _ = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure, classification, classification,
            "Preserve distinct checked control data", RrSiblingGenerator(), rrFixtures(), [], executor,
            TeacherFailureKnowledgeRequest("unused", "", "", "{}", "", []), FrozenTeacherFailureKnowledgeAdapter(),
            closure, base, "sibling-rule-delta", "sibling-rule", "sibling-contract", "unused-skill",
            "add", "", "add", "", root, "${root}/siblings"))
        "${root}/siblings/sibling-rule-delta"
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
    @TestCase public func rp13MissingWitnessDoesNotPublishReview(): Unit {
        let ctx = RrContext()
        try {
            _ = ctx.build()
            @Expect(rrDiagnostic({ => _ = ctx.reviewRows([ctx.witnesses()[0]]) }), "rule_preservation_coverage_mismatch")
            @Expect(rrDiagnostic({ => _ = ctx.reviewRows([]) }), "rule_preservation_review_invalid")
            @Expect(exists(Path("${ctx.root}/preservation-review.json")), false)
            @Expect(exists(Path("${ctx.root}/final/semantic-rule-draft")), false)
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp13QuoteStatusAndRuneOverflowReject(): Unit {
        let ctx = RrContext()
        try {
            _ = ctx.build(); let text = ctx.draft().proposal.content
            let good = ctx.witnesses()[1]
            for ((row, diagnostic) in [
                (TeacherRulePreservationWitness("LC01", "removed", 0, text.toRuneArray().size, text), "rule_preservation_review_invalid"),
                (TeacherRulePreservationWitness("LC01", "retained", -1, 1, "x"), "rule_preservation_review_invalid"),
                (TeacherRulePreservationWitness("LC01", "retained", 0, 1, "wrong"), "rule_preservation_quote_mismatch"),
                (TeacherRulePreservationWitness("LC01", "retained", 9223372036854775807, 1, "x"), "rule_preservation_quote_mismatch"),
                (TeacherRulePreservationWitness("LC01", "retained", 1, 9223372036854775807, "x"), "rule_preservation_quote_mismatch")]) {
                @Expect(rrDiagnostic({ => _ = ctx.reviewRows([row, good]) }), diagnostic)
            }
            let raw = ctx.review()
            let review = parseTeacherRulePreservationReview(raw)
            @Expect(review.obligations[0].evidenceQuote.contains("中文🙂"), true)
            @Expect(review.obligations[0].runeCount, text.toRuneArray().size)
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp13AllReviewHashBindingsAreChecked(): Unit {
        let ctx = RrContext()
        try {
            _ = ctx.build(); let raw = ctx.review(); let actual = parseTeacherRulePreservationReview(raw)
            let object = JsonValue.fromStr(raw).asObject()
            for (key in ["draftHash", "proposalHash", "newContentHash", "bodyHash", "contractHash", "fixtureEvidenceHash", "executionEvidenceHash", "modelViewHash"]) {
                let old = object.get(key).getOrThrow().asString().getValue()
                let changed = raw.replace("\"${key}\":\"${old}\"", "\"${key}\":\"${rrHash(r'e')}\"")
                let parsed = parseTeacherRulePreservationReview(changed)
                @Expect(rrDiagnostic({ => validateTeacherRulePreservationReview(parsed, ctx.contract, ctx.draft().proposal.content,
                    actual.newContentHash, actual.fixtureEvidenceHash, actual.executionEvidenceHash, actual.modelViewHash,
                    draftHash: actual.draftHash) }), "rule_preservation_review_mismatch")
            }
            @Expect(ctx.draft().draftHash, actual.draftHash)
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp14FinalizeHasNoProviderCallsAndApprovalIsSeparate(): Unit {
        let ctx = RrContext()
        try {
            _ = ctx.build(); let raw = ctx.review(); let calls = (ctx.generator.calls, ctx.executor.calls)
            let candidate = ctx.finalize("sha256:${teacherStableHash(raw)}")
            @Expect(ctx.generator.calls, calls[0]); @Expect(ctx.executor.calls, calls[1])
            @Expect(candidate.rules.count, ctx.base.rulesCount)
            let path = "${ctx.root}/final/semantic-rule-draft"
            let operation = parseTeacherContextAssetOperation(teacherReadUtf8File("${path}/rules/${ctx.contract.assetId}/operation.json").trimAscii())
            @Expect(operation.preservationPolicy, "reviewed-rule-semantic-v1")
            @Expect(operation.preservationReviewHash, "sha256:${teacherStableHash(raw)}")
            @Expect(exists(Path("${path}/approval.json")), false)
            _ = approveTeacherContextCandidateSetV2(ctx.root, path, "${ctx.root}/source", "${ctx.root}/protected", "${ctx.root}/base",
                "approve", "reviewer", "review", "2026-11-04T00:00:00Z")
            @Expect(ctx.generator.calls, calls[0]); @Expect(ctx.executor.calls, calls[1])
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp14ConflictsAndSourceDriftNeverOverwrite(): Unit {
        let ctx = RrContext()
        try {
            _ = ctx.build(); let raw = ctx.review(); let hash = "sha256:${teacherStableHash(raw)}"
            @Expect(rrDiagnostic({ => _ = ctx.review() }), "rule_preservation_output_exists")
            @Expect(teacherReadUtf8File("${ctx.root}/preservation-review.json"), raw + "\n")
            _ = ctx.finalize(hash)
            @Expect(rrDiagnostic({ => _ = ctx.finalize(hash) }), "rule_preservation_output_exists")
            _ = teacherAtomicWrite("${ctx.root}/source/sources/failure.json", "drift\n")
            @Expect(rrDiagnostic({ => _ = ctx.finalize(hash) }) != "accepted", true)
            @Expect(teacherReadUtf8File("${ctx.root}/preservation-review.json"), raw + "\n")
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp15ProofMissingAndTamperReject(): Unit {
        let ctx = RrContext()
        try {
            _ = ctx.build(); let raw = ctx.review(); _ = ctx.finalize("sha256:${teacherStableHash(raw)}")
            let path = "${ctx.root}/final/semantic-rule-draft"
            let proof = "${path}/rules/${ctx.contract.assetId}/preservation-review.json"
            let before = teacherReadUtf8File(proof)
            _ = teacherAtomicWrite(proof, before.replace("synthetic-reviewer", "changed-reviewer"))
            @Expect(rrDiagnostic({ => _ = parseTeacherContextCandidateSetDirectoryV2(ctx.root, path, baseContextRoot: "${ctx.root}/base") }) != "accepted", true)
            _ = teacherAtomicWrite(proof, before)
            remove(Path(proof))
            @Expect(rrDiagnostic({ => _ = approveTeacherContextCandidateSetV2(ctx.root, path, "${ctx.root}/source", "${ctx.root}/protected",
                "${ctx.root}/base", "approve", "reviewer", "review", "2026-11-04T00:00:00Z") }) != "accepted", true)
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp15RevalidationRetainsProofAndRejectsNewExecution(): Unit {
        let ctx = RrContext()
        try {
            _ = ctx.build(); let raw = ctx.review(); _ = ctx.finalize("sha256:${teacherStableHash(raw)}")
            Directory.create(Path("${ctx.root}/revalidated"))
            let result = revalidateTeacherContextCandidateSetV2(TeacherContextCandidateCombineRequestV2(ctx.root,
                ["${ctx.root}/final/semantic-rule-draft"], "${ctx.root}/base", ctx.closure, rrFixtures(), ctx.executor,
                "rule-revalidated", "${ctx.root}/revalidated"))
            @Expect(result.rules.hash, ctx.draft().modelViewHash)
            let prefix = "${ctx.root}/revalidated/rule-revalidated/rules/${ctx.contract.assetId}"
            @Expect(parseTeacherContextAssetOperation(teacherReadUtf8File("${prefix}/operation.json").trimAscii()).preservationPolicy, "reviewed-rule-semantic-v1")
            @Expect(teacherReadUtf8File("${prefix}/preservation-review.json"), raw + "\n")
            ctx.executor.changedCompletion = true
            @Expect(rrDiagnostic({ => _ = revalidateTeacherContextCandidateSetV2(TeacherContextCandidateCombineRequestV2(ctx.root,
                ["${ctx.root}/final/semantic-rule-draft"], "${ctx.root}/base", ctx.closure, rrFixtures(), ctx.executor,
                "rule-revalidated-drift", "${ctx.root}/revalidated")) }), "candidate_test_evidence_invalid")
            @Expect(exists(Path("${ctx.root}/revalidated/rule-revalidated-drift")), false)
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp15CombineRequiresNewReviewForChangedProjection(): Unit {
        let ctx = RrContext()
        try {
            _ = ctx.build(); let raw = ctx.review(); _ = ctx.finalize("sha256:${teacherStableHash(raw)}")
            Directory.create(Path("${ctx.root}/combined"))
            @Expect(rrDiagnostic({ => _ = combineTeacherContextCandidateSetsV2(TeacherContextCandidateCombineRequestV2(ctx.root,
                ["${ctx.root}/final/semantic-rule-draft"], "${ctx.root}/base", ctx.closure, rrFixtures(), ctx.executor,
                "rule-combined-single", "${ctx.root}/combined")) }), "candidate_combine_invalid")
            let sibling = ctx.sibling(); let calls = ctx.executor.calls
            @Expect(rrDiagnostic({ => _ = combineTeacherContextCandidateSetsV2(TeacherContextCandidateCombineRequestV2(ctx.root,
                ["${ctx.root}/final/semantic-rule-draft", sibling], "${ctx.root}/base", ctx.closure, rrFixtures(), ctx.executor,
                "rule-combined", "${ctx.root}/combined")) }), "rule_preservation_review_mismatch")
            @Expect(ctx.executor.calls, calls)
            @Expect(exists(Path("${ctx.root}/combined/rule-combined")), false)
            @Expect(teacherReadUtf8File("${ctx.root}/final/semantic-rule-draft/rules/${ctx.contract.assetId}/preservation-review.json"), raw + "\n")
        } finally { ctx.cleanup() }
    }
    @TestCase public func rp16OperationLanesAndSchemasRemainExplicit(): Unit {
        let rule = TeacherContextAssetOperation("rules", "root-review", "replace", rrHash(r'a'), rrHash(r'b'),
            preservationPolicy: "reviewed-rule-semantic-v1", preservationContractHash: rrHash(r'c'), preservationReviewHash: rrHash(r'd'))
        let raw = renderTeacherContextAssetOperation(rule)
        @Expect(raw.contains("teacher-context-asset-operation-v3"), true)
        @Expect(renderTeacherContextAssetOperation(parseTeacherContextAssetOperation(raw)), raw)
        for (bad in [raw.replace("operation-v3", "operation-v2"), raw.replace("\"assetRole\":\"rules\"", "\"assetRole\":\"skills\""),
            raw.replace("reviewed-rule-semantic-v1", "unknown"), raw.replace(rrHash(r'd'), "")]) {
            @Expect(rrDiagnostic({ => _ = parseTeacherContextAssetOperation(bad) }), "candidate_operation_invalid")
        }
        let skill = TeacherContextAssetOperation("skills", "root-review", "replace", rrHash(r'a'), rrHash(r'b'),
            preservationPolicy: "reviewed-semantic-v1", preservationContractHash: rrHash(r'c'), preservationReviewHash: rrHash(r'd'))
        let skillRaw = renderTeacherContextAssetOperation(skill)
        @Expect(skillRaw.contains("teacher-context-asset-operation-v2"), true)
        @Expect(rrDiagnostic({ => _ = parseTeacherContextAssetOperation(skillRaw.replace("operation-v2", "operation-v3")) }), "candidate_operation_invalid")
        @Expect(renderTeacherContextAssetOperation(TeacherContextAssetOperation("rules", "root-review", "replace", rrHash(r'a'), rrHash(r'b'))).contains("operation-v1"), true)
    }
    @TestCase public func rp16ReviewEncodingBoundsAndHumanOutput(): Unit {
        let invalid: Array<Array<UInt8>> = [[0xff], [0x00, 0xff], [0xf0, 0x9f, 0x99]]
        for (bytes in invalid) { @Expect(rrDiagnostic({ => _ = parseTeacherRulePreservationReviewBytes(bytes) }), "invalid_response_encoding") }
        @Expect(rrDiagnostic({ => _ = parseTeacherRulePreservationReview("{") }), "malformed_json")
        @Expect(rrDiagnostic({ => _ = parseTeacherRulePreservationReview(String(Array<Rune>(131073, repeat: r'x'))) }), "rule_preservation_payload_too_large")
        for (action in ["draft", "review", "finalize"]) {
            @Expect(renderTeacherRulePreservationOutput(action, rrHash(r'a'), false).contains("\"ok\""), false)
            @Expect(renderTeacherRulePreservationOutput(action, rrHash(r'a'), true).contains("\"ok\":true"), true)
        }
    }
}
