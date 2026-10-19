package cangjie_teacher_test

import std.collection.*
import std.fs.*
import std.time.*
import std.unittest.testmacro.*
import cangjie_teacher.*

private class CombineStudentExecutor <: TeacherAssetFixtureExecutor {
    private let identity = sealTeacherValidationIdentity("codex", "gpt-5.6-sol", "claude-code-2.1.0",
        "sha256:${teacherStableHash("combine-runtime")}",
        "sha256:${teacherStableHash("combine-control")}",
        "sha256:${teacherStableHash("combine-prompt")}")
    public var calls: Int64 = 0
    public var identityMismatch = false
    public let hashes = ArrayList<String>()
    public func executorKind(): String { "student_completion_non_humaneval" }
    public func providerIdentityHash(): String {
        if (identityMismatch) { "sha256:${String(Array<Rune>(64, repeat: r'f'))}" }
        else { identity.identityHash }
    }
    public func modelVersion(): String { identity.modelVersion }
    public func validationIdentity(): TeacherValidationIdentity { identity }
    public func execute(target: TeacherAssetValidationTarget,
        fixture: TeacherAssetFixture): (Int64, String, String) {
        calls += 1; hashes.add(target.candidateProjectionHash)
        let transcript = buildTeacherStudentValidationTranscript(fixture, target,
            fixture.expectedEvidence, "sha256:${teacherStableHash("combine-${calls}")}", 0)
        (0, fixture.expectedEvidence, renderTeacherStudentValidationTranscript(transcript))
    }
}

private func combineFixtures(): Array<TeacherAssetFixture> {
    [
        TeacherAssetFixture("combine-unit", "unit", "non_humaneval_experiment", "Unit text boundary.", "unit-ok"),
        TeacherAssetFixture("combine-positive", "positive", "non_humaneval_experiment", "Positive text boundary.", "positive-ok"),
        TeacherAssetFixture("combine-negative", "negative", "non_humaneval_experiment", "Reject invalid boundary.", "negative-ok"),
        TeacherAssetFixture("combine-boundary", "boundary", "non_humaneval_experiment", "中文🙂 boundary.", "boundary-ok"),
        TeacherAssetFixture("combine-general-a", "generalization", "non_humaneval_experiment", "General label.", "general-a-ok"),
        TeacherAssetFixture("combine-general-b", "generalization", "non_humaneval_experiment", "General list.", "general-b-ok"),
        TeacherAssetFixture("combine-general-c", "generalization", "non_humaneval_experiment", "General empty text.", "general-c-ok")
    ]
}

private func combineProposal(index: Int64): TeacherFailureAssetGenerationResponse {
    let title = "Preserve Rune boundary ${index} 中文🙂"
    let content = "Apply Rune-safe boundary policy ${index} to reusable output. 中文🙂"
    let trigger = "When rendering reusable text ${index}"
    let scope = "Cangjie text output ${index}"
    let evidence = "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\",\"lane\":\"rules\"," +
        "\"title\":\"${title}\",\"content\":\"${content}\",\"trigger\":\"${trigger}\"," +
        "\"scope\":\"${scope}\",\"priority\":${100 + index}}"
    TeacherFailureAssetGenerationResponse("rules", title, content, trigger, scope, 100 + index,
        "sha256:${teacherStableHash(evidence)}")
}

private func combineClassification(hash: String): TeacherFailureAssetClassification {
    sealTeacherFailureAssetClassification(TeacherFailureAssetClassification(
        "ckb-completion-failure-classification-v2", hash, "rules_gap", false, false, true,
        "missing_global_invariant", ""))
}

