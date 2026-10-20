package cangjie_teacher_test

import cangjie_teacher.*
import std.collection.*
import std.fs.*
import std.time.*
import std.posix.chmod
import std.env.getVariable
import std.unittest.testmacro.*
import stdx.encoding.json.*

private func sprJson(value: String): String { JsonString(value).toJsonString() }
private func sprProposal(title: String, content: String, scope: String): TeacherFailureAssetGenerationResponse {
    let evidence = "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\",\"lane\":\"skill\"," +
        "\"title\":${sprJson(title)},\"content\":${sprJson(content)},\"trigger\":\"Review bounded text\"," +
        "\"scope\":${sprJson(scope)},\"priority\":10}"
    TeacherFailureAssetGenerationResponse("skill", title, content, "Review bounded text", scope, 10,
        "sha256:${teacherStableHash(evidence)}")
}
private class SprGenerator <: TeacherFailureAssetGenerator {
    public var calls: Int64 = 0
    public var procedure = "Render bounded text using Rune boundaries. 检查中文🙂。 Reject invalid decoding."
    public func generate(request: TeacherFailureAssetGenerationRequest): String {
        calls += 1
        let baseline = request.baseline.getOrThrow()
        renderTeacherFailureAssetGenerationResponse(sprProposal(baseline.title,
            procedure, baseline.applicability))
    }
}
private class SprProvider <: TeacherCommandExecutor {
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
        let baseline = request.baseline.getOrThrow()
        let sealed = renderTeacherFailureAssetGenerationResponse(sprProposal(baseline.title,
            "Render bounded text using Rune boundaries. Reject invalid decoding.", baseline.applicability))
        let business = sealed.split(",\"proposalHash\":")[0] + "}"
        let raw = if (mode == "malformed") { "{" } else if (mode == "oversized") {
            String(Array<Rune>(262145, repeat: r'x'))
        } else { business }
        File.writeTo(Path(output), raw.toArray())
        TeacherProcessResult(0, "ignored")
    }
}
private class SprExecutor <: TeacherAssetFixtureExecutor {
    public var calls: Int64 = 0
    public var fail = false
    public var mismatchedIdentity = false
    private let identity = sealTeacherValidationIdentity("codex", "gpt-5.6-sol", "claude-code-2.1.0",
        "sha256:${teacherStableHash("semantic-fake-runtime")}", "sha256:${teacherStableHash("semantic-fake-control")}",
        "sha256:${teacherStableHash("semantic-fake-prompt")}")
    public func executorKind(): String { "student_completion_non_humaneval" }
    public func providerIdentityHash(): String { if (mismatchedIdentity) { spHash(r'f') } else { identity.identityHash } }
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
private func sprFixtures(): Array<TeacherAssetFixture> {
    let out = ArrayList<TeacherAssetFixture>()
    for (kind in ["unit", "positive", "negative", "boundary", "generalization", "generalization", "generalization"]) {
        out.add(TeacherAssetFixture("fixture-${out.size}", kind, "non_humaneval_experiment",
            "Review generic Unicode boundary 中文🙂.", "checked-${out.size}"))
    }
    out.toArray()
}
private class SprContext {
    public let root: String
    public let base: TeacherContextBaseStateV2
    public let failure: TeacherCompletionFailureInput
    public let classification: TeacherFailureAssetClassification
    public let closure: TeacherContextSourceClosure
    public let contract: TeacherSkillPreservationContract
    public let generator = SprGenerator()
    public let executor = SprExecutor()
    public init() {
        root = "/tmp/teacher-semantic-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        Directory.create(Path("${root}/drafts"), recursive: true)
        Directory.create(Path("${root}/final"), recursive: true)
        Directory.create(Path("${root}/source/sources"), recursive: true)
        Directory.create(Path("${root}/protected"), recursive: true)
        teacherCopyTree("fixtures/failure_assets_e2e/base-context", "${root}/base")
        base = loadTeacherContextBaseStateV2(root, "${root}/base")
        failure = parseTeacherCompletionFailureInput(teacherReadUtf8File(
            "fixtures/completion_failure_assets/completion-failure-v1-utf8.json").trimAscii())
        classification = s2InternalClassification("procedure_gap", false, true, false, "missing_reusable_procedure")
        _ = teacherAtomicWrite("${root}/source/source-manifest.json", renderTeacherContextSourceManifest(
            buildTeacherContextSourceManifest("completion_failures", ["sha256:${failure.evidenceHash}"])) + "\n")
        _ = teacherAtomicWrite("${root}/source/sources/failure.json", renderTeacherCompletionFailureInput(failure) + "\n")
        _ = teacherAtomicWrite("${root}/protected/failure.json", renderTeacherCompletionFailureInput(failure) + "\n")
        closure = loadTeacherContextSourceClosure(root, "${root}/source", "${root}/protected")
        let old = base.skillsAssets[0]
        let ids = sprFixtures().map({fixture => fixture.fixtureId})
        contract = TeacherSkillPreservationContract(old.assetId, base.compositeHash, old.hash,
            "sha256:${teacherStableHash(old.baselineContent)}", "synthetic-reviewer", true, ["LC01"], ids,
            [TeacherSkillPreservationObligation("LC01", "legacy", "Preserve bounded Rune text rendering.", ids),
             TeacherSkillPreservationObligation("NC01", "new", "Reject invalid decoding.", ids)])
    }
    public func build(): TeacherFailureAssetsBuildResult {
        buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure, classification, classification,
            "Preserve bounded Rune rendering and isolate malformed input decoding", generator,
            [], sprFixtures(), executor, TeacherFailureKnowledgeRequest("unused", "", "", "{}", "", []),
            FrozenTeacherFailureKnowledgeAdapter(), closure, base, "semantic-draft", "unused-rule", "unused-concept",
            contract.assetId, "add", "", "replace", contract.expectedOldHash, root, "${root}/drafts",
            skillReplacementPolicy: "reviewed-semantic-v1", skillPreservationContract: Some(contract)))
    }
    public func draft(): TeacherSkillSemanticDraft {
        let raw = teacherReadUtf8File("${root}/drafts/semantic-draft/draft.json").trimAscii()
        readTeacherSkillSemanticDraft(root, "${root}/drafts/semantic-draft", "${root}/base", "sha256:${teacherStableHash(raw)}")
    }
    public func witnesses(): Array<TeacherSkillPreservationWitness> {
        let text = draft().proposal.content
        [TeacherSkillPreservationWitness("LC01", "retained", 0, text.toRuneArray().size, text),
         TeacherSkillPreservationWitness("NC01", "retained", 0, text.toRuneArray().size, text)]
    }
    public func review(): String {
        writeTeacherSkillPreservationReview(root, "${root}/drafts/semantic-draft", "${root}/base", draft().draftHash,
            witnesses(), "synthetic-reviewer", "2026-10-20T00:00:00Z", "${root}/preservation-review.json")
    }
    public func finalize(reviewHash: String): TeacherContextCandidateSetV2 {
        finalizeTeacherSkillSemanticDraft(root, "${root}/drafts/semantic-draft", "${root}/base", draft().draftHash,
            "${root}/preservation-review.json", reviewHash, "${root}/source", "${root}/protected", "${root}/final")
    }
    public func cleanup(): Unit { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
}