private func combinePrepare(root: String,
    baseFixture!: String = "fixtures/failure_assets_e2e/base-context"): (TeacherContextBaseStateV2, TeacherContextSourceClosure) {
    teacherCopyTree(baseFixture, "${root}/base-context")
    let knowledgeCandidateHash = "sha256:${String(Array<Rune>(64, repeat: r'5'))}"
    _ = teacherAtomicWrite("${root}/base-context/knowledge-reference.json",
        teacherReadUtf8File("${root}/base-context/knowledge-reference.json").replace(
            "\"knowledgeCandidateHash\":\"sha256:39c400fb1e29b16784f5305012430e3cdcc35e7d4b2c6aceb37b4e6892d29ece\"",
            "\"knowledgeCandidateHash\":\"${knowledgeCandidateHash}\""))
    teacherCopyTree("fixtures/failure_assets_e2e/scaffold-delta/source-root", "${root}/source-root")
    teacherCopyTree("fixtures/failure_assets_e2e/scaffold-delta/protected-root", "${root}/protected-root")
    Directory.create(Path("${root}/exports"), recursive: true)
    (loadTeacherContextBaseStateV2(root, "${root}/base-context"),
        loadTeacherContextSourceClosure(root, "${root}/source-root", "${root}/protected-root"))
}

private func combineResealTrailingHash(raw: String, marker: String): (String, String) {
    let clean = raw.trimAscii(); let runes = clean.toRuneArray()
    let suffixSize = (marker + "sha256:" + String(Array<Rune>(64, repeat: r'0')) + "\"}")
        .toRuneArray().size
    let prefix = String(runes[..runes.size - suffixSize])
    let hash = "sha256:${teacherStableHash(prefix + "}")}"
    (prefix + marker + hash + "\"}\n", hash)
}