@Test
public class TeacherSkillPreservationReviewTest {
    @TestCase public func spv13SdkCompilationAcceptsReviewViewAndRejectsCandidateAccess(): Unit {
        let root = "/tmp/teacher-semantic-sdk-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            let library = canonicalize(Path("target/release/cangjie_teacher")).toString()
            let stdx = getVariable("MAGIC_PATH").getOrThrow() +
                "/libs/cangjie-stdx-mac-aarch64-1.0.0.1/darwin_aarch64_llvm/dynamic/stdx"
            let fixtureRoot = canonicalize(Path("fixtures/skill_preservation_sdk_visibility")).toString()
            let compiler = NativeTeacherCommandExecutor()
            let positive = compiler.execute(TeacherCommandSpec("cjc", ["--import-path", library,
                "--import-path", stdx, "--output-type", "staticlib", "-o", "${root}/positive.a", "${fixtureRoot}/positive.cj"],
                root, timeoutMillis: 60000))
            @Expect(positive.timedOut, false); @Expect(positive.exitCode, 0)
            let negative = compiler.execute(TeacherCommandSpec("cjc", ["--import-path", library,
                "--import-path", stdx, "--output-type", "staticlib", "-o", "${root}/negative.a", "${fixtureRoot}/negative.cj"],
                root, timeoutMillis: 60000))
            @Expect(negative.timedOut, false); @Expect(negative.exitCode != 0, true)
            @Expect(negative.output.contains("can not access field 'candidate'"), true)
            @Expect(exists(Path("${root}/negative.a")), false)
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }
    @TestCase public func spv13DraftCannotBeApprovedAsCandidate(): Unit {
        let ctx = SprContext()
        try {
            let built = ctx.build()
            @Expect(built.candidateSetV2.isNone(), true)
            @Expect(ctx.draft().status, "pending_preservation_review")
            @Expect(ctx.draft().skillCount, ctx.base.skillsCount)
            @Expect(exists(Path("${ctx.root}/drafts/semantic-draft/candidate-set-manifest.json")), false)
            let payload = JsonValue.fromStr(teacherReadUtf8File("${ctx.root}/drafts/semantic-draft/draft.json").trimAscii()).asObject()
            let evidence = payload.get("candidateEvidence").getOrThrow().asString().getValue()
            let metadata = JsonValue.fromStr(evidence).asObject()
            @Expect(metadata.get("schemaVersion").getOrThrow().asString().getValue(), "teacher-skill-semantic-evidence-v1")
            @Expect(metadata.get("validationLevel").getOrThrow().asString().getValue(), "pending_preservation_review")
            for (lane in ["rules", "skills", "knowledge", "audit"]) { Directory.create(Path("${ctx.root}/unwrapped/${lane}"), recursive: true) }
            for (item in payload.get("files").getOrThrow().asArray().getItems()) {
                let file = item.asObject()
                _ = teacherAtomicWrite("${ctx.root}/unwrapped/${file.get("path").getOrThrow().asString().getValue()}",
                    file.get("content").getOrThrow().asString().getValue())
            }
            _ = teacherAtomicWrite("${ctx.root}/unwrapped/candidate-set-manifest.json", evidence + "\n")
            @Expect(spDiagnostic({=> _ = parseTeacherContextCandidateSetDirectoryV2(ctx.root,
                "${ctx.root}/unwrapped", baseContextRoot: "${ctx.root}/base")}), "candidate_set_schema_invalid")

            @Expect(spDiagnostic({=> _ = approveTeacherContextCandidateSetV2(ctx.root,
                "${ctx.root}/drafts/semantic-draft", "${ctx.root}/source", "${ctx.root}/protected", "${ctx.root}/base",
                "approve", "reviewer", "review", "2026-10-20T00:00:00Z")}), "candidate_set_schema_invalid")
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv14SemanticProviderUsesTrustedPolicyAndKeepsFailureBounds(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build()
            let raw = renderTeacherFailureAssetGenerationRequest(ctx.draft().generationRequest)
            for ((mode, expected) in [("valid", "ok"), ("malformed", "malformed_json"),
                ("timeout", "provider_timeout"), ("oversized", "payload_too_large"), ("invalid_utf8", "invalid_response_encoding")]) {
                Directory.create(Path("${ctx.root}/provider-${mode}"), recursive: true)
                let parent = canonicalize(Path("${ctx.root}/provider-${mode}")).toString()
                _ = teacherAtomicWrite("${parent}/request.json", raw + "\n")
                let provider = SprProvider(mode)
                let result = executeTeacherFailureAssetProviderGenerator(["--request", "${parent}/request.json",
                    "--output", "${parent}/response.json"], executor: provider, codexExecutable: "fake", timeoutMillis: 1000)
                @Expect(result.diagnostic, expected)
                @Expect(result.ok, mode == "valid")
                if (mode == "valid") {
                    @Expect(provider.prompt.contains("explicit reviewed-semantic-v1 Skill replacement"), true)
                    @Expect(provider.prompt.contains("Never delete, rewrite, reorder"), false)
                    _ = parseTeacherFailureAssetGenerationResponseForRequest(teacherReadUtf8File(
                        "${parent}/response.json").trimAscii(), ctx.draft().generationRequest)
                } else { @Expect(exists(Path("${parent}/response.json")), false) }
            }
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv15WrongIdentityAndRehashedIncompleteEvidenceReject(): Unit {
        let ctx = SprContext()
        try {
            ctx.executor.mismatchedIdentity = true
            @Expect(spDiagnostic({=> _ = ctx.build()}), "student_validation_identity_mismatch")
            @Expect(exists(Path("${ctx.root}/drafts/semantic-draft")), false)
            ctx.executor.mismatchedIdentity = false
            _ = ctx.build()
            let raw = teacherReadUtf8File("${ctx.root}/drafts/semantic-draft/draft.json").trimAscii()
            let modified = raw.replace("fixture-0", "removed-fixture")
            @Expect(modified != raw, true)
            @Expect(spDiagnostic({=> _ = parseTeacherSkillSemanticDraft(modified, ctx.base)}) != "accepted", true)
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv11SemanticWholeViewBudgetRejectsBeforeFixtureCalls(): Unit {
        let ctx = SprContext()
        try {
            ctx.generator.procedure = String(Array<Rune>(24500, repeat: r'x'))
            @Expect(spDiagnostic({=> _ = ctx.build()}), "candidate_lane_budget_exceeded")
            @Expect(ctx.executor.calls, 0)
            @Expect(exists(Path("${ctx.root}/drafts/semantic-draft")), false)
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv15FailedFixtureCannotPublishDraft(): Unit {
        let ctx = SprContext()
        try {
            ctx.executor.fail = true
            @Expect(spDiagnostic({=> _ = ctx.build()}), "candidate_skills_execution_invalid")
            @Expect(exists(Path("${ctx.root}/drafts/semantic-draft")), false)
            @Expect(exists(Path("${ctx.root}/final/semantic-draft")), false)
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv16MissingWitnessBlocksReviewDespiteAllFixturesPassing(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build(); @Expect(ctx.executor.calls, 7)
            @Expect(spDiagnostic({=> _ = writeTeacherSkillPreservationReview(ctx.root,
                "${ctx.root}/drafts/semantic-draft", "${ctx.root}/base", ctx.draft().draftHash,
                [ctx.witnesses()[0]], "reviewer", "2026-10-20T00:00:00Z", "${ctx.root}/missing-review.json")}),
                "skill_preservation_coverage_mismatch")
            @Expect(exists(Path("${ctx.root}/missing-review.json")), false)
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv17ReviewHashAndRetainedStatusAreMandatory(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build(); let raw = ctx.review()
            @Expect(spDiagnostic({=> _ = parseTeacherSkillPreservationReview(raw.replace("retained", "dropped"))}),
                "skill_preservation_review_invalid")
            @Expect(spDiagnostic({=> _ = ctx.finalize(spHash(r'f'))}), "skill_preservation_review_mismatch")
            let changed = raw.replace(ctx.draft().draftHash, spHash(r'f'))
            _ = teacherAtomicWrite("${ctx.root}/preservation-review.json", changed + "\n")
            @Expect(spDiagnostic({=> _ = ctx.finalize("sha256:${teacherStableHash(changed)}")}),
                "skill_preservation_review_mismatch")
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv09And18RuneSpansCoverUnicodeWithoutByteSlicing(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build(); let text = ctx.draft().proposal.content
            let quoteRunes = "中文🙂".toRuneArray(); let all = text.toRuneArray()
            var start: Int64 = -1
            for (i in 0..=all.size - quoteRunes.size) {
                if (String(all[i..i + quoteRunes.size]) == "中文🙂") { start = i; break }
            }
            @Expect(start >= 0, true)
            let good = TeacherSkillPreservationWitness("LC01", "retained", start, 3, "中文🙂")
            let raw = writeTeacherSkillPreservationReview(ctx.root, "${ctx.root}/drafts/semantic-draft", "${ctx.root}/base",
                ctx.draft().draftHash, [good, ctx.witnesses()[1]], "reviewer", "2026-10-20T00:00:00Z", "${ctx.root}/unicode-review.json")
            @Expect(parseTeacherSkillPreservationReview(raw).obligations[0].evidenceQuote, "中文🙂")
            for (bad in [TeacherSkillPreservationWitness("LC01", "retained", start + 1, 3, "中文🙂"),
                TeacherSkillPreservationWitness("LC01", "retained", Int64.Max, Int64.Max, "中文🙂"),
                TeacherSkillPreservationWitness("LC01", "retained", start, 3, "stale")]) {
                @Expect(spDiagnostic({=> _ = writeTeacherSkillPreservationReview(ctx.root,
                    "${ctx.root}/drafts/semantic-draft", "${ctx.root}/base", ctx.draft().draftHash,
                    [bad, ctx.witnesses()[1]], "reviewer", "2026-10-20T00:00:00Z", "${ctx.root}/bad-review.json")}),
                    "skill_preservation_quote_mismatch")
            }
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv19DraftAndSourceDriftBlockFinalization(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build(); let raw = ctx.review(); let draftHash = ctx.draft().draftHash
            _ = teacherAtomicWrite("${ctx.root}/source/sources/failure.json", "drift\n")
            @Expect(spDiagnostic({=> _ = ctx.finalize("sha256:${teacherStableHash(raw)}")}) != "accepted", true)
            @Expect(exists(Path("${ctx.root}/final/semantic-draft")), false)
            let path = "${ctx.root}/drafts/semantic-draft/draft.json"
            _ = teacherAtomicWrite(path, teacherReadUtf8File(path) + " ")
            @Expect(spDiagnostic({=> _ = readTeacherSkillSemanticDraft(ctx.root,
                "${ctx.root}/drafts/semantic-draft", "${ctx.root}/base", draftHash)}), "skill_preservation_draft_mismatch")
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv10And19InvalidReviewEncodingAndSymlinksReject(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build(); let raw = ctx.review(); let draft = ctx.draft()
            let link = "${ctx.root}/draft-link"
            SymbolicLink.create(Path(link), to: Path("${ctx.root}/drafts/semantic-draft"))
            @Expect(spDiagnostic({=> _ = readTeacherSkillSemanticDraft(ctx.root, link, "${ctx.root}/base", draft.draftHash)}),
                "artifact_input_invalid")
            @Expect(spDiagnostic({=> _ = readTeacherSkillSemanticDraft(ctx.root,
                "${ctx.root}/drafts/../drafts/semantic-draft", "${ctx.root}/base", draft.draftHash)}), "artifact_input_invalid")
            File.writeTo(Path("${ctx.root}/preservation-review.json"), [UInt8(0xff), UInt8(0x80)])
            @Expect(spDiagnostic({=> _ = ctx.finalize("sha256:${teacherStableHash(raw)}")}), "invalid_response_encoding")
            @Expect(exists(Path("${ctx.root}/final/semantic-draft")), false)
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv19ChangedCurrentBaseAfterReviewCannotFinalize(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build(); let raw = ctx.review(); let draftHash = ctx.draft().draftHash
            let path = "${ctx.root}/base/student-skills.prompt.md"
            _ = teacherAtomicWrite(path, teacherReadUtf8File(path) + "changed base")
            @Expect(spDiagnostic({=> _ = finalizeTeacherSkillSemanticDraft(ctx.root,
                "${ctx.root}/drafts/semantic-draft", "${ctx.root}/base", draftHash,
                "${ctx.root}/preservation-review.json", "sha256:${teacherStableHash(raw)}",
                "${ctx.root}/source", "${ctx.root}/protected", "${ctx.root}/final")}), "candidate_base_composite_mismatch")
            @Expect(exists(Path("${ctx.root}/final/semantic-draft")), false)
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv20ReviewReadFailureIsStableAndPublishesNothing(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build(); let raw = ctx.review()
            let path = "${ctx.root}/preservation-review.json"
            @Expect(chmod(path, UInt32(0o000)), 0)
            try {
                @Expect(spDiagnostic({=> _ = ctx.finalize("sha256:${teacherStableHash(raw)}")}),
                    "skill_preservation_artifact_invalid")
                @Expect(exists(Path("${ctx.root}/final/semantic-draft")), false)
                @Expect(Directory.readFrom(Path("${ctx.root}/final")).isEmpty(), true)
            } finally { _ = chmod(path, UInt32(0o600)) }
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv20ExistingReviewAndCandidateAreImmutableConflicts(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build(); let raw = ctx.review()
            @Expect(spDiagnostic({=> _ = ctx.review()}), "skill_preservation_output_exists")
            _ = ctx.finalize("sha256:${teacherStableHash(raw)}")
            @Expect(spDiagnostic({=> _ = ctx.finalize("sha256:${teacherStableHash(raw)}")}), "skill_preservation_output_exists")
            for (entry in Directory.readFrom(Path("${ctx.root}/final"))) { @Expect(entry.name.startsWith(".stage-"), false) }
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv21And22FinalizeHasZeroProviderCallsAndApprovalIsSeparate(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build(); let raw = ctx.review()
            let generatorCalls = ctx.generator.calls; let executorCalls = ctx.executor.calls
            let candidate = ctx.finalize("sha256:${teacherStableHash(raw)}")
            @Expect(ctx.generator.calls, generatorCalls); @Expect(ctx.executor.calls, executorCalls)
            @Expect(generatorCalls, 1); @Expect(executorCalls, 7)
            let op = parseTeacherContextAssetOperation(teacherReadUtf8File(
                "${ctx.root}/final/semantic-draft/skills/${ctx.contract.assetId}/operation.json").trimAscii())
            @Expect(op.preservationPolicy, "reviewed-semantic-v1")
            @Expect(op.preservationContractHash, teacherSkillPreservationContractHash(ctx.contract))
            @Expect(op.preservationReviewHash, "sha256:${teacherStableHash(raw)}")
            @Expect(candidate.rules.hash, ctx.base.rulesHash); @Expect(candidate.knowledge.hash, ctx.base.knowledgeHash)
            @Expect(exists(Path("${ctx.root}/final/semantic-draft/approval.json")), false)
            for (decision in ["approve", "reject"]) {
                let approval = approveTeacherContextCandidateSetV2(ctx.root, "${ctx.root}/final/semantic-draft",
                    "${ctx.root}/source", "${ctx.root}/protected", "${ctx.root}/base", decision,
                    "reviewer", "Synthetic reviewed contract", "2026-10-20T00:00:00Z")
                @Expect(approval.contains("\"decision\":\"${decision}\""), true)
            }
            // Rehashing one proof alone cannot satisfy the complete candidate inventory.
            let proofPath = "${ctx.root}/final/semantic-draft/skills/${ctx.contract.assetId}/preservation-review.json"
            _ = teacherAtomicWrite(proofPath, raw.replace("中文🙂", "中文") + "\n")
            @Expect(spDiagnostic({=> _ = parseTeacherContextCandidateSetDirectoryV2(ctx.root,
                "${ctx.root}/final/semantic-draft", baseContextRoot: "${ctx.root}/base")}) != "accepted", true)
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv25RevalidationRetainsBoundProofInsteadOfDowngradingOperation(): Unit {
        let ctx = SprContext()
        try {
            _ = ctx.build(); let review = ctx.review()
            _ = ctx.finalize("sha256:${teacherStableHash(review)}")
            Directory.create(Path("${ctx.root}/revalidated"), recursive: true)
            let result = revalidateTeacherContextCandidateSetV2(TeacherContextCandidateCombineRequestV2(ctx.root,
                ["${ctx.root}/final/semantic-draft"], "${ctx.root}/base", ctx.closure, sprFixtures(), ctx.executor,
                "semantic-revalidated", "${ctx.root}/revalidated"))
            @Expect(result.skills.hash, ctx.draft().modelViewHash)
            let path = "${ctx.root}/revalidated/semantic-revalidated/skills/${ctx.contract.assetId}"
            @Expect(parseTeacherContextAssetOperation(teacherReadUtf8File("${path}/operation.json").trimAscii()).preservationPolicy,
                "reviewed-semantic-v1")
            @Expect(teacherReadUtf8File("${path}/preservation-review.json"), review + "\n")
        } finally { ctx.cleanup() }
    }
    @TestCase public func spv12NewCommandOutputAndPolicyOptionsAreExplicit(): Unit {
        for (action in ["draft", "review", "finalize"]) {
            @Expect(renderTeacherSkillPreservationOutput(action, spHash(r'a'), false).contains("\"ok\""), false)
            @Expect(renderTeacherSkillPreservationOutput(action, spHash(r'a'), true).contains("\"ok\":true"), true)
        }
        let flags = ["failure-assets-build", "--skill-replacement-policy", "reviewed-semantic-v1",
            "--skill-preservation-contract", "fixture-contract.json", "--skill-operation", "replace",
            "--skill-asset-id", "existing-skill", "--skill-expected-old-hash", spHash(r'a')]
        @Expect(parseTeacherCliOptions(flags).skillReplacementPolicy, "reviewed-semantic-v1")
        @Expect(spDiagnostic({=> _ = parseTeacherCliOptions(["failure-assets-build",
            "--skill-replacement-policy", "reviewed-semantic-v1"])}), "skill_preservation_policy_invalid")
        @Expect(spDiagnostic({=> _ = parseTeacherCliOptions(["context-seed-build",
            "--skill-replacement-policy", "reviewed-semantic-v1"])}), "skill_preservation_policy_invalid")
    }
}