private func combineInstallHistoricalMarkerBase(root: String): TeacherContextBaseStateV2 {
    let baseRoot = "${root}/base-context"
    let body = "Retain approved solution_cj schema."
    let content = "\n## Existing rule\n\n${body}\n\nTrigger: review\nScope: global\n"
    let sourceHash = "sha256:${String(Array<Rune>(64, repeat: r'1'))}"
    let fields = ["existing-rule", "existing-rule-concept", "Existing rule", body, "review",
        "global", "100", "independent_manifest", sourceHash, "rules", "independent",
        "sha256:${String(Array<Rune>(64, repeat: r'6'))}",
        "sha256:${String(Array<Rune>(64, repeat: r'7'))}",
        "sha256:${String(Array<Rune>(64, repeat: r'8'))}",
        "sha256:${String(Array<Rune>(64, repeat: r'9'))}"]
    let canonical = teacherJoin(fields.map({field: String => "${field.toArray().size}:${field}"}), "")
    let oldBody = "Keep existing rule context."
    let oldContent = "\\n## Existing rule\\n\\nKeep existing rule context.\\n\\n" +
        "Trigger: review\\nScope: global\\n"
    let escapedContent = content.replace("\n", "\\n")
    var rules = teacherReadUtf8File("${baseRoot}/student-agents-rules.json")
        .replace("\"contentBytes\":94", "\"contentBytes\":${("# Student Rules\n" + content).toArray().size}")
        .replace("\"body\":\"${oldBody}\"", "\"body\":\"${body}\"")
        .replace("\"contentHash\":\"sha256:6872b810dc41a35220b0910ae7f134afa98e8749dff490ebf285537aabe668b6\"",
            "\"contentHash\":\"sha256:${teacherStableHash(content)}\"")
        .replace("\"canonicalHash\":\"sha256:d9f6c81e7341a5e33fe9896e0bb7531fb1cb6b890fc9f824f336332d42e57f5d\"",
            "\"canonicalHash\":\"sha256:${teacherStableHash(canonical)}\"")
        .replace("\"content\":\"${oldContent}\"", "\"content\":\"${escapedContent}\"")
    let sealedRules = combineResealTrailingHash(rules, ",\"canonicalHash\":\"")
    let visible = "# Student Rules\n" + content
    let rulesHash = "sha256:${teacherStableHash(visible)}"
    let skillsHash = "sha256:fc678ff9d5360559bb4455838eafaf91544a9ad42e747e6b8c453ebe7c335f14"
    let knowledgeHash = "sha256:39c400fb1e29b16784f5305012430e3cdcc35e7d4b2c6aceb37b4e6892d29ece"
    let sourceClosureHash = "sha256:${String(Array<Rune>(64, repeat: r'3'))}"
    let protectedClosureHash = "sha256:${String(Array<Rune>(64, repeat: r'4'))}"
    let combinationValues = [rulesHash, skillsHash, knowledgeHash, sourceClosureHash,
        protectedClosureHash]
    let combinationEvidence = teacherJoin(combinationValues.map(
        {value: String => "${value.toArray().size}:${value}"}), "")
    let combinationHash = "sha256:${teacherStableHash(combinationEvidence)}"
    var manifest = teacherReadUtf8File("${baseRoot}/student-context-manifest.json")
        .replace("sha256:f973c7709689b1a6a9490e07ad84c8349b2388f575560dc3bed646f9cf878185", rulesHash)
        .replace("sha256:ace4b0ba120c254d6046570fc0f7be047a40367c982649997f95e7811243a1f0",
            sealedRules[1])
        .replace("\"rulesContentBytes\":94", "\"rulesContentBytes\":${visible.toArray().size}")
        .replace("sha256:73661941f207eff70f655dfca65602ede84213e59c1c575584125b6a3377ff47",
            combinationHash)
    manifest = combineResealTrailingHash(manifest, ",\"compositeHash\":\"")[0]
    let audit = teacherReadUtf8File("${baseRoot}/combination-audit.json").replace(
        "sha256:73661941f207eff70f655dfca65602ede84213e59c1c575584125b6a3377ff47",
        combinationHash)
    _ = teacherAtomicWrite("${baseRoot}/student-agents-rules.json", sealedRules[0])
    _ = teacherAtomicWrite("${baseRoot}/AGENTS.md", visible)
    _ = teacherAtomicWrite("${baseRoot}/student-context-manifest.json", manifest)
    _ = teacherAtomicWrite("${baseRoot}/combination-audit.json", audit)
    loadTeacherContextBaseStateV2(root, baseRoot)
}

private func combineSibling(root: String, base: TeacherContextBaseStateV2,
    closure: TeacherContextSourceClosure, index: Int64, executor: CombineStudentExecutor): String {
    let hash = "77271cefb38180b274bc6e41f8a5e9feddc035db05c30947dffbd544d2cd4319"
    let classification = combineClassification(hash)
    let proposal = combineProposal(index)
    let ruleId = "combine-rule-${index}"
    let projected = buildTeacherRuleCandidate(classification, ruleId, "combine-concept-${index}",
        proposal.title, proposal.content, proposal.trigger, proposal.scope, proposal.priority,
        "completion_failure", hash, TeacherRuleTestBundle(executeTeacherAssetFixtureBundle(
            combineFixtures(), executor, buildTeacherAssetValidationTarget("rules",
                base.rulesVisible, base.compositeHash, executor.validationIdentity()))))
    let operation = buildTeacherContextAssetOperation("rules", ruleId, "add", "",
        projected.canonicalHash, base.rulesAssets)
    let single = renderTeacherAgentsMarkdown([projected])
    let fragment = String(single.toRuneArray()["# Student Rules\n".toRuneArray().size..])
    let visible = teacherContextAssetProjection("rules", applyTeacherContextAssetOperation(
        base.rulesAssets, operation, fragment, priority: projected.priority))
    let executions = executeTeacherAssetFixtureBundle(combineFixtures(), executor,
        buildTeacherAssetValidationTarget("rules", visible, base.compositeHash,
            executor.validationIdentity()))
    let candidateRule = buildTeacherRuleCandidate(classification, ruleId, "combine-concept-${index}",
        proposal.title, proposal.content, proposal.trigger, proposal.scope, proposal.priority,
        "completion_failure", hash, TeacherRuleTestBundle(executions))
    let finalOperation = buildTeacherContextAssetOperation("rules", ruleId, "add", "",
        candidateRule.canonicalHash, base.rulesAssets)
    let files = teacherRuleCandidateArtifactFiles(candidateRule, finalOperation)
    let rules = TeacherContextLaneV2(true, "sha256:${teacherStableHash(visible)}",
        teacherContextLaneTreeHashV2(files), base.rulesAssets.size + 1,
        "humaneval_164_derived", visible, files)
    let skills = TeacherContextLaneV2(false, base.skillsHash, teacherContextLaneTreeHashV2([]),
        base.skillsCount, base.skillsLineage, base.skillsVisible, [])
    let knowledge = TeacherContextLaneV2(false, base.knowledgeHash, teacherContextLaneTreeHashV2([]),
        1, base.knowledgeLineage, base.knowledgeVisible, [])
    let bound = bindTeacherContextSourceClosureToBase(closure, base.closureBindings)
    let candidate = sealTeacherContextCandidateSetV2("sibling-${index}", base.compositeHash,
        "student_validated", "sha256:${String(Array<Rune>(64, repeat: r'a'))}", bound,
        rules, skills, knowledge, base.knowledgeVersion, skillProjectionPolicy: base.skillProjectionPolicy)
    _ = exportTeacherContextCandidateSetV2(candidate, root, "${root}/exports",
        baseContextRoot: "${root}/base-context")
    "${root}/exports/sibling-${index}"
}

@Test
public class TeacherContextCandidateCombineTest {
    // TCS-POS-01: inherited, previously approved protocol vocabulary is not a new delta leak.
    @TestCase public func incrementalAuditAllowsInheritedHistoricalDirectMarker(): Unit {
        let audit = auditTeacherIncrementalAssetCombinationLeakage(
            "new reusable rule", "", "", "historical solution_cj contract\nnew reusable rule",
            "existing skill", "existing knowledge", [])
        @Expect(audit.passed, true)
        @Expect(audit.violations.isEmpty(), true)
    }

    // TCS-NEG-01: marker checks remain case-insensitive and apply to newly changed material.
    @TestCase public func incrementalAuditRejectsDirectMarkerInChangedDelta(): Unit {
        let audit = auditTeacherIncrementalAssetCombinationLeakage(
            "new SoLuTiOn_Cj directive", "", "", "historical rule\nnew SoLuTiOn_Cj directive",
            "existing skill", "existing knowledge", [])
        @Expect(audit.passed, false)
        @Expect(audit.violations.contains("combined_protected_directive"), true)
    }

    // TCS-NEG-02: similarity still sees inherited and changed text as one full projection.
    @TestCase public func incrementalAuditRejectsProtectedSimilarityAcrossInheritedAndDelta(): Unit {
        let inherited = "historical rule\nScope: global"
        let changed = "\n## Reusable rule\nnew guidance"
        let protected = "scope global ## reusable"
        @Expect(auditTeacherAssetCombinationLeakage(inherited, "", "", [protected]).passed, true)
        @Expect(auditTeacherAssetCombinationLeakage(changed, "", "", [protected]).passed, true)
        let audit = auditTeacherIncrementalAssetCombinationLeakage(changed, "", "",
            "${inherited} ${changed}", "", "", [protected])
        @Expect(audit.passed, false)
        @Expect(audit.violations.contains("combined_protected_artifact_similarity"), true)
    }

    // TCS-UT-01: an empty changed set cannot disable full-context protected similarity.
    @TestCase public func incrementalAuditUsesFullContextAtEmptyDeltaBoundary(): Unit {
        let protected = "stable protected historical phrase"
        let audit = auditTeacherIncrementalAssetCombinationLeakage("", "", "",
            protected, "", "", [protected])
        @Expect(audit.passed, false)
        @Expect(audit.violations.contains("combined_protected_artifact_similarity"), true)
    }

    // TCS-POS-01 integration: revalidation accepts a safe delta over an approved historical Rule.
    @TestCase public func revalidatesSafeDeltaOverHistoricalSolutionMarker(): Unit {
        let root = "/tmp/teacher-revalidate-historical-marker-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            let prepared = combinePrepare(root)
            let base = combineInstallHistoricalMarkerBase(root)
            let source = combineSibling(root, base, prepared[1], 1, CombineStudentExecutor())
            let revalidated = revalidateTeacherContextCandidateSetV2(
                TeacherContextCandidateCombineRequestV2(root, [source], "${root}/base-context",
                    prepared[1], combineFixtures(), CombineStudentExecutor(),
                    "revalidated-historical-marker", "${root}/exports"))
            @Expect(revalidated.rules.visibleContent.contains("approved solution_cj"), true)
            @Expect(revalidated.rules.visibleContent.contains("Apply Rune-safe boundary policy 1"), true)
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    // TRCU-POS-01: candidate delta parsing accepts a seventeenth Rule while the
    // independent source-export fan-in cap remains unchanged.
    @TestCase public func sp07CombineAndRevalidateInheritProjectedBasePolicy(): Unit {
        let root="/tmp/teacher-combine-projection-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root),recursive:true)
            let prepared=combinePrepare(root,baseFixture:"fixtures/skill_projection/base-context-v3")
            let base=prepared[0]
            let sources=[combineSibling(root,base,prepared[1],1,CombineStudentExecutor()),
                combineSibling(root,base,prepared[1],2,CombineStudentExecutor())]
            let combined=combineTeacherContextCandidateSetsV2(TeacherContextCandidateCombineRequestV2(
                root,sources,"${root}/base-context",prepared[1],combineFixtures(),
                CombineStudentExecutor(),"projected-combined","${root}/exports"))
            @Expect(combined.skillProjectionPolicy,"id-title-applicability-procedure-v1")
            @Expect(combined.skills.visibleContent,base.skillsVisible)
            @Expect(combined.skills.hash,base.skillsHash)
            let revalidated=revalidateTeacherContextCandidateSetV2(TeacherContextCandidateCombineRequestV2(
                root,["${root}/exports/projected-combined"],"${root}/base-context",prepared[1],
                combineFixtures(),CombineStudentExecutor(),"projected-revalidated","${root}/exports"))
            @Expect(revalidated.skillProjectionPolicy,combined.skillProjectionPolicy)
            @Expect(revalidated.skills.hash,base.skillsHash)
            let loaded=parseTeacherContextCandidateSetDirectoryV2(root,
                "${root}/exports/projected-revalidated",baseContextRoot:"${root}/base-context")
            @Expect(loaded.candidateSetHash,revalidated.candidateSetHash)
        } finally { try { remove(Path(root),recursive:true) } catch (_:Exception) {} }
    }

    @TestCase public func combinesAndReloadsSeventeenRuleDeltas(): Unit {
        let root = "/tmp/teacher-combine-seventeen-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            let prepared = combinePrepare(root)
            let sourceExecutor = CombineStudentExecutor()
            let firstSources = ArrayList<String>()
            for (i in 1..17) {
                firstSources.add(combineSibling(root, prepared[0], prepared[1], i,
                    sourceExecutor))
            }
            let combinedSixteen = combineTeacherContextCandidateSetsV2(
                TeacherContextCandidateCombineRequestV2(root, firstSources.toArray(),
                    "${root}/base-context", prepared[1], combineFixtures(),
                    CombineStudentExecutor(), "rules-count-sixteen", "${root}/exports"))
            let seventeenth = combineSibling(root, prepared[0], prepared[1], 17,
                sourceExecutor)
            let combinedSeventeen = combineTeacherContextCandidateSetsV2(
                TeacherContextCandidateCombineRequestV2(root,
                    ["${root}/exports/${combinedSixteen.candidateSetId}", seventeenth],
                    "${root}/base-context", prepared[1], combineFixtures(),
                    CombineStudentExecutor(), "rules-count-seventeen", "${root}/exports"))
            @Expect(combinedSeventeen.rules.count, prepared[0].rulesCount + 17)
            let reloaded = parseTeacherContextCandidateSetDirectoryV2(root,
                "${root}/exports/rules-count-seventeen",
                baseContextRoot: "${root}/base-context")
            @Expect(reloaded.rules.count, combinedSeventeen.rules.count)
            @Expect(reloaded.rules.visibleContent.contains("Preserve Rune boundary 17 中文🙂"), true)
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func revalidatesOneRulesCandidateWithoutSemanticDrift(): Unit {
        let root = "/tmp/teacher-revalidate-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            let prepared = combinePrepare(root); let oldExecutor = CombineStudentExecutor()
            let source = combineSibling(root, prepared[0], prepared[1], 1, oldExecutor)
            let sourceCandidate = parseTeacherContextCandidateSetDirectoryV2(root, source,
                baseContextRoot: "${root}/base-context")
            let executor = CombineStudentExecutor()
            let revalidated = revalidateTeacherContextCandidateSetV2(
                TeacherContextCandidateCombineRequestV2(root, [source], "${root}/base-context",
                    prepared[1], combineFixtures(), executor, "revalidated-unicode", "${root}/exports"))
            @Expect(revalidated.rules.visibleContent, sourceCandidate.rules.visibleContent)
            @Expect(revalidated.rules.hash, sourceCandidate.rules.hash)
            @Expect(revalidated.classificationManifestHash, sourceCandidate.classificationManifestHash)
            @Expect(executor.calls, combineFixtures().size)
            for (file in revalidated.rules.files) {
                if (file.path.endsWith("/execution.json")) {
                    @Expect(file.content.contains(executor.providerIdentityHash()), true)
                }
            }
            var existsDiagnostic = ""
            try { _ = revalidateTeacherContextCandidateSetV2(
                TeacherContextCandidateCombineRequestV2(root, [source], "${root}/base-context",
                    prepared[1], combineFixtures(), CombineStudentExecutor(),
                    "revalidated-unicode", "${root}/exports")) }
            catch (e: Exception) { existsDiagnostic = e.message }
            @Expect(existsDiagnostic, "candidate_output_exists")

            let mismatchExecutor = CombineStudentExecutor(); mismatchExecutor.identityMismatch = true
            var identityDiagnostic = ""
            try { _ = revalidateTeacherContextCandidateSetV2(
                TeacherContextCandidateCombineRequestV2(root, [source], "${root}/base-context",
                    prepared[1], combineFixtures(), mismatchExecutor,
                    "identity-mismatch", "${root}/exports")) }
            catch (e: Exception) { identityDiagnostic = e.message }
            @Expect(identityDiagnostic, "student_validation_identity_mismatch")

            let badFixtures = combineFixtures()
            badFixtures[0] = TeacherAssetFixture("combine-unit", "unit",
                "non_humaneval_experiment", "Unit text boundary.", "wrong")
            var fixtureDiagnostic = ""
            try { _ = revalidateTeacherContextCandidateSetV2(
                TeacherContextCandidateCombineRequestV2(root, [source], "${root}/base-context",
                    prepared[1], badFixtures, CombineStudentExecutor(),
                    "fixture-mismatch", "${root}/exports")) }
            catch (e: Exception) { fixtureDiagnostic = e.message }
            @Expect(fixtureDiagnostic, "candidate_test_evidence_invalid")

            let parsed = parseTeacherCliOptions(["failure-assets-revalidate",
                "--source-export", source, "--run-id", "revalidated-cli"])
            @Expect(parsed.command, "failure-assets-revalidate")
            @Expect(parsed.sourceExport, source)
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func combinesThreeRulesWithFreshExecutionAndRepeatableCliParsing(): Unit {
        let root = "/tmp/teacher-combine-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            let prepared = combinePrepare(root); let siblingExecutor = CombineStudentExecutor()
            let siblings = [combineSibling(root, prepared[0], prepared[1], 1, siblingExecutor),
                combineSibling(root, prepared[0], prepared[1], 2, siblingExecutor),
                combineSibling(root, prepared[0], prepared[1], 3, siblingExecutor)]
            let oldCalls = siblingExecutor.calls
            let executor = CombineStudentExecutor()
            let combined = combineTeacherContextCandidateSetsV2(TeacherContextCandidateCombineRequestV2(
                root, siblings, "${root}/base-context", prepared[1], combineFixtures(), executor,
                "combined-three-rules", "${root}/exports"))
            @Expect(prepared[0].knowledgeHash, "sha256:${String(Array<Rune>(64, repeat: r'5'))}")
            @Expect(combined.knowledge.hash, prepared[0].knowledgeHash)
            @Expect(combined.rules.count, prepared[0].rulesCount + 3)
            @Expect(combined.rules.visibleContent.contains("中文🙂"), true)
            @Expect(executor.calls, combineFixtures().size)
            @Expect(siblingExecutor.calls, oldCalls)
            for (hash in executor.hashes) { @Expect(hash, combined.rules.hash) }
            let oldExecution = teacherReadUtf8File("${siblings[0]}/rules/combine-rule-1/tests/combine-unit/execution.json")
            let newExecution = teacherReadUtf8File("${root}/exports/combined-three-rules/rules/" +
                "combine-rule-1/tests/combine-unit/execution.json")
            @Expect(newExecution == oldExecution, false)
            for (file in combined.rules.files) {
                if (file.path.endsWith("/execution.json")) {
                    @Expect(file.content.contains(executor.providerIdentityHash()), true)
                }
            }
            let parsed = parseTeacherCliOptions(["candidate-combine", "--source-export", siblings[0],
                "--source-export", siblings[1], "--source-export", siblings[2]])
            @Expect(parsed.sourceExports.size, Int64(3))
            let reloaded = parseTeacherContextCandidateSetDirectoryV2(root,
                "${root}/exports/combined-three-rules", baseContextRoot: "${root}/base-context")
            @Expect(reloaded.candidateSetHash, combined.candidateSetHash)
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    // CC2-NEG-02: a shared combine bundle with fewer than three independent
    // generalization fixtures is rejected before any Student provider call.
    @TestCase public func rejectsIncompleteCombineCoverageBeforeStudentExecution(): Unit {
        let root = "/tmp/teacher-combine-coverage-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            let prepared = combinePrepare(root); let sourceExecutor = CombineStudentExecutor()
            let sources = [combineSibling(root, prepared[0], prepared[1], 1, sourceExecutor),
                combineSibling(root, prepared[0], prepared[1], 2, sourceExecutor)]
            let incomplete = combineFixtures()[..5]
            let executor = CombineStudentExecutor(); var diagnostic = ""
            try { _ = combineTeacherContextCandidateSetsV2(TeacherContextCandidateCombineRequestV2(
                root, sources, "${root}/base-context", prepared[1], incomplete, executor,
                "incomplete-coverage", "${root}/exports")) }
            catch (e: Exception) { diagnostic = e.message }
            @Expect(diagnostic, "candidate_test_category_count_invalid")
            @Expect(executor.calls, Int64(0))
            @Expect(exists(Path("${root}/exports/incomplete-coverage")), false)
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func rejectsDuplicateAssetAndProtectedCombination(): Unit {
        let root = "/tmp/teacher-combine-negative-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            let prepared = combinePrepare(root); let old = CombineStudentExecutor()
            let sibling = combineSibling(root, prepared[0], prepared[1], 1, old)
            let siblingCopy = "${root}/exports/sibling-copy"
            teacherCopyTree(sibling, siblingCopy)
            var duplicate = ""
            try { _ = combineTeacherContextCandidateSetsV2(TeacherContextCandidateCombineRequestV2(
                root, [sibling, siblingCopy], "${root}/base-context", prepared[1], combineFixtures(),
                CombineStudentExecutor(), "duplicate", "${root}/exports")) }
            catch (e: Exception) { duplicate = e.message }
            @Expect(duplicate, "candidate_operation_conflict")

            let mismatch = "${root}/exports/base-mismatch"
            teacherCopyTree(sibling, mismatch)
            _ = teacherAtomicWrite("${mismatch}/candidate-set-manifest.json",
                teacherReadUtf8File("${mismatch}/candidate-set-manifest.json").replace(
                    prepared[0].compositeHash,
                    "sha256:${String(Array<Rune>(64, repeat: r'b'))}"))
            var baseMismatch = ""
            try { _ = combineTeacherContextCandidateSetsV2(TeacherContextCandidateCombineRequestV2(
                root, [sibling, mismatch], "${root}/base-context", prepared[1], combineFixtures(),
                CombineStudentExecutor(), "base-mismatch", "${root}/exports")) }
            catch (e: Exception) { baseMismatch = e.message }
            @Expect(baseMismatch, "candidate_base_composite_mismatch")

            Directory.create(Path("${root}/protected-leak"), recursive: true)
            _ = teacherAtomicWrite("${root}/protected-leak/leak.txt", "existing-rule Apply Rune-safe boundary policy 1")
            let leakClosure = loadTeacherContextSourceClosure(root, "${root}/source-root",
                "${root}/protected-leak")
            var leak = ""
            try { _ = combineTeacherContextCandidateSetsV2(TeacherContextCandidateCombineRequestV2(
                root, [sibling, combineSibling(root, prepared[0], prepared[1], 2, old)],
                "${root}/base-context", leakClosure, combineFixtures(), CombineStudentExecutor(),
                "protected-leak", "${root}/exports")) }
            catch (e: Exception) { leak = e.message }
            @Expect(leak, "protected_asset_combination")
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }
}
