package cangjie_teacher_test

import std.unittest.testmacro.*
import std.collection.*
import std.fs.*
import std.sort.*
import std.time.*
import stdx.encoding.json.*
import cangjie_teacher.*

private class S2AtomExecutor <: TeacherCommandExecutor {
    public var calls: Int64 = 0
    public func execute(spec: TeacherCommandSpec): TeacherProcessResult {
        calls += 1
        if (spec.cwd.contains("/negative") && spec.args[0] == "build") {
            TeacherProcessResult(1, "synthetic failure")
        } else { TeacherProcessResult(0, "ok") }
    }
}

private class S2FailureKnowledgeBridgeExecutor <: TeacherCommandExecutor {
    public var calls: Int64 = 0
    public var acceptNegative = false
    public func execute(spec: TeacherCommandSpec): TeacherProcessResult {
        calls += 1
        if (spec.cwd.contains("/negative") && !spec.args.isEmpty() && spec.args[0] == "build" &&
            !acceptNegative) { TeacherProcessResult(1, "no matching function for operator '()'") }
        else { TeacherProcessResult(0, "synthetic non-HumanEval command passed") }
    }
}

private func s2FailureKnowledgeInput(): TeacherFailureKnowledgeAtomInput {
    TeacherFailureKnowledgeAtomInput("standard_library", "arraylist-size-property",
        "ArrayList exposes .size as a property; do not call .size(). 中文😀",
        "Read values.size after constructing an ArrayList.",
        "https://docs.cangjie-lang.cn/docs/1.0.0/libs/std/collection/collection_package_api/collection_package_classes.html",
        "cangjie-1.0.0", "g-arraylist-size-property",
        "main() {\n    let values = [1, 2]\n    let size = values.size\n    println(size)\n}",
        "main() {\n    let values = [1, 2]\n    let size = values.size()\n    println(size)\n}",
        "main() {\n    let values = [\"中文😀\"]\n    let size = values.size\n    println(size)\n}",
        "no matching function for operator '()'", "none", "none", "none")
}

private func s2FailureKnowledgeSharedClassification(): TeacherFailureAssetClassification {
    let internal=s2InternalClassification("knowledge_gap",true,false,false,"missing_versioned_fact")
    reconcileTeacherFailureAssetClassifications(internal,internal)
}

private class S2RecordingKnowledgeAdapter <: TeacherFailureKnowledgeAdapter {
    public var observedMissingKnowledge = ""
    private let delegate: TeacherFailureKnowledgeAdapter
    public init(delegate: TeacherFailureKnowledgeAdapter) { this.delegate = delegate }
    public func build(classification: TeacherFailureAssetClassification,
        request: TeacherFailureKnowledgeRequest): TeacherFailureKnowledgeAsset {
        observedMissingKnowledge = request.missingKnowledge
        delegate.build(classification, request)
    }
}

private class S2RuleEvidenceExecutor <: TeacherAssetFixtureExecutor {
    private let label: String
    private let identity: TeacherValidationIdentity
    public init(label: String) {
        this.label = label
        this.identity = sealTeacherValidationIdentity("scaffold", "fake-rule-evidence-v1", "scaffold",
            "sha256:${teacherStableHash("rule-evidence-runtime-${label}")}",
            "sha256:${teacherStableHash("rule-evidence-control-${label}")}",
            "sha256:${teacherStableHash("rule-evidence-prompt-${label}")}")
    }
    public func executorKind(): String { "fake_contract" }
    public func providerIdentityHash(): String {
        "sha256:${teacherStableHash("rule-evidence-${label}")}"
    }
    public func modelVersion(): String { "fake-rule-evidence-v1" }
    public func validationIdentity(): TeacherValidationIdentity { identity }
    public func execute(target: TeacherAssetValidationTarget,
        fixture: TeacherAssetFixture): (Int64, String, String) {
        (0, fixture.expectedEvidence, "${label}-${fixture.fixtureId}\r\n")
    }
}

private class S2CanonicalTranscriptFixtureExecutor <: TeacherAssetFixtureExecutor {
    private let identity = sealTeacherValidationIdentity("scaffold", "fake-canonical-transcript-v1", "scaffold",
        "sha256:${teacherStableHash("canonical-transcript-runtime")}",
        "sha256:${teacherStableHash("canonical-transcript-control")}",
        "sha256:${teacherStableHash("canonical-transcript-prompt")}")
    public func executorKind(): String { "fake_contract" }
    public func providerIdentityHash(): String {
        "sha256:${teacherStableHash("canonical-transcript-fixture")}"
    }
    public func modelVersion(): String { "fake-canonical-transcript-v1" }
    public func validationIdentity(): TeacherValidationIdentity { identity }
    public func execute(target: TeacherAssetValidationTarget,
        fixture: TeacherAssetFixture): (Int64, String, String) {
        (0, fixture.expectedEvidence, "${fixture.fixtureId}  \r\n")
    }
}

private class S2CountingFixtureExecutor <: TeacherAssetFixtureExecutor {
    public var calls: Int64 = 0
    private let delegate = S2CanonicalTranscriptFixtureExecutor()
    public func executorKind(): String { delegate.executorKind() }
    public func providerIdentityHash(): String { delegate.providerIdentityHash() }
    public func modelVersion(): String { delegate.modelVersion() }
    public func validationIdentity(): TeacherValidationIdentity { delegate.validationIdentity() }
    public func execute(target: TeacherAssetValidationTarget,
        fixture: TeacherAssetFixture): (Int64, String, String) {
        calls += 1
        delegate.execute(target, fixture)
    }
}

private class S2CountingGenerator <: TeacherFailureAssetGenerator {
    public var calls: Int64 = 0
    public func generate(request: TeacherFailureAssetGenerationRequest): String {
        calls += 1
        S2Generator().generate(request)
    }
}

private class S2SizedRuleGenerator <: TeacherFailureAssetGenerator {
    private let bodyBytes: Int64
    public init(bodyBytes: Int64) { this.bodyBytes = bodyBytes }
    public func generate(request: TeacherFailureAssetGenerationRequest): String {
        let baseline: ?TeacherFailureAssetReplaceBaseline = request.baseline
        let body = match (baseline) {
            case Some(value) => value.content + "\n\n" + String(Array<Rune>(bodyBytes, repeat: r'x'))
            case None => String(Array<Rune>(bodyBytes, repeat: r'x'))
        }
        let title = match (baseline) { case Some(value) => value.title; case None => "Budget delta" }
        let trigger = match (baseline) { case Some(value) => value.trigger; case None => "budget" }
        let scope = match (baseline) { case Some(value) => value.scope; case None => "global" }
        let priority = match (baseline) { case Some(value) => value.priority; case None => Int64(100) }
        let evidence = "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\"," +
            "\"lane\":\"${request.lane}\",\"title\":\"${s2TestJsonEscape(title)}\"," +
            "\"content\":\"${s2TestJsonEscape(body)}\",\"trigger\":\"${s2TestJsonEscape(trigger)}\"," +
            "\"scope\":\"${s2TestJsonEscape(scope)}\",\"priority\":${priority}}"
        renderTeacherFailureAssetGenerationResponse(TeacherFailureAssetGenerationResponse(
            request.lane, title, body, trigger, scope, priority,
            "sha256:${teacherStableHash(evidence)}"))
    }
}

private class S2ReplaceBaselineGenerator <: TeacherFailureAssetGenerator {
    public let requests = ArrayList<TeacherFailureAssetGenerationRequest>()
    public func generate(request: TeacherFailureAssetGenerationRequest): String {
        requests.add(request)
        let baseline = match (request.baseline) {
            case Some(value) => value
            case None => throw IllegalArgumentException("test_fixture_invalid")
        }
        let trigger = if (request.lane == "rules") { baseline.trigger } else { "proposal trigger" }
        let scope = if (request.lane == "rules") { baseline.scope } else { baseline.applicability }
        let priority = if (request.lane == "rules") { baseline.priority } else { Int64(10) }
        let content = baseline.content + "\n\n追加新约束🙂"
        let evidence = "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\"," +
            "\"lane\":\"${request.lane}\",\"title\":\"${s2TestJsonEscape(baseline.title)}\"," +
            "\"content\":\"${s2TestJsonEscape(content)}\",\"trigger\":\"${s2TestJsonEscape(trigger)}\"," +
            "\"scope\":\"${s2TestJsonEscape(scope)}\",\"priority\":${priority}}"
        renderTeacherFailureAssetGenerationResponse(TeacherFailureAssetGenerationResponse(
            request.lane, baseline.title, content, trigger, scope, priority,
            "sha256:${teacherStableHash(evidence)}"))
    }
}

private class R6CandidateAwareFixtureExecutor <: TeacherAssetFixtureExecutor {
    private let identity: TeacherValidationIdentity
    public let lanes = ArrayList<String>()
    public let projectionHashes = ArrayList<String>()
    public init(label!: String = "primary") {
        this.identity = sealTeacherValidationIdentity("codex", "gpt-5.6-sol",
            "claude-code-2.1.0", "sha256:${teacherStableHash("r6-runtime-${label}")}",
            "sha256:${teacherStableHash("r6-control")}",
            "sha256:${teacherStableHash("r6-prompt")}")
    }
    public func executorKind(): String { "student_completion_non_humaneval" }
    public func providerIdentityHash(): String { identity.identityHash }
    public func modelVersion(): String { identity.modelVersion }
    public func validationIdentity(): TeacherValidationIdentity { identity }
    public func execute(target: TeacherAssetValidationTarget,
        fixture: TeacherAssetFixture): (Int64, String, String) {
        lanes.add(target.lane); projectionHashes.add(target.candidateProjectionHash)
        let transcript = buildTeacherStudentValidationTranscript(fixture, target,
            fixture.expectedEvidence, "sha256:${teacherStableHash("verified-${fixture.fixtureId}")}", 0)
        (0, fixture.expectedEvidence, renderTeacherStudentValidationTranscript(transcript))
    }
}

private func s2FullFixtures(prefix: String): Array<TeacherAssetFixture> {
    [
        TeacherAssetFixture("${prefix}-unit", "unit", "non_humaneval_experiment", "Review Rune unit behavior.", "unit-passed"),
        TeacherAssetFixture("${prefix}-positive", "positive", "non_humaneval_experiment", "Review Rune positive behavior.", "positive-passed"),
        TeacherAssetFixture("${prefix}-negative", "negative", "non_humaneval_experiment", "Reject an invalid Rune boundary.", "negative-passed"),
        TeacherAssetFixture("${prefix}-boundary", "boundary", "non_humaneval_experiment", "Review 中文🙂 Rune boundary.", "boundary-passed"),
        TeacherAssetFixture("${prefix}-general-a", "generalization", "non_humaneval_experiment", "Apply Rune review to labels.", "general-a-passed"),
        TeacherAssetFixture("${prefix}-general-b", "generalization", "non_humaneval_experiment", "Apply Rune review to lists.", "general-b-passed"),
        TeacherAssetFixture("${prefix}-general-c", "generalization", "non_humaneval_experiment", "Apply Rune review to empty text.", "general-c-passed")
    ]
}

private func s2AtomBundle(hash: String, lineage: String): (String, String) {
    let source = "main() { let value: Rune = r'a'; println(value) }"
    let tests = "[{\"category\":\"positive\",\"operation\":\"contains\",\"input\":\"rune\",\"needle\":\"rune\",\"expected\":\"true\",\"source\":\"${source}\",\"dependencyProfile\":\"none\",\"expectedMode\":\"pass\"},{\"category\":\"negative\",\"operation\":\"contains\",\"input\":\"rune\",\"needle\":\"rune\",\"expected\":\"true\",\"source\":\"${source}\",\"dependencyProfile\":\"none\",\"expectedMode\":\"compile_reject\",\"expectedDiagnostic\":\"synthetic failure\"},{\"category\":\"boundary\",\"operation\":\"rune_count\",\"input\":\"😀\",\"expected\":\"1\",\"source\":\"${source}\",\"dependencyProfile\":\"none\",\"expectedMode\":\"pass\"}]"
    let bundle = "{\"atomId\":\"synthetic-rune-knowledge\",\"knowledgeFamily\":\"standard_library\",\"sourceClass\":\"official\",\"citation\":\"https://docs.cangjie-lang.cn/docs/1.0.0/lang_zh_cn/basic_programming_concepts/source_zh_cn/runes.html\",\"targetVersion\":\"cangjie-1.0.0-synthetic\",\"candidateHash\":\"${hash}\",\"knowledgeText\":\"Rune values preserve Unicode scalar boundaries.\",\"example\":\"Declare a Rune before text conversion.\",\"extractor\":{\"provider\":\"fixture\",\"model\":\"fake-scaffold-v1\",\"exitCode\":0,\"transcriptHash\":\"sha256:${String(Array<Rune>(64, repeat: r'1'))}\"},\"purificationPassed\":true,\"tests\":${tests}}"
    let reference = "{\"schemaVersion\":\"ckb-frozen-knowledge-reference-v1\",\"knowledgeCandidateHash\":\"${hash}\",\"knowledgeVersion\":\"cangjie-1.0.0-synthetic\",\"frozenCandidateManifestHash\":\"sha256:${String(Array<Rune>(64, repeat: r'2'))}\",\"knowledgeContentHash\":\"sha256:${String(Array<Rune>(64, repeat: r'3'))}\",\"assetLineage\":\"${lineage}\"}"
    (bundle, reference)
}

private func s2Base(root: String): TeacherContextBaseStateV2 {
    loadTeacherContextBaseStateV2(root, "${root}/base-context")
}

private func s2ResealTrailingHash(raw: String, marker: String): (String, String) {
    let clean = raw.trimAscii(); let runes = clean.toRuneArray()
    let suffixSize = (marker + "sha256:" + String(Array<Rune>(64, repeat: r'0')) + "\"}").toRuneArray().size
    if (runes.size <= suffixSize) { throw IllegalArgumentException("test_fixture_invalid") }
    let prefix = String(runes[..runes.size - suffixSize])
    let hash = "sha256:${teacherStableHash(prefix + "}")}"
    (prefix + marker + hash + "\"}\n", hash)
}

private func s2ReplaceRequired(raw: String, original: String, replacement: String): String {
    if (!raw.contains(original)) { throw IllegalArgumentException("test_fixture_invalid") }
    raw.replace(original, replacement)
}

private func s2CanonicalHash(fields: Array<String>): String {
    let evidence = teacherJoin(fields.map({field: String => "${field.toArray().size}:${field}"}), "")
    "sha256:${teacherStableHash(evidence)}"
}

private func s2TestJsonEscape(value: String): String {
    value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
        .replace("\r", "\\r").replace("\t", "\\t")
}

private func s2RuleBundleRow(candidate: TeacherRuleCandidate): String {
    let single = renderTeacherAgentsMarkdown([candidate])
    let headerSize = "# Student Rules\n".toRuneArray().size
    let content = String(single.toRuneArray()[headerSize..])
    renderTeacherRuleCandidateManifest(candidate).replace(
        ",\"canonicalHash\":", ",\"contentHash\":\"sha256:${teacherStableHash(content)}\"," +
            "\"canonicalHash\":").replace("}",
        ",\"content\":\"${s2TestJsonEscape(content)}\"}")
}

private func s2RulesBundle(candidates: Array<TeacherRuleCandidate>, visible: String): String {
    let rows = candidates.map({candidate: TeacherRuleCandidate => s2RuleBundleRow(candidate)})
    let raw = "{\"schemaVersion\":\"ckb-student-rules-bundle-v1\"," +
        "\"rulesVersion\":\"synthetic-rules-v1\",\"ruleCount\":${candidates.size}," +
        "\"contentBytes\":${visible.toArray().size},\"rules\":[${teacherJoin(rows, ",")}]," +
        "\"canonicalHash\":\"sha256:${String(Array<Rune>(64, repeat: r'0'))}\"}"
    s2ResealTrailingHash(raw, ",\"canonicalHash\":\"")[0]
}

private func s2BudgetRulesBase(root: String): String {
    let sourceHash = "sha256:${String(Array<Rune>(64, repeat: r'a'))}"
    let first = buildTeacherIndependentRuleCandidate("base-a", "base-a-concept", "Base A",
        String(Array<Rune>(3900, repeat: r'q')), "review", "global", 100, sourceHash,
        TeacherRuleTestBundle(executeTeacherAssetFixtureBundle(s2FullFixtures("base-a"),
            FakeTeacherAssetFixtureExecutor())))
    let seedSecond = buildTeacherIndependentRuleCandidate("base-b", "base-b-concept", "Base B",
        "b", "review", "global", 99, sourceHash,
        TeacherRuleTestBundle(executeTeacherAssetFixtureBundle(s2FullFixtures("base-b"),
            FakeTeacherAssetFixtureExecutor())))
    let seedBytes = renderTeacherAgentsMarkdown([first, seedSecond]).toArray().size
    let secondBodyBytes = Int64(7916) - seedBytes + 1
    let second = buildTeacherIndependentRuleCandidate("base-b", "base-b-concept", "Base B",
        String(Array<Rune>(secondBodyBytes, repeat: r'z')), "review", "global", 99, sourceHash,
        TeacherRuleTestBundle(executeTeacherAssetFixtureBundle(s2FullFixtures("base-b-final"),
            FakeTeacherAssetFixtureExecutor())))
    let visible = renderTeacherAgentsMarkdown([first, second])
    if (visible.toArray().size != 7916) { throw IllegalArgumentException("test_fixture_invalid") }
    s2SealBaseRoot(root, "budget-base", s2RulesBundle([first, second], visible), visible, 2,
        "independent", teacherReadUtf8File(
            "fixtures/failure_assets_e2e/base-context/student-skills.json"),
        teacherReadUtf8File("fixtures/failure_assets_e2e/base-context/student-skills.prompt.md"),
        1, "independent", "independent")
}

private func s2SealBaseRoot(root: String, caseName: String,
    rulesBundle: String, rulesVisible: String, rulesCount: Int64, rulesLineage: String,
    skillsBundle: String, skillsVisible: String, skillsCount: Int64, skillsLineage: String,
    aggregateLineage: String): String {
    let target = "${root}/${caseName}"
    teacherCopyTree("fixtures/failure_assets_e2e/base-context", target)
    let normalizedRules = if (rulesBundle.contains("\"contentBytes\":94")) {
        rulesBundle.replace("\"contentBytes\":94", "\"contentBytes\":${rulesVisible.toArray().size}")
    } else { rulesBundle }
    let normalizedSkills = if (skillsBundle.contains("\"contentBytes\":286")) {
        skillsBundle.replace("\"contentBytes\":286", "\"contentBytes\":${skillsVisible.toArray().size}")
    } else { skillsBundle }
    let sealedRules = s2ResealTrailingHash(normalizedRules, ",\"canonicalHash\":\"")
    let sealedSkills = s2ResealTrailingHash(normalizedSkills, ",\"canonicalHash\":\"")
    let rulesHash = "sha256:${teacherStableHash(rulesVisible)}"
    let skillsHash = "sha256:${teacherStableHash(skillsVisible)}"
    let knowledgeHash = "sha256:39c400fb1e29b16784f5305012430e3cdcc35e7d4b2c6aceb37b4e6892d29ece"
    let sourceHash = "sha256:3333333333333333333333333333333333333333333333333333333333333333"
    let protectedHash = "sha256:4444444444444444444444444444444444444444444444444444444444444444"
    let combinationValues = [rulesHash, skillsHash, knowledgeHash, sourceHash, protectedHash]
    let combinationEvidence = teacherJoin(combinationValues.map(
        {value: String => "${value.toArray().size}:${value}"}), "")
    let combinationHash = "sha256:${teacherStableHash(combinationEvidence)}"
    let audit = "{\"schemaVersion\":\"ckb-student-context-combination-audit-v1\"," +
        "\"sourceClosureHash\":\"${sourceHash}\",\"protectedClosureHash\":\"${protectedHash}\"," +
        "\"combinationAuditHash\":\"${combinationHash}\",\"passed\":true}\n"
    var manifest = teacherReadUtf8File("${target}/student-context-manifest.json")
    manifest = s2ReplaceRequired(manifest,
        "\"rulesHash\":\"sha256:f973c7709689b1a6a9490e07ad84c8349b2388f575560dc3bed646f9cf878185\"",
        "\"rulesHash\":\"${rulesHash}\"")
    manifest = s2ReplaceRequired(manifest,
        "\"rulesBundleHash\":\"sha256:ace4b0ba120c254d6046570fc0f7be047a40367c982649997f95e7811243a1f0\"",
        "\"rulesBundleHash\":\"${sealedRules[1]}\"")
    manifest = s2ReplaceRequired(manifest, "\"rulesCount\":1", "\"rulesCount\":${rulesCount}")
    manifest = s2ReplaceRequired(manifest, "\"rulesContentBytes\":94",
        "\"rulesContentBytes\":${rulesVisible.toArray().size}")
    manifest = s2ReplaceRequired(manifest, "\"rulesAssetLineage\":\"independent\"",
        "\"rulesAssetLineage\":\"${rulesLineage}\"")
    manifest = s2ReplaceRequired(manifest,
        "\"skillBundleHash\":\"sha256:a8ced175f42dec610b290ce0df958d2e2169b1e6d4cdabb8d8ab2266395067f1\"",
        "\"skillBundleHash\":\"${sealedSkills[1]}\"")
    manifest = s2ReplaceRequired(manifest,
        "\"skillProjectionHash\":\"sha256:fc678ff9d5360559bb4455838eafaf91544a9ad42e747e6b8c453ebe7c335f14\"",
        "\"skillProjectionHash\":\"${skillsHash}\"")
    manifest = s2ReplaceRequired(manifest, "\"skillContentBytes\":286",
        "\"skillContentBytes\":${skillsVisible.toArray().size}")
    manifest = s2ReplaceRequired(manifest, "\"skillCount\":1", "\"skillCount\":${skillsCount}")
    manifest = s2ReplaceRequired(manifest, "\"skillAssetLineage\":\"independent\"",
        "\"skillAssetLineage\":\"${skillsLineage}\"")
    manifest = s2ReplaceRequired(manifest, "\"aggregateAssetLineage\":\"independent\"",
        "\"aggregateAssetLineage\":\"${aggregateLineage}\"")
    manifest = s2ReplaceRequired(manifest,
        "\"combinationAuditHash\":\"sha256:73661941f207eff70f655dfca65602ede84213e59c1c575584125b6a3377ff47\"",
        "\"combinationAuditHash\":\"${combinationHash}\"")
    let sealedManifest = s2ResealTrailingHash(manifest, ",\"compositeHash\":\"")[0]
    _ = teacherAtomicWrite("${target}/student-agents-rules.json", sealedRules[0])
    _ = teacherAtomicWrite("${target}/AGENTS.md", rulesVisible)
    _ = teacherAtomicWrite("${target}/student-skills.json", sealedSkills[0])
    _ = teacherAtomicWrite("${target}/student-skills.prompt.md", skillsVisible)
    _ = teacherAtomicWrite("${target}/combination-audit.json", audit)
    _ = teacherAtomicWrite("${target}/student-context-manifest.json", sealedManifest)
    target
}

private func s2CollectArtifactFiles(current: Path, relative: String,
    out: ArrayList<TeacherArtifactFile>): Unit {
    for (entry in Directory.readFrom(current)) {
        let child = if (relative.isEmpty()) { entry.name } else { "${relative}/${entry.name}" }
        if (entry.isDirectory()) { s2CollectArtifactFiles(entry.path, child, out) }
        else { out.add(TeacherArtifactFile(child, teacherReadUtf8File(entry.path.toString()))) }
    }
}

private func s2ArtifactFiles(root: String, lane: String): Array<TeacherArtifactFile> {
    let out = ArrayList<TeacherArtifactFile>()
    s2CollectArtifactFiles(Path("${root}/${lane}"), "", out)
    out.toArray()
}

private func s2ResealGoldenCandidateOuter(root: String, skillCandidateHash: String,
    rulesProjectionHash!: String = "sha256:0ce1be55d3152a921d3c5c5a18653476bd5b99806777e24748af3994a0f037ac",
    rulesCount!: Int64 = 1): Unit {
    let rules = s2ArtifactFiles(root, "rules")
    let skills = s2ArtifactFiles(root, "skills")
    let knowledge = s2ArtifactFiles(root, "knowledge")
    let audit = s2ArtifactFiles(root, "audit")
    let rulesTreeHash = teacherContextLaneTreeHashV2(rules)
    let skillsTreeHash = teacherContextLaneTreeHashV2(skills)
    var skillProjection = ""; var operationBound = false
    for (file in skills) {
        if (file.path.endsWith("/SKILL.md")) { skillProjection += file.content }
        if (file.path.endsWith("/operation.json") &&
            file.content.contains("\"newHash\":\"${skillCandidateHash}\"")) { operationBound = true }
    }
    if (skillProjection.isEmpty() || !operationBound) {
        throw IllegalArgumentException("test_fixture_invalid")
    }
    let skillsProjectionHash = "sha256:${teacherStableHash(skillProjection)}"
    let inventoryHash = teacherContextAssetInventoryHashV2(rules, skills, knowledge, audit: audit)
    let combinationHash = s2CanonicalHash([
        rulesProjectionHash,
        skillsProjectionHash,
        "sha256:39c400fb1e29b16784f5305012430e3cdcc35e7d4b2c6aceb37b4e6892d29ece",
        "sha256:e319c582529ba1fdb48aa374974461af57a01b970b337e58304064987067d4b8",
        "sha256:d30f0da5fb1ac0d6f92588b3fcf71f5d89236721897caa7de8042880836659b9"
    ])
    let manifestPath = "${root}/candidate-set-manifest.json"
    var manifest = teacherReadUtf8File(manifestPath)
    manifest = s2ReplaceRequired(manifest,
        "\"rulesHash\":\"sha256:0ce1be55d3152a921d3c5c5a18653476bd5b99806777e24748af3994a0f037ac\"",
        "\"rulesHash\":\"${rulesProjectionHash}\"")
    manifest = s2ReplaceRequired(manifest,
        "\"rulesTreeHash\":\"sha256:7d96e7e4b1690136b4b1eca0c706ded2284090eef9903bf3a5b826dfa4c473d3\"",
        "\"rulesTreeHash\":\"${rulesTreeHash}\"")
    manifest = s2ReplaceRequired(manifest, "\"rulesCount\":1", "\"rulesCount\":${rulesCount}")
    manifest = s2ReplaceRequired(manifest,
        "\"skillsHash\":\"sha256:e4774bac98335a2912fb43c34cafdb00cb06bcabde767a523d5a46e184a0f9f0\"",
        "\"skillsHash\":\"${skillsProjectionHash}\"")
    manifest = s2ReplaceRequired(manifest,
        "\"skillsTreeHash\":\"sha256:96fcc10d477fb62ab7e733dc6359d5417672a434b358d45940e2a78978588f05\"",
        "\"skillsTreeHash\":\"${skillsTreeHash}\"")
    manifest = s2ReplaceRequired(manifest,
        "\"assetInventoryHash\":\"sha256:316e17b5af69196717ae9590948db3a0287fae6b465266b4df539a2394339ade\"",
        "\"assetInventoryHash\":\"${inventoryHash}\"")
    manifest = s2ReplaceRequired(manifest,
        "\"combinationAuditHash\":\"sha256:938968cf3e9277f220ec4578aa9b4e6862128b5ebfe10eeeef3e404bd24e0757\"",
        "\"combinationAuditHash\":\"${combinationHash}\"")
    _ = teacherAtomicWrite(manifestPath,
        s2ResealTrailingHash(manifest, ",\"candidateSetHash\":\"")[0])
}

@Test
public class TeacherFailureAssetOrchestratorTest {
    // TRB-POS: the proposal stage resolves both replace lanes from the typed base state,
    // retains all persisted metadata, and only appends to the old body/procedure.
    @TestCase public func trbReplaceProposalPipelineUsesTypedRuleAndSkillBaselines(): Unit {
        let root = "/tmp/teacher-trb-pipeline-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            teacherCopyTree("fixtures/failure_assets_e2e/base-context", "${root}/base-context")
            let base = s2Base(root)
            let rule = base.rulesAssets[0]
            let ruleGenerator = S2ReplaceBaselineGenerator()
            let ruleClassification = s2InternalClassification(
                "rules_gap", false, false, true, "missing_global_invariant")
            let ruleProposals = generateTeacherFailureAssetProposals(
                reconcileTeacherFailureAssetClassifications(ruleClassification, ruleClassification), "safe rule gap",
                ruleGenerator, base: Some<TeacherContextBaseStateV2>(base),
                ruleId: rule.assetId, ruleConceptId: rule.conceptId,
                ruleOperation: "replace", ruleExpectedOldHash: rule.hash)
            @Expect(ruleProposals.size, 1)
            @Expect(ruleProposals[0].title, rule.title)
            @Expect(ruleProposals[0].content.startsWith(rule.baselineContent + "\n\n"), true)
            @Expect(ruleProposals[0].trigger, rule.trigger)
            @Expect(ruleProposals[0].scope, rule.scope)
            @Expect(ruleProposals[0].priority, rule.priority)
            @Expect(ruleGenerator.requests[0].operation, "replace")

            let skill = base.skillsAssets[0]
            let skillGenerator = S2ReplaceBaselineGenerator()
            let skillClassification = s2InternalClassification(
                "procedure_gap", false, true, false, "missing_reusable_procedure")
            let skillProposals = generateTeacherFailureAssetProposals(
                reconcileTeacherFailureAssetClassifications(skillClassification, skillClassification), "safe skill gap",
                skillGenerator, base: Some<TeacherContextBaseStateV2>(base),
                skillId: skill.assetId, skillOperation: "replace", skillExpectedOldHash: skill.hash)
            @Expect(skillProposals.size, 1)
            @Expect(skillProposals[0].title, skill.title)
            @Expect(skillProposals[0].content.startsWith(skill.baselineContent + "\n\n"), true)
            @Expect(skillProposals[0].scope, skill.applicability)
            let skillBaseline = match (skillGenerator.requests[0].baseline) {
                case Some(value) => value
                case None => throw IllegalArgumentException("test_fixture_invalid")
            }
            @Expect(skillBaseline.version, "1.0.0")
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    // TRB-POS/TRB-NEG: real build/export/reparse paths preserve both replace lanes,
    // while stale identity, concept drift, and body deletion stop before fixture execution.
    @TestCase public func trbRealBuildReplacesRuleAndSkillWithoutLosingBaseline(): Unit {
        let root = "/tmp/teacher-trb-real-build-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/exports"), recursive: true)
            teacherCopyTree("fixtures/failure_assets_e2e/base-context", "${root}/base-context")
            let failure = parseTeacherCompletionFailureInput(teacherReadUtf8File(
                "fixtures/completion_failure_assets/completion-failure-v1-utf8.json").trimAscii())
            let source = buildTeacherContextSourceManifest("completion_failures",
                ["sha256:${failure.evidenceHash}"])
            Directory.create(Path("${root}/source/sources"), recursive: true)
            Directory.create(Path("${root}/protected"), recursive: true)
            _ = teacherAtomicWrite("${root}/source/source-manifest.json",
                renderTeacherContextSourceManifest(source) + "\n")
            _ = teacherAtomicWrite("${root}/source/sources/completion-failure.json",
                renderTeacherCompletionFailureInput(failure) + "\n")
            _ = teacherAtomicWrite("${root}/protected/completion-failure.json",
                renderTeacherCompletionFailureInput(failure) + "\n")
            let closure = loadTeacherContextSourceClosure(root, "${root}/source", "${root}/protected")
            let base = s2Base(root)
            let atom = s2AtomBundle("sha256:${String(Array<Rune>(64, repeat: r'4'))}",
                "humaneval_164_derived")
            let unusedKnowledge = TeacherFailureKnowledgeRequest("unused", "unused", atom[0], atom[1],
                "${root}/unused", closure.protectedArtifacts)

            let ruleBase = base.rulesAssets[0]
            let ruleClassification = s2InternalClassification(
                "rules_gap", false, false, true, "missing_global_invariant")
            let ruleExecutor = S2CountingFixtureExecutor()
            let ruleBuilt = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                ruleClassification, ruleClassification, "append rule guidance",
                S2ReplaceBaselineGenerator(), s2FullFixtures("trb-rule"),
                s2FullFixtures("unused-skill"), ruleExecutor, unusedKnowledge,
                ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), closure, base,
                "trb-rule-replace", ruleBase.assetId, ruleBase.conceptId, "unused-skill",
                "replace", ruleBase.hash, "add", "", root, "${root}/exports"))
            let ruleCandidate = match (ruleBuilt.candidateSetV2) {
                case Some(value) => value
                case None => throw IllegalArgumentException("test_fixture_invalid")
            }
            @Expect(ruleExecutor.calls, Int64(7))
            @Expect(ruleCandidate.rules.count, base.rulesCount)
            @Expect(ruleCandidate.rules.visibleContent.contains(
                ruleBase.baselineContent + "\n\n追加新约束🙂"), true)
            let reparsedRule = parseTeacherContextCandidateSetDirectoryV2(root,
                "${root}/exports/trb-rule-replace", baseContextRoot: "${root}/base-context")
            @Expect(reparsedRule.candidateSetHash, ruleCandidate.candidateSetHash)
            let ruleManifest = JsonValue.fromStr(teacherReadUtf8File("${root}/exports/trb-rule-replace/" +
                "rules/${ruleBase.assetId}/candidate-manifest.json").trimAscii()).asObject()
            @Expect(ruleManifest.get("title").getOrThrow().asString().getValue(), ruleBase.title)
            @Expect(ruleManifest.get("conceptId").getOrThrow().asString().getValue(), ruleBase.conceptId)
            @Expect(ruleManifest.get("body").getOrThrow().asString().getValue(),
                ruleBase.baselineContent + "\n\n追加新约束🙂")
            @Expect(ruleManifest.get("trigger").getOrThrow().asString().getValue(), ruleBase.trigger)
            @Expect(ruleManifest.get("scope").getOrThrow().asString().getValue(), ruleBase.scope)
            let ruleOperation = teacherReadUtf8File("${root}/exports/trb-rule-replace/rules/" +
                "${ruleBase.assetId}/operation.json")
            @Expect(ruleOperation.contains("\"operation\":\"replace\""), true)
            @Expect(ruleOperation.contains("\"expectedOldHash\":\"${ruleBase.hash}\""), true)

            let skillBase = base.skillsAssets[0]
            let skillClassification = s2InternalClassification(
                "procedure_gap", false, true, false, "missing_reusable_procedure")
            let skillExecutor = S2CountingFixtureExecutor()
            let skillBuilt = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                skillClassification, skillClassification, "append skill guidance",
                S2ReplaceBaselineGenerator(), s2FullFixtures("unused-rule"),
                s2FullFixtures("trb-skill"), skillExecutor, unusedKnowledge,
                ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), closure, base,
                "trb-skill-replace", "unused-rule", "unused-concept", skillBase.assetId,
                "add", "", "replace", skillBase.hash, root, "${root}/exports"))
            let skillCandidate = match (skillBuilt.candidateSetV2) {
                case Some(value) => value
                case None => throw IllegalArgumentException("test_fixture_invalid")
            }
            @Expect(skillExecutor.calls, Int64(7))
            @Expect(skillCandidate.skills.count, base.skillsCount)
            @Expect(skillCandidate.skills.visibleContent.contains(
                skillBase.baselineContent + "\n\n追加新约束🙂"), true)
            let reparsedSkill = parseTeacherContextCandidateSetDirectoryV2(root,
                "${root}/exports/trb-skill-replace", baseContextRoot: "${root}/base-context")
            @Expect(reparsedSkill.candidateSetHash, skillCandidate.candidateSetHash)
            let skillManifest = JsonValue.fromStr(teacherReadUtf8File("${root}/exports/trb-skill-replace/" +
                "skills/${skillBase.assetId}/candidate-manifest.json").trimAscii()).asObject()
            @Expect(skillManifest.get("title").getOrThrow().asString().getValue(), skillBase.title)
            @Expect(skillManifest.get("version").getOrThrow().asString().getValue(), skillBase.version)
            @Expect(skillManifest.get("procedure").getOrThrow().asString().getValue(),
                skillBase.baselineContent + "\n\n追加新约束🙂")
            @Expect(skillManifest.get("applicability").getOrThrow().asString().getValue(),
                skillBase.applicability)
            let skillOperation = teacherReadUtf8File("${root}/exports/trb-skill-replace/skills/" +
                "${skillBase.assetId}/operation.json")
            @Expect(skillOperation.contains("\"operation\":\"replace\""), true)
            @Expect(skillOperation.contains("\"expectedOldHash\":\"${skillBase.hash}\""), true)

            let wrongConceptGenerator = S2CountingGenerator()
            let wrongConceptExecutor = S2CountingFixtureExecutor()
            var wrongConceptDiagnostic = ""
            try { _ = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                ruleClassification, ruleClassification, "blocked replace", wrongConceptGenerator,
                s2FullFixtures("blocked-wrong-concept"), s2FullFixtures("unused-wrong-concept"),
                wrongConceptExecutor, unusedKnowledge,
                ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), closure, base,
                "trb-wrong-concept", ruleBase.assetId, "drift-concept", "unused-skill",
                "replace", ruleBase.hash, "add", "", root, "${root}/exports")) }
            catch (e: Exception) { wrongConceptDiagnostic = e.message }
            @Expect(wrongConceptDiagnostic, "candidate_replace_baseline_invalid")
            @Expect(wrongConceptGenerator.calls, Int64(0))
            @Expect(wrongConceptExecutor.calls, Int64(0))
            @Expect(exists(Path("${root}/exports/trb-wrong-concept")), false)

            let staleHashGenerator = S2CountingGenerator()
            let staleHashExecutor = S2CountingFixtureExecutor()
            var staleHashDiagnostic = ""
            try { _ = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                ruleClassification, ruleClassification, "blocked replace", staleHashGenerator,
                s2FullFixtures("blocked-stale-hash"), s2FullFixtures("unused-stale-hash"),
                staleHashExecutor, unusedKnowledge,
                ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), closure, base,
                "trb-stale-hash", ruleBase.assetId, ruleBase.conceptId, "unused-skill",
                "replace", "sha256:${String(Array<Rune>(64, repeat: r'f'))}",
                "add", "", root, "${root}/exports")) }
            catch (e: Exception) { staleHashDiagnostic = e.message }
            @Expect(staleHashDiagnostic, "candidate_replace_hash_mismatch")
            @Expect(staleHashGenerator.calls, Int64(0))
            @Expect(staleHashExecutor.calls, Int64(0))
            @Expect(exists(Path("${root}/exports/trb-stale-hash")), false)

            let deletedBodyExecutor = S2CountingFixtureExecutor()
            var deletedBodyDiagnostic = ""
            try { _ = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                ruleClassification, ruleClassification, "blocked replace", S2Generator(),
                s2FullFixtures("blocked-deleted-body"), s2FullFixtures("unused-deleted-body"),
                deletedBodyExecutor, unusedKnowledge,
                ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), closure, base,
                "trb-deleted-body", ruleBase.assetId, ruleBase.conceptId, "unused-skill",
                "replace", ruleBase.hash, "add", "", root, "${root}/exports")) }
            catch (e: Exception) { deletedBodyDiagnostic = e.message }
            @Expect(deletedBodyDiagnostic, "candidate_replace_preservation_invalid")
            @Expect(deletedBodyExecutor.calls, Int64(0))
            @Expect(exists(Path("${root}/exports/trb-deleted-body")), false)
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    // S2-UT-01: typed failure input is canonical and deterministic; it has no caller hash/pass fields.
    @TestCase public func failureKnowledgeBridgeParsesAndRendersDeterministically(): Unit {
        let value=s2FailureKnowledgeInput()
        let first=renderTeacherFailureKnowledgeAtomInput(value)
        let second=renderTeacherFailureKnowledgeAtomInput(
            parseTeacherFailureKnowledgeAtomInputBytes(first.toArray()))
        @Expect(first,second)
        @Expect(first.contains("candidateHash"),false)
        @Expect(first.contains("passed"),false)
        @Expect(first.contains("ckb-benchmark-gap-v1"),false)
    }

    // S2-BND-01: Unicode is preserved, byte ceilings are exact, and invalid UTF-8 fails closed.
    @TestCase public func failureKnowledgeBridgePreservesUnicodeAndRejectsEncodingOrBudgetDrift(): Unit {
        let rendered=renderTeacherFailureKnowledgeAtomInput(s2FailureKnowledgeInput())
        @Expect(parseTeacherFailureKnowledgeAtomInput(rendered).explanation.contains("中文😀"),true)
        var encoding=""
        try { _=parseTeacherFailureKnowledgeAtomInputBytes([UInt8(0xff),UInt8(0xfe)]) }
        catch (e: Exception) { encoding=e.message }
        @Expect(encoding,"invalid_response_encoding")
        let maximum=TeacherFailureKnowledgeAtomInput("standard_library","arraylist-size-property",
            String(Array<Rune>(8192,repeat:r'x')),"Read values.size.",
            s2FailureKnowledgeInput().citation,"cangjie-1.0.0","g-arraylist-size-property",
            s2FailureKnowledgeInput().positiveSource,s2FailureKnowledgeInput().negativeSource,
            s2FailureKnowledgeInput().boundarySource,s2FailureKnowledgeInput().negativeDiagnostic,
            "none","none","none")
        @Expect(renderTeacherFailureKnowledgeAtomInput(maximum).isEmpty(),false)
        let oversized=TeacherFailureKnowledgeAtomInput("standard_library","arraylist-size-property",
            String(Array<Rune>(8193,repeat:r'x')),"Read values.size.",
            s2FailureKnowledgeInput().citation,"cangjie-1.0.0","g-arraylist-size-property",
            s2FailureKnowledgeInput().positiveSource,
            s2FailureKnowledgeInput().negativeSource,s2FailureKnowledgeInput().boundarySource,
            s2FailureKnowledgeInput().negativeDiagnostic,"none","none","none")
        var budget=""
        try { _=renderTeacherFailureKnowledgeAtomInput(oversized) }
        catch (e: Exception) { budget=e.message }
        @Expect(budget,"failure_knowledge_input_invalid")
    }

    // S2-POS-01: failure/classification mapping reaches the established three-category executor
    // and produces deterministic execution-bound candidate plus CKB export shapes.
    @TestCase public func failureKnowledgeBridgeExecutesAndExportsCanonicalCandidate(): Unit {
        let failure=parseTeacherCompletionFailureInput(teacherReadUtf8File(
            "fixtures/completion_failure_assets/completion-failure-v1-utf8.json").trimAscii())
        let executor=S2FailureKnowledgeBridgeExecutor()
        let root="/tmp/teacher-failure-knowledge-positive-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/workspace"),recursive:true)
            let first=buildTeacherKnowledgeCandidateFromFailureAsset(failure,
                s2FailureKnowledgeSharedClassification(),s2FailureKnowledgeInput(),
                "The public compiler contract names '.size' as a collection property.",
                "${root}/workspace",executor:executor)
            @Expect(first.ok,true);@Expect(first.diagnostic,"ok");@Expect(executor.calls,Int64(8))
            @Expect(first.atomBundle.contains("\"execution\":{\"total\":3,\"passed\":3"),true)
            let bundleObject=JsonValue.fromStr(first.atomBundle).asObject()
            let tests=bundleObject.get("tests").getOrThrow().toString()
            let expectedAtomHash="sha256:${teacherStableHash(s2CandidatePart(bundleObject.get("atomId").getOrThrow().asString().getValue())+s2CandidatePart(bundleObject.get("sourceClass").getOrThrow().asString().getValue().toAsciiLower())+s2CandidatePart(bundleObject.get("citation").getOrThrow().asString().getValue().toAsciiLower())+s2CandidatePart(bundleObject.get("targetVersion").getOrThrow().asString().getValue())+s2CandidatePart(bundleObject.get("knowledgeText").getOrThrow().asString().getValue())+s2CandidatePart("true")+s2CandidatePart(tests))}"
            @Expect(bundleObject.get("candidateHash").getOrThrow().asString().getValue(),expectedAtomHash)
            @Expect(first.ckbJsonl.contains("\"schemaVersion\":\"ckb-benchmark-gap-v1\""),true)
            @Expect(first.ckbJsonl.contains("\"failureTaxonomy\":\"knowledge_gap\""),true)
            @Expect(first.ckbJsonl.contains("\"knowledgeGapConfirmations\":2"),true)
            @Expect(first.ckbJsonl.contains("\"interfaceId\":\"KI-04\""),true)
            @Expect(first.ckbJsonl.contains("\"contentFamily\":\"KC-01\""),true)
            @Expect(first.ckbJsonl.contains("\"updateMechanism\":\"KU-11\""),true)
            @Expect(first.candidate.contains("CJ-HUMANEVAL-"),false)
            @Expect(canonicalizeTeacherCkbKnowledgeAtomBundle(first.atomBundle.toArray())[1],"ok")
            _=exportTeacherFailureKnowledgeCandidate(first,root,"${root}/knowledge-export")
            @Expect(teacherReadUtf8File("${root}/knowledge-export/atom-tests.jsonl").trimAscii(),
                first.atomBundle)
            @Expect(teacherReadUtf8File("${root}/knowledge-export/candidate-knowledge/ckb-benchmark-gap.jsonl").trimAscii(),
                first.ckbJsonl)
        } finally { try { remove(Path(root),recursive:true) } catch (_: Exception) {} }
    }

    // S2-POS-01/S2-NEG-01 CLI: the production command owns path resolution, execution and
    // atomic publication; symlinked inputs and binding drift leave no candidate directory.
    @TestCase public func failureKnowledgeBridgeCliPublishesOnlyAfterBoundExecution(): Unit {
        let failure=parseTeacherCompletionFailureInput(teacherReadUtf8File(
            "fixtures/completion_failure_assets/completion-failure-v1-utf8.json").trimAscii())
        let root="/tmp/teacher-failure-knowledge-cli-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/source/sources"),recursive:true)
            Directory.create(Path("${root}/protected"),recursive:true)
            Directory.create(Path("${root}/adapter-workspace"),recursive:true)
            _=teacherAtomicWrite("${root}/failure.json",renderTeacherCompletionFailureInput(failure)+"\n")
            let internal=s2InternalClassification("knowledge_gap",true,false,false,"missing_versioned_fact")
            _=teacherAtomicWrite("${root}/classification-a.json",
                renderTeacherFailureAssetClassifierResponse(internal)+"\n")
            _=teacherAtomicWrite("${root}/classification-b.json",
                renderTeacherFailureAssetClassifierResponse(internal)+"\n")
            _=teacherAtomicWrite("${root}/knowledge-input.json",
                renderTeacherFailureKnowledgeAtomInput(s2FailureKnowledgeInput())+"\n")
            _=teacherAtomicWrite("${root}/authority.txt",
                "The public compiler contract names '.size' as a collection property.\n")
            let source=buildTeacherContextSourceManifest("completion_failures",
                ["sha256:${failure.evidenceHash}"])
            _=teacherAtomicWrite("${root}/source/source-manifest.json",
                renderTeacherContextSourceManifest(source)+"\n")
            _=teacherAtomicWrite("${root}/source/sources/failure.json",
                renderTeacherCompletionFailureInput(failure)+"\n")
            _=teacherAtomicWrite("${root}/protected/failure.json",
                renderTeacherCompletionFailureInput(failure)+"\n")
            let options=TeacherCliOptions();options.command="failure-knowledge-build"
            options.allowedRoot=root;options.failurePath="${root}/failure.json"
            options.classificationAOutput="${root}/classification-a.json"
            options.classificationBOutput="${root}/classification-b.json"
            options.expectedHash=failure.evidenceHash;options.authority="${root}/authority.txt"
            options.knowledgeInput="${root}/knowledge-input.json";options.sourceRoot="${root}/source"
            options.protectedRoot="${root}/protected";options.adapterWorkspace="${root}/adapter-workspace"
            options.outputRoot="${root}/cli-output";options.runId=failure.runId
            let executor=S2FailureKnowledgeBridgeExecutor()
            @Expect(runTeacherFailureKnowledgeBuild(options,atomExecutor:executor),Int64(0))
            @Expect(executor.calls,Int64(8));@Expect(exists(Path("${root}/cli-output/bridge-manifest.json")),true)
            let drift=TeacherCliOptions();drift.command="failure-knowledge-build"
            drift.allowedRoot=root;drift.failurePath=options.failurePath
            drift.classificationAOutput=options.classificationAOutput
            drift.classificationBOutput=options.classificationBOutput
            drift.expectedHash=String(Array<Rune>(64,repeat:r'0'));drift.authority=options.authority
            drift.knowledgeInput=options.knowledgeInput;drift.sourceRoot=options.sourceRoot
            drift.protectedRoot=options.protectedRoot;drift.adapterWorkspace=options.adapterWorkspace
            drift.outputRoot="${root}/drift-output";drift.runId=failure.runId
            var driftDiagnostic=""
            try { _=runTeacherFailureKnowledgeBuild(drift,atomExecutor:S2FailureKnowledgeBridgeExecutor()) }
            catch (e: Exception) { driftDiagnostic=e.message }
            @Expect(driftDiagnostic,"failure_classification_binding_mismatch")
            @Expect(exists(Path("${root}/drift-output")),false)
            let disagreement=s2InternalClassification("rules_gap",false,false,true,"missing_global_invariant")
            _=teacherAtomicWrite("${root}/classification-disagreement.json",
                renderTeacherFailureAssetClassifierResponse(disagreement)+"\n")
            let disagreed=TeacherCliOptions();disagreed.command="failure-knowledge-build"
            disagreed.allowedRoot=root;disagreed.failurePath=options.failurePath
            disagreed.classificationAOutput=options.classificationAOutput
            disagreed.classificationBOutput="${root}/classification-disagreement.json"
            disagreed.expectedHash=failure.evidenceHash;disagreed.authority=options.authority
            disagreed.knowledgeInput=options.knowledgeInput;disagreed.sourceRoot=options.sourceRoot
            disagreed.protectedRoot=options.protectedRoot;disagreed.adapterWorkspace=options.adapterWorkspace
            disagreed.outputRoot="${root}/disagreement-output";disagreed.runId=failure.runId
            var disagreementDiagnostic=""
            try { _=runTeacherFailureKnowledgeBuild(disagreed,atomExecutor:S2FailureKnowledgeBridgeExecutor()) }
            catch (e: Exception) { disagreementDiagnostic=e.message }
            @Expect(disagreementDiagnostic,"classification_requires_review")
            @Expect(exists(Path("${root}/disagreement-output")),false)
            File.writeTo(Path("${root}/classification-invalid-utf8.json"),[UInt8(0xff),UInt8(0xfe)])
            let invalidUtf8=TeacherCliOptions();invalidUtf8.command="failure-knowledge-build"
            invalidUtf8.allowedRoot=root;invalidUtf8.failurePath=options.failurePath
            invalidUtf8.classificationAOutput="${root}/classification-invalid-utf8.json"
            invalidUtf8.classificationBOutput=options.classificationBOutput
            invalidUtf8.expectedHash=failure.evidenceHash;invalidUtf8.authority=options.authority
            invalidUtf8.knowledgeInput=options.knowledgeInput;invalidUtf8.sourceRoot=options.sourceRoot
            invalidUtf8.protectedRoot=options.protectedRoot;invalidUtf8.adapterWorkspace=options.adapterWorkspace
            invalidUtf8.outputRoot="${root}/utf8-output";invalidUtf8.runId=failure.runId
            var utf8Diagnostic=""
            try { _=runTeacherFailureKnowledgeBuild(invalidUtf8,atomExecutor:S2FailureKnowledgeBridgeExecutor()) }
            catch (e: Exception) { utf8Diagnostic=e.message }
            @Expect(utf8Diagnostic,"invalid_response_encoding")
            @Expect(exists(Path("${root}/utf8-output")),false)
            SymbolicLink.create(Path("${root}/classification-a-link.json"),
                to:Path("${root}/classification-a.json"))
            let symlinked=TeacherCliOptions();symlinked.command="failure-knowledge-build"
            symlinked.allowedRoot=root;symlinked.failurePath=options.failurePath
            symlinked.classificationAOutput="${root}/classification-a-link.json"
            symlinked.classificationBOutput=options.classificationBOutput
            symlinked.expectedHash=failure.evidenceHash
            symlinked.authority=options.authority;symlinked.knowledgeInput=options.knowledgeInput
            symlinked.sourceRoot=options.sourceRoot;symlinked.protectedRoot=options.protectedRoot
            symlinked.adapterWorkspace=options.adapterWorkspace;symlinked.outputRoot="${root}/symlink-output"
            symlinked.runId=failure.runId
            var symlinkDiagnostic=""
            try { _=runTeacherFailureKnowledgeBuild(symlinked,atomExecutor:S2FailureKnowledgeBridgeExecutor()) }
            catch (e: Exception) { symlinkDiagnostic=e.message }
            @Expect(symlinkDiagnostic,"artifact_input_invalid")
            @Expect(exists(Path("${root}/symlink-output")),false)
        } finally { try { remove(Path(root),recursive:true) } catch (_: Exception) {} }
    }

    // S2-NEG-01: binding, eligibility, protected content and executor-result drift all publish nothing.
    @TestCase public func failureKnowledgeBridgeRejectsMismatchesAndPublishesNothing(): Unit {
        let failure=parseTeacherCompletionFailureInput(teacherReadUtf8File(
            "fixtures/completion_failure_assets/completion-failure-v1-utf8.json").trimAscii())
        let root="/tmp/teacher-failure-knowledge-negative-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/workspace"),recursive:true)
            let mismatched=sealTeacherFailureAssetClassification(TeacherFailureAssetClassification(
                "ckb-completion-failure-classification-v2",String(Array<Rune>(64,repeat:r'a')),
                "knowledge_gap",true,false,false,"missing_versioned_fact",""))
            let mismatch=buildTeacherKnowledgeCandidateFromFailureAsset(failure,mismatched,
                s2FailureKnowledgeInput(),"The public contract names '.size'.","${root}/workspace")
            @Expect(mismatch.ok,false);@Expect(mismatch.diagnostic,"failure_knowledge_adapter_invalid")
            let ineligible=sealTeacherFailureAssetClassification(TeacherFailureAssetClassification(
                "ckb-completion-failure-classification-v2",failure.evidenceHash,"none",false,false,false,
                "no_reusable_gap",""))
            @Expect(buildTeacherKnowledgeCandidateFromFailureAsset(failure,ineligible,
                s2FailureKnowledgeInput(),"The public contract names '.size'.","${root}/workspace").ok,false)
            for (marker in ["hidden_test output","CJ-HUMANEVAL-007","reference solution"]) {
                let protectedRaw=renderTeacherFailureKnowledgeAtomInput(s2FailureKnowledgeInput()).replace(
                    "arraylist-size-property",marker)
                var protectedDiagnostic=""
                try { _=parseTeacherFailureKnowledgeAtomInput(protectedRaw) }
                catch (e: Exception) { protectedDiagnostic=e.message }
                @Expect(protectedDiagnostic,"failure_knowledge_input_invalid")
            }
            let classification=s2FailureKnowledgeSharedClassification()
            var classificationDrift=""
            try { _=parseTeacherFailureAssetClassification(
                renderTeacherFailureAssetClassification(classification).replace(
                    classification.classificationEvidenceHash,String(Array<Rune>(64,repeat:r'0')))) }
            catch (e: Exception) { classificationDrift=e.message }
            @Expect(classificationDrift,"classification_evidence_hash_mismatch")
            var malformed=""
            try { _=parseTeacherFailureKnowledgeAtomInput("{bad") }
            catch (e: Exception) { malformed=e.message }
            @Expect(malformed,"malformed_json")
            let driftExecutor=S2FailureKnowledgeBridgeExecutor();driftExecutor.acceptNegative=true
            let drift=buildTeacherKnowledgeCandidateFromFailureAsset(failure,
                s2FailureKnowledgeSharedClassification(),s2FailureKnowledgeInput(),
                "The public contract names '.size'.","${root}/workspace-drift",executor:driftExecutor)
            @Expect(drift.ok,false);@Expect(drift.diagnostic,"atom_test_failed")
            @Expect(exists(Path("${root}/knowledge-export")),false)
            let valid=buildTeacherKnowledgeCandidateFromFailureAsset(failure,
                s2FailureKnowledgeSharedClassification(),s2FailureKnowledgeInput(),
                "The public contract names '.size'.","${root}/workspace-valid",
                executor:S2FailureKnowledgeBridgeExecutor())
            valid.atomBundle=valid.atomBundle+" "
            var hashDrift=""
            try { _=exportTeacherFailureKnowledgeCandidate(valid,root,"${root}/hash-drift-output") }
            catch (e: Exception) { hashDrift=e.message }
            @Expect(hashDrift,"failure_knowledge_export_invalid")
            @Expect(exists(Path("${root}/hash-drift-output")),false)
            let outside=TeacherFailureKnowledgeCandidateResult()
            var exportDiagnostic=""
            try { _=exportTeacherFailureKnowledgeCandidate(outside,root,"${root}/knowledge-export") }
            catch (e: Exception) { exportDiagnostic=e.message }
            @Expect(exportDiagnostic,"failure_knowledge_export_invalid")
            @Expect(exists(Path("${root}/knowledge-export")),false)
        } finally { try { remove(Path(root),recursive:true) } catch (_: Exception) {} }
    }

    @TestCase public func ruleProjectionSortsNumericPriorityBoundaries(): Unit {
        let hash = "sha256:${String(Array<Rune>(64, repeat: r'a'))}"
        let projection = teacherContextAssetProjection("rules", [
            TeacherContextBaseAssetIdentity("rule-zero", hash, content: "zero\n", priority: 0),
            TeacherContextBaseAssetIdentity("rule-one-b", hash, content: "one-b\n", priority: 1),
            TeacherContextBaseAssetIdentity("rule-max", hash, content: "max\n", priority: 1000),
            TeacherContextBaseAssetIdentity("rule-one-a", hash, content: "one-a\n", priority: 1)
        ])
        @Expect(projection, "# Student Rules\nmax\none-a\none-b\nzero\n")
    }

    @TestCase public func parserKeepsTwoRuleEvidenceIndependentWithShuffledExecutions(): Unit {
        let fixtureRoot = "fixtures/student_context_candidate_v2/candidate-set-v2"
        let root = "/tmp/teacher-two-rule-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            let executed = executeTeacherAssetFixtureBundle(s2FullFixtures("second-rule"),
                S2RuleEvidenceExecutor("second"))
            let shuffled = [executed[6], executed[1], executed[0], executed[5], executed[2],
                executed[3], executed[4]]
            let second = buildTeacherIndependentRuleCandidate("second-rule", "second-rule-concept",
                "Second isolated rule", "Keep second-rule evidence isolated.", "When reviewing text.",
                "Cangjie text rendering", 90,
                "sha256:2e7c33c74b6ddb9f7a50b45d1c90545b9c1d4aa00d1ef2b9b69c9bc130449b60",
                TeacherRuleTestBundle(shuffled))
            let operation = TeacherContextAssetOperation("rules", second.ruleId, "add", "",
                second.canonicalHash)
            let secondFiles = teacherRuleCandidateArtifactFiles(second, operation)
            let generalizationAHash = executed[4].transcriptHash
            @Expect(renderTeacherRuleCandidateManifest(second).contains(
                "\"generalizationEvidenceHash\":\"${generalizationAHash}\""), true)

            let existingId = "prefer-rune-safe-text-boundaries"
            let existingHash = "sha256:f4e44a92ea2dfa3728ff0b54a660476b205fa53961c6847f3a28901728995fe7"
            let headerSize = "# Student Rules\n".toRuneArray().size
            let existingRaw = teacherReadUtf8File("${fixtureRoot}/rules/${existingId}/AGENTS.md")
            let existingContent = String(existingRaw.toRuneArray()[headerSize..])
            let secondRaw = renderTeacherAgentsMarkdown([second])
            let secondContent = String(secondRaw.toRuneArray()[headerSize..])
            let rulesProjection = teacherContextAssetProjection("rules", [
                TeacherContextBaseAssetIdentity(existingId, existingHash,
                    content: existingContent, priority: 100),
                TeacherContextBaseAssetIdentity(second.ruleId, second.canonicalHash,
                    content: secondContent, priority: second.priority)
            ])
            let rulesProjectionHash = "sha256:${teacherStableHash(rulesProjection)}"

            let positiveRoot = "${root}/positive"
            teacherCopyTree(fixtureRoot, positiveRoot)
            for (file in secondFiles) {
                _ = teacherAtomicWrite("${positiveRoot}/rules/${file.path}", file.content)
            }
            s2ResealGoldenCandidateOuter(positiveRoot,
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a",
                rulesProjectionHash: rulesProjectionHash, rulesCount: 2)
            @Expect(parseTeacherContextCandidateSetDirectoryV2(root, positiveRoot).rules.count,
                Int64(2))

            let missingRoot = "${root}/missing-second-negative"
            teacherCopyTree(fixtureRoot, missingRoot)
            for (file in secondFiles) {
                if (!file.path.startsWith("second-rule/tests/second-rule-negative/")) {
                    _ = teacherAtomicWrite("${missingRoot}/rules/${file.path}", file.content)
                }
            }
            s2ResealGoldenCandidateOuter(missingRoot,
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a",
                rulesProjectionHash: rulesProjectionHash, rulesCount: 2)
            var missingDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, missingRoot) }
            catch (e: Exception) { missingDiagnostic = e.message }
            @Expect(missingDiagnostic, "candidate_test_evidence_invalid")
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func baseContextKeepsValidatedInputPathSeparateFromCanonicalReadPath(): Unit {
        let root = "/tmp/teacher-base-path-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            let inputRoot = "${root}/base-context"
            teacherCopyTree("fixtures/failure_assets_e2e/base-context", inputRoot)
            let base = loadTeacherContextBaseStateV2(root, inputRoot)
            @Expect(base.baseInputRoot, inputRoot)
            @Expect(base.baseRoot, canonicalize(Path(inputRoot)).toString())
            @Expect(base.baseInputRoot.startsWith("/tmp/"), true)
            @Expect(base.baseRoot.startsWith("/private/tmp/"), true)
            @Expect(teacherResolveArtifactInput(root, base.baseInputRoot, directory: true),
                base.baseRoot)
            // TRB-UT: generation baselines come from already canonical JSON rows, never
            // by reparsing the rendered AGENTS.md or SKILL.md projections.
            @Expect(base.rulesAssets[0].title, "Existing rule")
            @Expect(base.rulesAssets[0].conceptId, "existing-rule-concept")
            @Expect(base.rulesAssets[0].baselineContent, "Keep existing rule context.")
            @Expect(base.rulesAssets[0].trigger, "review")
            @Expect(base.rulesAssets[0].scope, "global")
            @Expect(base.skillsAssets[0].title, "Rune-safe review")
            @Expect(base.skillsAssets[0].version, "1.0.0")
            @Expect(base.skillsAssets[0].baselineContent,
                "Review UTF-8 boundaries before rendering bounded text.")
            @Expect(base.skillsAssets[0].applicability, "text rendering")
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func baseContextReducesMixedLineageAndRejectsResealedSemanticMismatch(): Unit {
        let root = "/tmp/teacher-base-lineage-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path(root), recursive: true)
            let fixture = "fixtures/failure_assets_e2e/base-context"
            let baseRules = teacherReadUtf8File("${fixture}/student-agents-rules.json")
            let baseRulesVisible = teacherReadUtf8File("${fixture}/AGENTS.md")
            let baseSkills = teacherReadUtf8File("${fixture}/student-skills.json")
            let baseSkillsVisible = teacherReadUtf8File("${fixture}/student-skills.prompt.md")
            let derivedContent = "\n## Derived rule\n\nKeep derived rule context.\n\nTrigger: review\nScope: global\n"
            let derivedCanonical = s2CanonicalHash(["derived-rule", "derived-rule-concept",
                "Derived rule", "Keep derived rule context.", "review", "global", "50",
                "completion_failure", "sha256:5555555555555555555555555555555555555555555555555555555555555555",
                "rules", "humaneval_164_derived",
                "sha256:6666666666666666666666666666666666666666666666666666666666666666",
                "sha256:7777777777777777777777777777777777777777777777777777777777777777",
                "sha256:8888888888888888888888888888888888888888888888888888888888888888",
                "sha256:9999999999999999999999999999999999999999999999999999999999999999"])
            let derivedRow = "{\"schemaVersion\":\"teacher-rule-candidate-v1\"," +
                "\"ruleId\":\"derived-rule\",\"conceptId\":\"derived-rule-concept\"," +
                "\"title\":\"Derived rule\",\"body\":\"Keep derived rule context.\"," +
                "\"trigger\":\"review\",\"scope\":\"global\",\"priority\":50," +
                "\"sourceEvidenceKind\":\"completion_failure\"," +
                "\"sourceEvidenceHash\":\"sha256:5555555555555555555555555555555555555555555555555555555555555555\"," +
                "\"assetRole\":\"rules\",\"assetLineage\":\"humaneval_164_derived\"," +
                "\"positiveEvidenceHash\":\"sha256:6666666666666666666666666666666666666666666666666666666666666666\"," +
                "\"negativeEvidenceHash\":\"sha256:7777777777777777777777777777777777777777777777777777777777777777\"," +
                "\"boundaryEvidenceHash\":\"sha256:8888888888888888888888888888888888888888888888888888888888888888\"," +
                "\"generalizationEvidenceHash\":\"sha256:9999999999999999999999999999999999999999999999999999999999999999\"," +
                "\"contentHash\":\"sha256:${teacherStableHash(derivedContent)}\"," +
                "\"canonicalHash\":\"${derivedCanonical}\"," +
                "\"content\":\"\\n## Derived rule\\n\\nKeep derived rule context.\\n\\nTrigger: review\\nScope: global\\n\"}"
            let mixedVisible = baseRulesVisible + derivedContent
            var mixedRules = s2ReplaceRequired(baseRules, "\"ruleCount\":1", "\"ruleCount\":2")
            mixedRules = s2ReplaceRequired(mixedRules, "\"contentBytes\":94",
                "\"contentBytes\":${mixedVisible.toArray().size}")
            mixedRules = s2ReplaceRequired(mixedRules, "\"rules\":[", "\"rules\":[${derivedRow},")
            let mixedPath = s2SealBaseRoot(root, "mixed-valid", mixedRules, mixedVisible, 2,
                "humaneval_164_derived", baseSkills, baseSkillsVisible, 1, "independent",
                "humaneval_164_derived")
            let mixed = loadTeacherContextBaseStateV2(root, mixedPath)
            @Expect(mixed.rulesCount, Int64(2))
            @Expect(mixed.rulesLineage, "humaneval_164_derived")

            let legacySkillCanonical = s2CanonicalHash(["existing-skill", "1.0.0",
                "Rune-safe review", "Review UTF-8 boundaries before rendering bounded text.",
                "teacher_derived", "text rendering", "humaneval_164_derived",
                "sha256:2222222222222222222222222222222222222222222222222222222222222222"])
            let legacySkillVisible = "---\nname: existing-skill\nversion: 1.0.0\n" +
                "source: teacher_derived\nlineage: teacher_derived\ncontent-hash: ${legacySkillCanonical}\n" +
                "---\n\n# Rune-safe review\n\nApplicability: text rendering\n\n" +
                "Review UTF-8 boundaries before rendering bounded text.\n"
            let legacySkillContentHash = "sha256:${teacherStableHash(legacySkillVisible)}"
            var legacySkills = baseSkills.replace("general_engineering", "teacher_derived")
                .replace("\"lineage\":\"independent\"", "\"lineage\":\"humaneval_164_derived\"")
                .replace("sha256:fc678ff9d5360559bb4455838eafaf91544a9ad42e747e6b8c453ebe7c335f14",
                    legacySkillContentHash)
                .replace("sha256:d6d98d37bbd4fb0afd3a9e70695fa8deddd6032110d1e1dafc67f3810b08d268",
                    legacySkillCanonical)
            legacySkills = legacySkills.replace(
                "---\\nname: existing-skill\\nversion: 1.0.0\\nsource: teacher_derived\\nlineage: independent\\n" +
                    "content-hash: ${legacySkillCanonical}\\n---\\n\\n# Rune-safe review\\n\\n" +
                    "Applicability: text rendering\\n\\nReview UTF-8 boundaries before rendering bounded text.\\n",
                legacySkillVisible.replace("\n", "\\n"))
            let legacySkillPath = s2SealBaseRoot(root, "legacy-derived-skill", baseRules,
                baseRulesVisible, 1, "independent", legacySkills, legacySkillVisible, 1,
                "humaneval_164_derived", "humaneval_164_derived")
            let legacyBase = loadTeacherContextBaseStateV2(root, legacySkillPath)
            @Expect(legacyBase.skillsLineage, "humaneval_164_derived")

            let legacyAuditPath = "${root}/legacy-knowledge-audit"
            teacherCopyTree(legacySkillPath, legacyAuditPath)
            let legacyContentHash =
                "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
            var legacyReference = teacherReadUtf8File("${legacyAuditPath}/knowledge-reference.json")
            legacyReference = s2ReplaceRequired(legacyReference,
                "\"knowledgeContentHash\":\"sha256:39c400fb1e29b16784f5305012430e3cdcc35e7d4b2c6aceb37b4e6892d29ece\"",
                "\"knowledgeContentHash\":\"${legacyContentHash}\"")
            _ = teacherAtomicWrite("${legacyAuditPath}/knowledge-reference.json", legacyReference)
            var legacyManifest = teacherReadUtf8File("${legacyAuditPath}/student-context-manifest.json")
            legacyManifest = s2ReplaceRequired(legacyManifest,
                "\"knowledgeContentHash\":\"sha256:39c400fb1e29b16784f5305012430e3cdcc35e7d4b2c6aceb37b4e6892d29ece\"",
                "\"knowledgeContentHash\":\"${legacyContentHash}\"")
            _ = teacherAtomicWrite("${legacyAuditPath}/student-context-manifest.json",
                s2ResealTrailingHash(legacyManifest, ",\"compositeHash\":\"")[0])
            @Expect(loadTeacherContextBaseStateV2(root, legacyAuditPath).knowledgeVersion,
                "cangjie-1.0.0-synthetic")

            let falsePath = "${root}/mixed-falsely-independent"
            teacherCopyTree(mixedPath, falsePath)
            var falseManifest = teacherReadUtf8File("${falsePath}/student-context-manifest.json")
            falseManifest = s2ReplaceRequired(falseManifest,
                "\"rulesAssetLineage\":\"humaneval_164_derived\"",
                "\"rulesAssetLineage\":\"independent\"")
            falseManifest = s2ReplaceRequired(falseManifest,
                "\"aggregateAssetLineage\":\"humaneval_164_derived\"",
                "\"aggregateAssetLineage\":\"independent\"")
            _ = teacherAtomicWrite("${falsePath}/student-context-manifest.json",
                s2ResealTrailingHash(falseManifest, ",\"compositeHash\":\"")[0])
            var falseDiagnostic = ""
            try { _ = loadTeacherContextBaseStateV2(root, falsePath) }
            catch (e: Exception) { falseDiagnostic = e.message }
            @Expect(falseDiagnostic, "candidate_base_composite_mismatch")

            let mismatchedRuleCanonical = s2CanonicalHash(["existing-rule", "existing-rule-concept",
                "Existing rule", "Keep existing rule context.", "review", "global", "100",
                "completion_failure", "sha256:1111111111111111111111111111111111111111111111111111111111111111",
                "rules", "independent",
                "sha256:6666666666666666666666666666666666666666666666666666666666666666",
                "sha256:7777777777777777777777777777777777777777777777777777777777777777",
                "sha256:8888888888888888888888888888888888888888888888888888888888888888",
                "sha256:9999999999999999999999999999999999999999999999999999999999999999"])
            var mismatchedRules = s2ReplaceRequired(baseRules,
                "\"sourceEvidenceKind\":\"independent_manifest\"",
                "\"sourceEvidenceKind\":\"completion_failure\"")
            mismatchedRules = s2ReplaceRequired(mismatchedRules,
                "sha256:d9f6c81e7341a5e33fe9896e0bb7531fb1cb6b890fc9f824f336332d42e57f5d",
                mismatchedRuleCanonical)
            let mismatchedRulePath = s2SealBaseRoot(root, "rule-pair-mismatch", mismatchedRules,
                baseRulesVisible, 1, "independent", baseSkills, baseSkillsVisible, 1, "independent",
                "independent")
            var ruleDiagnostic = ""
            try { _ = loadTeacherContextBaseStateV2(root, mismatchedRulePath) }
            catch (e: Exception) { ruleDiagnostic = e.message }
            @Expect(ruleDiagnostic, "candidate_base_composite_mismatch")

            let mismatchedSkillCanonical = s2CanonicalHash(["existing-skill", "1.0.0",
                "Rune-safe review", "Review UTF-8 boundaries before rendering bounded text.",
                "teacher_derived", "text rendering", "independent",
                "sha256:2222222222222222222222222222222222222222222222222222222222222222"])
            var mismatchedSkillsVisible = baseSkillsVisible.replace("general_engineering", "teacher_derived")
                .replace("sha256:d6d98d37bbd4fb0afd3a9e70695fa8deddd6032110d1e1dafc67f3810b08d268",
                    mismatchedSkillCanonical)
            let mismatchedSkillHash = "sha256:${teacherStableHash(mismatchedSkillsVisible)}"
            var mismatchedSkills = baseSkills.replace("general_engineering", "teacher_derived")
                .replace("sha256:d6d98d37bbd4fb0afd3a9e70695fa8deddd6032110d1e1dafc67f3810b08d268",
                    mismatchedSkillCanonical)
                .replace("sha256:fc678ff9d5360559bb4455838eafaf91544a9ad42e747e6b8c453ebe7c335f14",
                    mismatchedSkillHash)
            let mismatchedSkillPath = s2SealBaseRoot(root, "skill-pair-mismatch", baseRules,
                baseRulesVisible, 1, "independent", mismatchedSkills, mismatchedSkillsVisible, 1,
                "independent", "independent")
            var skillDiagnostic = ""
            try { _ = loadTeacherContextBaseStateV2(root, mismatchedSkillPath) }
            catch (e: Exception) { skillDiagnostic = e.message }
            @Expect(skillDiagnostic, "candidate_base_composite_mismatch")

            let zeroHash = "sha256:${String(Array<Rune>(64, repeat: r'0'))}"
            let emptyRulesVisible = "# Student Rules\n"
            let emptyRules = "{\"schemaVersion\":\"ckb-student-rules-bundle-v1\"," +
                "\"rulesVersion\":\"synthetic-rules-v1\",\"ruleCount\":0," +
                "\"contentBytes\":${emptyRulesVisible.toArray().size},\"rules\":[]," +
                "\"canonicalHash\":\"${zeroHash}\"}\n"
            let emptyRulesPath = s2SealBaseRoot(root, "empty-rules", emptyRules,
                emptyRulesVisible, 0, "independent", baseSkills, baseSkillsVisible, 1,
                "independent", "independent")
            var emptyRulesDiagnostic = ""
            try { _ = loadTeacherContextBaseStateV2(root, emptyRulesPath) }
            catch (e: Exception) { emptyRulesDiagnostic = e.message }
            @Expect(emptyRulesDiagnostic, "candidate_base_composite_mismatch")

            let emptySkills = "{\"schemaVersion\":\"ckb-student-skill-bundle-v1\"," +
                "\"bundleVersion\":\"synthetic-skills-v1\",\"skillCount\":0," +
                "\"contentBytes\":0,\"skills\":[],\"canonicalHash\":\"${zeroHash}\"}\n"
            let emptySkillsPath = s2SealBaseRoot(root, "empty-skills", baseRules,
                baseRulesVisible, 1, "independent", emptySkills, "", 0,
                "independent", "independent")
            var emptySkillsDiagnostic = ""
            try { _ = loadTeacherContextBaseStateV2(root, emptySkillsPath) }
            catch (e: Exception) { emptySkillsDiagnostic = e.message }
            @Expect(emptySkillsDiagnostic, "candidate_base_composite_mismatch")
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func candidateSetV2GoldenTreeBindsInventoryAndApproval(): Unit {
        let fixtureRoot = "fixtures/student_context_candidate_v2"
        let candidateRoot = "${fixtureRoot}/candidate-set-v2"
        let testRoot = canonicalize(Path(".")).toString()
        let candidatePath = canonicalize(Path(candidateRoot)).toString()
        let candidate = parseTeacherContextCandidateSetDirectoryV2(testRoot, candidatePath)
        @Expect(candidate.candidateSetHash,
            "sha256:6f1a247361d2f07b663bb45143960ff964540e00cf88beaef05b410554a7c92f")
        @Expect(candidate.assetInventoryHash,
            "sha256:316e17b5af69196717ae9590948db3a0287fae6b465266b4df539a2394339ade")
        @Expect(candidate.rules.treeHash,
            "sha256:7d96e7e4b1690136b4b1eca0c706ded2284090eef9903bf3a5b826dfa4c473d3")
        @Expect(candidate.skills.treeHash,
            "sha256:96fcc10d477fb62ab7e733dc6359d5417672a434b358d45940e2a78978588f05")
        @Expect(candidate.skills.hash,
            "sha256:e4774bac98335a2912fb43c34cafdb00cb06bcabde767a523d5a46e184a0f9f0")
        let goldenSkill = teacherReadUtf8File(
            "${candidateRoot}/skills/rune-safe-review/SKILL.md")
        let goldenSkillHash = "sha256:${teacherStableHash(goldenSkill)}"
        @Expect(candidate.skills.hash, goldenSkillHash)
        @Expect(teacherReadUtf8File(
            "${candidateRoot}/skills/rune-safe-review/SKILL.md").contains("中文🙂"), true)
        @Expect(candidate.knowledge.treeHash,
            "sha256:2a307aa2890878a1cb99f84af3cc95e992adcc882040c1773b598d5cda08d09a")
        @Expect(renderTeacherContextCandidateSetManifestV2(candidate),
            teacherReadUtf8File("${candidateRoot}/candidate-set-manifest.json").trimAscii())
        let approval = teacherReadUtf8File("${fixtureRoot}/approval-v2.json").trimAscii()
        @Expect(validateTeacherContextApprovalV2(approval, candidate), "approve")
        @Expect(teacherStableHash(teacherReadUtf8File("${fixtureRoot}/SHA256SUMS")),
            "c6454da21eca3afad1814ce329afc39f566ba75506194b9a41d2c5309b9e9324")
        for (line in teacherReadUtf8File("${fixtureRoot}/SHA256SUMS").trimAscii().split("\n")) {
            let fields = line.split("  ")
            @Expect(fields.size, Int64(2))
            @Expect(teacherStableHash(teacherReadUtf8File("${fixtureRoot}/${fields[1]}")), fields[0])
        }

        let root = "/tmp/teacher-context-v2-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/exports"), recursive: true)
            teacherCopyTree("fixtures/failure_assets_e2e/base-context", "${root}/base-context")
            @Expect(exportTeacherContextCandidateSetV2(candidate, root, "${root}/exports"),
                renderTeacherContextCandidateSetManifestV2(candidate))
            let exported = "${root}/exports/${candidate.candidateSetId}"
            @Expect(parseTeacherContextCandidateSetDirectoryV2(root, exported).candidateSetHash,
                candidate.candidateSetHash)
            @Expect(exportTeacherContextCandidateSetV2(candidate, root, "${root}/exports"),
                renderTeacherContextCandidateSetManifestV2(candidate))

            let tampered = "${root}/tampered"
            teacherCopyTree(candidateRoot, tampered)
            _ = teacherAtomicWrite("${tampered}/skills/rune-safe-review/SKILL.md", "tampered\n")
            var tamperDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, tampered) }
            catch (e: Exception) { tamperDiagnostic = e.message }
            @Expect(tamperDiagnostic, "candidate_lane_hash_mismatch")

            let noFrontmatter = "${root}/skill-no-frontmatter"
            teacherCopyTree(candidateRoot, noFrontmatter)
            let noFrontmatterSkill = "# Rune-safe review\n\n" +
                "Review UTF-8 boundaries before rendering bounded text. 中文🙂\n"
            let noFrontmatterManifestPath =
                "${noFrontmatter}/skills/rune-safe-review/candidate-manifest.json"
            let noFrontmatterManifest = s2ReplaceRequired(
                teacherReadUtf8File(noFrontmatterManifestPath),
                "\"skillContentHash\":\"sha256:e4774bac98335a2912fb43c34cafdb00cb06bcabde767a523d5a46e184a0f9f0\"",
                "\"skillContentHash\":\"sha256:${teacherStableHash(noFrontmatterSkill)}\"")
            _ = teacherAtomicWrite(noFrontmatterManifestPath,
                s2ResealTrailingHash(noFrontmatterManifest, ",\"artifactHash\":\"")[0])
            _ = teacherAtomicWrite("${noFrontmatter}/skills/rune-safe-review/SKILL.md",
                noFrontmatterSkill)
            s2ResealGoldenCandidateOuter(noFrontmatter,
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a")
            var noFrontmatterDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, noFrontmatter) }
            catch (e: Exception) { noFrontmatterDiagnostic = e.message }
            @Expect(noFrontmatterDiagnostic, "candidate_lane_hash_mismatch")

            let skillHashAsCandidate = "${root}/skill-hash-as-candidate"
            teacherCopyTree(candidateRoot, skillHashAsCandidate)
            let skillManifestPath = "${skillHashAsCandidate}/skills/rune-safe-review/candidate-manifest.json"
            let skillManifest = teacherReadUtf8File(skillManifestPath)
            let skillContent = teacherReadUtf8File(
                "${skillHashAsCandidate}/skills/rune-safe-review/SKILL.md")
            let skillContentHash = "sha256:${teacherStableHash(skillContent)}"
            let invalidSkillManifest = s2ResealTrailingHash(s2ReplaceRequired(skillManifest,
                "\"candidateContentHash\":\"sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a\"",
                "\"candidateContentHash\":\"${skillContentHash}\""), ",\"artifactHash\":\"")[0]
            _ = teacherAtomicWrite(skillManifestPath, invalidSkillManifest)
            let skillHashOperationPath =
                "${skillHashAsCandidate}/skills/rune-safe-review/operation.json"
            _ = teacherAtomicWrite(skillHashOperationPath, s2ReplaceRequired(
                teacherReadUtf8File(skillHashOperationPath),
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a",
                skillContentHash))
            s2ResealGoldenCandidateOuter(skillHashAsCandidate, skillContentHash)
            var skillHashAsCandidateDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, skillHashAsCandidate) }
            catch (e: Exception) { skillHashAsCandidateDiagnostic = e.message }
            @Expect(skillHashAsCandidateDiagnostic, "candidate_lane_hash_mismatch")

            let runeLengthHash = "${root}/skill-rune-length-hash"
            teacherCopyTree(candidateRoot, runeLengthHash)
            let hashFields = ["rune-safe-review", "1.0.0", "Rune-safe review",
                "Review UTF-8 boundaries before rendering bounded text. 中文🙂",
                "general_engineering", "Cangjie text rendering", "independent",
                "sha256:c4c4a67ec087a46e1121a076012f52bec8f44e8ab7417c35ed286b290ef414d1"]
            let byteHash = s2CanonicalHash(hashFields)
            let runeEvidence = teacherJoin(hashFields.map({field: String =>
                "${field.toRuneArray().size}:${field}"}), "")
            let runeHash = "sha256:${teacherStableHash(runeEvidence)}"
            @Expect(teacherReadUtf8File(
                "${runeLengthHash}/skills/rune-safe-review/operation.json").contains(
                    "\"newHash\":\"${byteHash}\""), true)
            @Expect(teacherReadUtf8File(
                "${runeLengthHash}/skills/rune-safe-review/candidate-manifest.json").contains(
                    "\"candidateContentHash\":\"${byteHash}\""), true)
            @Expect(runeHash == byteHash, false)
            let runeSkillPath = "${runeLengthHash}/skills/rune-safe-review/SKILL.md"
            let runeSkill = s2ReplaceRequired(teacherReadUtf8File(runeSkillPath),
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a", runeHash)
            _ = teacherAtomicWrite(runeSkillPath, runeSkill)
            let runeManifestPath = "${runeLengthHash}/skills/rune-safe-review/candidate-manifest.json"
            var runeManifest = s2ReplaceRequired(teacherReadUtf8File(runeManifestPath),
                "\"candidateContentHash\":\"sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a\"",
                "\"candidateContentHash\":\"${runeHash}\"")
            runeManifest = s2ReplaceRequired(runeManifest,
                "\"skillContentHash\":\"sha256:e4774bac98335a2912fb43c34cafdb00cb06bcabde767a523d5a46e184a0f9f0\"",
                "\"skillContentHash\":\"sha256:${teacherStableHash(runeSkill)}\"")
            _ = teacherAtomicWrite(runeManifestPath,
                s2ResealTrailingHash(runeManifest, ",\"artifactHash\":\"")[0])
            let runeOperationPath = "${runeLengthHash}/skills/rune-safe-review/operation.json"
            _ = teacherAtomicWrite(runeOperationPath, s2ReplaceRequired(
                teacherReadUtf8File(runeOperationPath),
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a",
                runeHash))
            s2ResealGoldenCandidateOuter(runeLengthHash, runeHash)
            var runeLengthDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, runeLengthHash) }
            catch (e: Exception) { runeLengthDiagnostic = e.message }
            @Expect(runeLengthDiagnostic, "candidate_lane_hash_mismatch")

            let bundleTamper = "${root}/skill-bundle-tamper"
            teacherCopyTree(candidateRoot, bundleTamper)
            let bundlePath = "${bundleTamper}/skills/rune-safe-review/test-bundle.json"
            let changedBundle = s2ResealTrailingHash(s2ReplaceRequired(
                teacherReadUtf8File(bundlePath), "\"positiveCount\":1", "\"positiveCount\":2"),
                ",\"evidenceHash\":\"")
            _ = teacherAtomicWrite(bundlePath, changedBundle[0])
            let changedCandidateHash = s2CanonicalHash(["rune-safe-review", "1.0.0",
                "Rune-safe review", "Review UTF-8 boundaries before rendering bounded text. 中文🙂",
                "general_engineering", "Cangjie text rendering", "independent", changedBundle[1]])
            let changedSkillPath = "${bundleTamper}/skills/rune-safe-review/SKILL.md"
            let changedSkill = s2ReplaceRequired(teacherReadUtf8File(changedSkillPath),
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a",
                changedCandidateHash)
            _ = teacherAtomicWrite(changedSkillPath, changedSkill)
            let changedManifestPath =
                "${bundleTamper}/skills/rune-safe-review/candidate-manifest.json"
            var changedManifest = teacherReadUtf8File(changedManifestPath)
            changedManifest = s2ReplaceRequired(changedManifest,
                "\"testBundleHash\":\"sha256:d5b754b0cc435fed3401598a6749199523abd2bda1d099439944d8d9d7a3a5de\"",
                "\"testBundleHash\":\"sha256:${teacherStableHash(changedBundle[0].trimAscii())}\"")
            changedManifest = s2ReplaceRequired(changedManifest,
                "\"testEvidenceHash\":\"sha256:c4c4a67ec087a46e1121a076012f52bec8f44e8ab7417c35ed286b290ef414d1\"",
                "\"testEvidenceHash\":\"${changedBundle[1]}\"")
            changedManifest = s2ReplaceRequired(changedManifest,
                "\"candidateContentHash\":\"sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a\"",
                "\"candidateContentHash\":\"${changedCandidateHash}\"")
            changedManifest = s2ReplaceRequired(changedManifest,
                "\"skillContentHash\":\"sha256:e4774bac98335a2912fb43c34cafdb00cb06bcabde767a523d5a46e184a0f9f0\"",
                "\"skillContentHash\":\"sha256:${teacherStableHash(changedSkill)}\"")
            _ = teacherAtomicWrite(changedManifestPath,
                s2ResealTrailingHash(changedManifest, ",\"artifactHash\":\"")[0])
            let changedOperationPath = "${bundleTamper}/skills/rune-safe-review/operation.json"
            _ = teacherAtomicWrite(changedOperationPath, s2ReplaceRequired(
                teacherReadUtf8File(changedOperationPath),
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a",
                changedCandidateHash))
            s2ResealGoldenCandidateOuter(bundleTamper, changedCandidateHash)
            var bundleDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, bundleTamper) }
            catch (e: Exception) { bundleDiagnostic = e.message }
            @Expect(bundleDiagnostic, "candidate_lane_hash_mismatch")

            let flatMissing = "${root}/skill-flat-missing"
            teacherCopyTree(candidateRoot, flatMissing)
            remove(Path("${flatMissing}/skills/rune-safe-review/tests/positive-contract.txt"))
            s2ResealGoldenCandidateOuter(flatMissing,
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a")
            var flatMissingDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, flatMissing) }
            catch (e: Exception) { flatMissingDiagnostic = e.message }
            @Expect(flatMissingDiagnostic, "candidate_set_schema_invalid")

            let flatExtra = "${root}/skill-flat-extra"
            teacherCopyTree(candidateRoot, flatExtra)
            _ = teacherAtomicWrite("${flatExtra}/skills/rune-safe-review/tests/extra-contract.txt",
                "{\"schemaVersion\":\"cangjie-teacher-skill-fixture-v1\",\"task\":\"extra\",\"resultEvidence\":\"extra\"}\n")
            s2ResealGoldenCandidateOuter(flatExtra,
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a")
            var flatExtraDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, flatExtra) }
            catch (e: Exception) { flatExtraDiagnostic = e.message }
            @Expect(flatExtraDiagnostic, "candidate_set_schema_invalid")

            let flatDrift = "${root}/skill-flat-drift"
            teacherCopyTree(candidateRoot, flatDrift)
            _ = teacherAtomicWrite("${flatDrift}/skills/rune-safe-review/tests/positive-contract.txt",
                "{\"schemaVersion\":\"cangjie-teacher-skill-fixture-v1\",\"task\":\"drift\",\"resultEvidence\":\"positive-ok\"}\n")
            s2ResealGoldenCandidateOuter(flatDrift,
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a")
            var flatDriftDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, flatDrift) }
            catch (e: Exception) { flatDriftDiagnostic = e.message }
            @Expect(flatDriftDiagnostic, "candidate_test_evidence_invalid")

            let extraSkillFile = "${root}/skill-extra-file"
            teacherCopyTree(candidateRoot, extraSkillFile)
            _ = teacherAtomicWrite("${extraSkillFile}/skills/rune-safe-review/raw-secret.txt",
                "must not be accepted\n")
            s2ResealGoldenCandidateOuter(extraSkillFile,
                "sha256:b51c608314f131470038059a7407e575cd4e0bf1b6aa513c830d729e8b65c45a")
            var extraSkillFileDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, extraSkillFile) }
            catch (e: Exception) { extraSkillFileDiagnostic = e.message }
            @Expect(extraSkillFileDiagnostic, "candidate_set_schema_invalid")

            let symlinked = "${root}/symlinked"
            teacherCopyTree(candidateRoot, symlinked)
            remove(Path("${symlinked}/knowledge/knowledge-candidate-reference.json"))
            SymbolicLink.create(Path("${symlinked}/knowledge/knowledge-candidate-reference.json"),
                to: Path("${candidateRoot}/knowledge/knowledge-candidate-reference.json"))
            var symlinkDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, symlinked) }
            catch (e: Exception) { symlinkDiagnostic = e.message }
            @Expect(symlinkDiagnostic, "candidate_set_schema_invalid")

            let alias = "${root}/candidate-alias"
            SymbolicLink.create(Path(alias), to: Path(candidatePath))
            var aliasDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, alias) }
            catch (e: Exception) { aliasDiagnostic = e.message }
            @Expect(aliasDiagnostic, "artifact_input_invalid")

            let legacy = "${root}/legacy-v1"
            teacherCopyTree(candidateRoot, legacy)
            let legacyManifest = teacherReadUtf8File("${legacy}/candidate-set-manifest.json")
                .replace("teacher-student-context-candidate-set-v2",
                    "teacher-student-context-candidate-set-v1")
            _ = teacherAtomicWrite("${legacy}/candidate-set-manifest.json", legacyManifest)
            var legacyDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, legacy) }
            catch (e: Exception) { legacyDiagnostic = e.message }
            @Expect(legacyDiagnostic, "candidate_set_schema_invalid")
            let legacySource = "${root}/legacy-source-v1"
            teacherCopyTree(candidateRoot, legacySource)
            _ = teacherAtomicWrite("${legacySource}/audit/source-closure.json",
                "{\"schemaVersion\":\"teacher-context-source-closure-v1\",\"sourceEvidenceManifestHash\":\"sha256:${String(Array<Rune>(64, repeat: r'1'))}\",\"sourceHashes\":[\"sha256:${String(Array<Rune>(64, repeat: r'2'))}\"],\"sourceClosureHash\":\"sha256:${String(Array<Rune>(64, repeat: r'3'))}\"}\n")
            var legacySourceDiagnostic = ""
            try { _ = parseTeacherContextCandidateSetDirectoryV2(root, legacySource) }
            catch (e: Exception) { legacySourceDiagnostic = e.message }
            @Expect(legacySourceDiagnostic, "candidate_set_schema_invalid")

            var approvalDiagnostic = ""
            try { _ = validateTeacherContextApprovalV2(approval.replace(
                candidate.assetInventoryHash, "sha256:${String(Array<Rune>(64, repeat: r'0'))}"), candidate) }
            catch (e: Exception) { approvalDiagnostic = e.message }
            @Expect(approvalDiagnostic, "candidate_approval_hash_mismatch")
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func failureKnowledgeUsesAtomAdapterWithoutLegacySchemaCoercion(): Unit {
        let internal = s2InternalClassification("knowledge_gap", true, false, false, "missing_versioned_fact")
        let shared = reconcileTeacherFailureAssetClassifications(internal, internal)
        let rejected = buildTeacherKnowledgeCandidateFromFailureAsset(shared,
            "{\"schemaVersion\":\"ckb-benchmark-gap-v1\"}", "/tmp/not-used")
        @Expect(rejected.ok, false)
        @Expect(rejected.diagnostic, "failure_knowledge_adapter_invalid")
        let delegated = buildTeacherKnowledgeCandidateFromFailureAsset(shared, "{malformed-atom-bundle",
            "/tmp/not-used")
        @Expect(delegated.ok, false)
        @Expect(delegated.diagnostic == "failure_knowledge_adapter_invalid", false)
    }

    @TestCase public func failureAssetsRouteSealApproveOrFailClosed(): Unit {
        let failure = parseTeacherCompletionFailureInput(teacherReadUtf8File(
            "fixtures/completion_failure_assets/completion-failure-v1-utf8.json").trimAscii())
        let failureSource = buildTeacherContextSourceManifest("completion_failures",
            ["sha256:${failure.evidenceHash}"])
        let atomHash = "sha256:${String(Array<Rune>(64, repeat: r'4'))}"
        let atom = s2AtomBundle(atomHash, "humaneval_164_derived")
        let root = "/tmp/teacher-context-s2-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/exports"), recursive: true)
            teacherCopyTree("fixtures/failure_assets_e2e/base-context", "${root}/base-context")
            Directory.create(Path("${root}/failure-source/sources"), recursive: true)
            Directory.create(Path("${root}/failure-protected"), recursive: true)
            _ = teacherAtomicWrite("${root}/failure-source/source-manifest.json",
                renderTeacherContextSourceManifest(failureSource) + "\n")
            _ = teacherAtomicWrite("${root}/failure-source/sources/completion-failure.json",
                renderTeacherCompletionFailureInput(failure) + "\n")
            _ = teacherAtomicWrite("${root}/failure-protected/completion-failure.json",
                renderTeacherCompletionFailureInput(failure) + "\n")
            _ = teacherAtomicWrite("${root}/failure-protected/failure-observation.txt",
                failure.failureObservation)
            let closure = loadTeacherContextSourceClosure(root, "${root}/failure-source",
                "${root}/failure-protected")
            let auditBase = s2Base(root)
            @Expect(auditTeacherAssetCombinationLeakage(auditBase.rulesVisible,
                auditBase.skillsVisible, "", closure.protectedArtifacts).passed, true)
            @Expect(auditTeacherAssetCombinationLeakage(
                auditBase.rulesVisible + failure.failureObservation,
                auditBase.skillsVisible, "", closure.protectedArtifacts).passed, false)
            @Expect(auditTeacherAssetCombinationLeakage(auditBase.rulesVisible,
                auditBase.skillsVisible + failure.failureObservation, "",
                closure.protectedArtifacts).passed, false)
            for ((kind, knowledgeEligible, skillEligible, rulesEligible, reason, expectedLanes) in [
                ("knowledge_gap", true, false, false, "missing_versioned_fact", Int64(1)),
                ("procedure_gap", false, true, false, "missing_reusable_procedure", Int64(1)),
                ("rules_gap", false, false, true, "missing_global_invariant", Int64(1)),
                ("all_assets_gap", true, true, true, "multiple_reusable_gaps", Int64(3)),
                ("none", false, false, false, "no_reusable_gap", Int64(0))
            ]) {
                let internal = s2InternalClassification(kind, knowledgeEligible, skillEligible,
                    rulesEligible, reason)
                let atomExecutor = S2AtomExecutor()
                let knowledgeAdapter = S2RecordingKnowledgeAdapter(
                    ScaffoldTeacherFailureKnowledgeAdapter(atomExecutor))
                let request = TeacherFailureAssetBuildRequestV2(failure, internal, internal,
                    "Reusable Unicode boundary gap 中文🙂", S2Generator(),
                    s2FullFixtures("rule-${kind.replace("_", "-")}"),
                    s2FullFixtures("skill-${kind.replace("_", "-")}"),
                    S2CanonicalTranscriptFixtureExecutor(),
                    TeacherFailureKnowledgeRequest("caller-stale-gap", "compiler missing 'Rune'", atom[0], atom[1],
                        "${root}/atom-${kind.replace("_", "-")}", closure.protectedArtifacts),
                    knowledgeAdapter, closure, s2Base(root),
                    "candidate-${kind.replace("_", "-")}", "rule-${kind.replace("_", "-")}",
                    "concept-${kind.replace("_", "-")}", "skill-${kind.replace("_", "-")}",
                    "add", "", "add", "", root, "${root}/exports")
                let built = buildTeacherFailureAssets(request)
                @Expect(built.proposals.size, expectedLanes)
                if (knowledgeEligible) {
                    @Expect(knowledgeAdapter.observedMissingKnowledge, "g-rune")
                }
                match (built.candidateSetV2) {
                    case Some(candidate) =>
                        @Expect(expectedLanes > 0, true)
                        @Expect(candidate.rules.eligible, rulesEligible)
                        @Expect(candidate.skills.eligible, skillEligible)
                        @Expect(candidate.knowledge.eligible, knowledgeEligible)
                        if (rulesEligible) { @Expect(candidate.rules.count, Int64(2)) }
                        if (skillEligible) { @Expect(candidate.skills.count, Int64(2)) }
                        @Expect(parseTeacherContextCandidateSetDirectoryV2(root,
                            "${root}/exports/${candidate.candidateSetId}",
                            baseContextRoot: "${root}/base-context").candidateSetHash,
                            candidate.candidateSetHash)
                        if (skillEligible) {
                            let suffix = kind.replace("_", "-")
                            let skillId = "skill-${suffix}"
                            let fixtureId = "skill-${suffix}-positive"
                            @Expect(teacherReadUtf8File("${root}/exports/${candidate.candidateSetId}/" +
                                "skills/${skillId}/executions/${fixtureId}/transcript.txt"),
                                "${fixtureId}  \n")
                        }
                        let approval = approveTeacherContextCandidateSetV2(root,
                            "${root}/exports/${candidate.candidateSetId}", "${root}/failure-source",
                            "${root}/failure-protected", "${root}/base-context",
                            "approve", "fixture-reviewer",
                            "Verified actual closure roots.", "2026-08-07T00:00:00Z")
                        @Expect(validateTeacherContextApprovalV2(approval, candidate), "approve")
                        if (kind == "knowledge_gap") {
                            let driftRoot = "${root}/failure-protected-drift"
                            teacherCopyTree("${root}/failure-protected", driftRoot)
                            _ = teacherAtomicWrite("${driftRoot}/failure-observation.txt", "drifted")
                            var driftDiagnostic = ""
                            try { _ = approveTeacherContextCandidateSetV2(root,
                                "${root}/exports/${candidate.candidateSetId}", "${root}/failure-source",
                                driftRoot, "${root}/base-context",
                                "approve", "fixture-reviewer", "invalid drift",
                                "2026-08-07T00:00:00Z") }
                            catch (e: Exception) { driftDiagnostic = e.message }
                            @Expect(driftDiagnostic, "candidate_approval_hash_mismatch")
                            let renamedSource = "${root}/failure-source-renamed"
                            teacherCopyTree("${root}/failure-source", renamedSource)
                            rename(Path("${renamedSource}/sources/completion-failure.json"),
                                to: Path("${renamedSource}/sources/renamed-failure.json"))
                            var renameDiagnostic = ""
                            try { _ = approveTeacherContextCandidateSetV2(root,
                                "${root}/exports/${candidate.candidateSetId}", renamedSource,
                                "${root}/failure-protected", "${root}/base-context", "approve",
                                "fixture-reviewer", "invalid rename", "2026-08-07T00:00:00Z") }
                            catch (e: Exception) { renameDiagnostic = e.message }
                            @Expect(renameDiagnostic, "candidate_approval_hash_mismatch")
                        }
                    case None => @Expect(expectedLanes, Int64(0))
                }
                if (knowledgeEligible) { @Expect(atomExecutor.calls > 0, true) }
            }

            let actualBase = s2Base(root)
            let crossProtectedBasePath = s2SealBaseRoot(root, "cross-protected-base",
                teacherReadUtf8File("fixtures/failure_assets_e2e/base-context/student-agents-rules.json"),
                teacherReadUtf8File("fixtures/failure_assets_e2e/base-context/AGENTS.md"),
                1, "independent",
                teacherReadUtf8File("fixtures/failure_assets_e2e/base-context/student-skills.json"),
                teacherReadUtf8File("fixtures/failure_assets_e2e/base-context/student-skills.prompt.md"),
                1, "independent", "independent")
            let crossProtectedBase = loadTeacherContextBaseStateV2(root, crossProtectedBasePath)
            let ruleLeakClassification = s2InternalClassification(
                "rules_gap", false, false, true, "missing_global_invariant")
            let ruleLeakFixtures = s2FullFixtures("cross-protected-rule")
            let ruleLeakExecutions = executeTeacherAssetFixtureBundle(ruleLeakFixtures,
                FakeTeacherAssetFixtureExecutor())
            let ruleLeakProposal = parseTeacherFailureAssetGenerationResponse(S2Generator().generate(
                TeacherFailureAssetGenerationRequest(failure.evidenceHash,
                    ruleLeakClassification.classificationEvidenceHash, "rules",
                    "Reusable Unicode boundary gap 中文🙂")))
            let ruleLeakCandidate = buildTeacherRuleCandidate(ruleLeakClassification,
                "cross-protected-rule", "cross-protected-rule-concept", ruleLeakProposal.title,
                ruleLeakProposal.content, ruleLeakProposal.trigger, ruleLeakProposal.scope,
                ruleLeakProposal.priority, "completion_failure", failure.evidenceHash,
                TeacherRuleTestBundle(ruleLeakExecutions))
            let ruleLeakOperation = buildTeacherContextAssetOperation("rules",
                ruleLeakCandidate.ruleId, "add", "", ruleLeakCandidate.canonicalHash,
                crossProtectedBase.rulesAssets)
            let ruleSingle = renderTeacherAgentsMarkdown([ruleLeakCandidate])
            let ruleFragment = String(ruleSingle.toRuneArray()[
                "# Student Rules\n".toRuneArray().size..])
            let protectedRulesProjection = teacherContextAssetProjection("rules",
                applyTeacherContextAssetOperation(crossProtectedBase.rulesAssets, ruleLeakOperation,
                    ruleFragment, priority: ruleLeakCandidate.priority))
            let ruleBridge = "scope global ## reusable"
            @Expect(auditTeacherAssetCombinationLeakage(crossProtectedBase.rulesVisible,
                "", "", [ruleBridge]).passed, true)
            @Expect(auditTeacherAssetCombinationLeakage(ruleFragment,
                "", "", [ruleBridge]).passed, true)
            @Expect(auditTeacherAssetCombinationLeakage(protectedRulesProjection,
                "", "", [ruleBridge]).passed, false)
            Directory.create(Path("${root}/cross-rule-protected"), recursive: true)
            _ = teacherAtomicWrite("${root}/cross-rule-protected/final-rules.txt",
                ruleBridge)
            let ruleLeakClosure = loadTeacherContextSourceClosure(root, "${root}/failure-source",
                "${root}/cross-rule-protected")
            let ruleLeakId = "candidate-cross-protected-rules"
            var ruleLeakDiagnostic = ""
            try {
                _ = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                    ruleLeakClassification, ruleLeakClassification,
                    "Reusable Unicode boundary gap 中文🙂", S2Generator(), ruleLeakFixtures,
                    s2FullFixtures("unused-cross-rule-skill"), FakeTeacherAssetFixtureExecutor(),
                    TeacherFailureKnowledgeRequest("g-rune", "compiler missing 'Rune'", atom[0], atom[1],
                        "${root}/atom-cross-rule", ruleLeakClosure.protectedArtifacts),
                    ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), ruleLeakClosure,
                    crossProtectedBase, ruleLeakId, ruleLeakCandidate.ruleId,
                    ruleLeakCandidate.conceptId, "unused-cross-rule-skill", "add", "", "add", "",
                    root, "${root}/exports"))
            } catch (e: Exception) { ruleLeakDiagnostic = e.message }
            @Expect(ruleLeakDiagnostic, "protected_asset_combination")
            @Expect(exists(Path("${root}/exports/${ruleLeakId}")), false)

            let skillLeakClassification = s2InternalClassification(
                "procedure_gap", false, true, false, "missing_reusable_procedure")
            let skillLeakFixtures = s2FullFixtures("cross-protected-skill")
            let skillLeakExecutions = executeTeacherAssetFixtureBundle(skillLeakFixtures,
                FakeTeacherAssetFixtureExecutor())
            let skillLeakProposal = parseTeacherFailureAssetGenerationResponse(S2Generator().generate(
                TeacherFailureAssetGenerationRequest(failure.evidenceHash,
                    skillLeakClassification.classificationEvidenceHash, "skill",
                    "Reusable Unicode boundary gap 中文🙂")))
            let skillLeakCandidate = buildTeacherSkillCandidateFromFailureAsset(failure,
                skillLeakClassification, skillLeakProposal, skillLeakExecutions,
                "x7q9x7q9")
            let skillLeakOperation = buildTeacherContextAssetOperation("skills",
                skillLeakCandidate.skillId, "add", "", skillLeakCandidate.contentHash,
                crossProtectedBase.skillsAssets)
            let protectedSkillsProjection = teacherContextAssetProjection("skills",
                applyTeacherContextAssetOperation(crossProtectedBase.skillsAssets, skillLeakOperation,
                    renderCandidateSkillExport(skillLeakCandidate)))
            let skillDelta = renderCandidateSkillExport(skillLeakCandidate)
            let skillBridge = "text --- name"
            @Expect(auditTeacherAssetCombinationLeakage("", crossProtectedBase.skillsVisible,
                "", [skillBridge]).passed, true)
            @Expect(auditTeacherAssetCombinationLeakage("", skillDelta,
                "", [skillBridge]).passed, true)
            @Expect(auditTeacherAssetCombinationLeakage("", protectedSkillsProjection,
                "", [skillBridge]).passed, false)
            Directory.create(Path("${root}/cross-skill-protected"), recursive: true)
            _ = teacherAtomicWrite("${root}/cross-skill-protected/final-skills.txt",
                skillBridge)
            let skillLeakClosure = loadTeacherContextSourceClosure(root, "${root}/failure-source",
                "${root}/cross-skill-protected")
            let skillLeakId = "candidate-cross-protected-skills"
            var skillLeakDiagnostic = ""
            try {
                _ = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                    skillLeakClassification, skillLeakClassification,
                    "Reusable Unicode boundary gap 中文🙂", S2Generator(),
                    s2FullFixtures("unused-cross-skill-rule"), skillLeakFixtures,
                    FakeTeacherAssetFixtureExecutor(),
                    TeacherFailureKnowledgeRequest("g-rune", "compiler missing 'Rune'", atom[0], atom[1],
                        "${root}/atom-cross-skill", skillLeakClosure.protectedArtifacts),
                    ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), skillLeakClosure,
                    crossProtectedBase, skillLeakId, "unused-cross-skill-rule", "unused-cross-skill-concept",
                    skillLeakCandidate.skillId, "add", "", "add", "", root, "${root}/exports"))
            } catch (e: Exception) { skillLeakDiagnostic = e.message }
            @Expect(skillLeakDiagnostic, "protected_asset_combination")
            @Expect(exists(Path("${root}/exports/${skillLeakId}")), false)

            var collisionDiagnostic = ""
            try { _ = buildTeacherContextAssetOperation("rules", "existing-rule", "add", "",
                "sha256:${String(Array<Rune>(64, repeat: r'a'))}", actualBase.rulesAssets) }
            catch (e: Exception) { collisionDiagnostic = e.message }
            @Expect(collisionDiagnostic, "candidate_operation_invalid")
            var staleReplaceDiagnostic = ""
            try { _ = buildTeacherContextAssetOperation("skills", "existing-skill", "replace",
                "sha256:${String(Array<Rune>(64, repeat: r'b'))}",
                "sha256:${String(Array<Rune>(64, repeat: r'c'))}", actualBase.skillsAssets) }
            catch (e: Exception) { staleReplaceDiagnostic = e.message }
            @Expect(staleReplaceDiagnostic, "candidate_replace_hash_mismatch")

            let sources = [
                TeacherContextSourceArtifact("official-rune", "official", "Official Rune boundary documentation."),
                TeacherContextSourceArtifact("community-rune", "community", "Community Rune review procedure."),
                TeacherContextSourceArtifact("fixture-rune", "non_humaneval_experiment", "Synthetic Rune fixture evidence.")
            ]
            let source = buildTeacherContextSourceManifest("independent_sources",
                sources.map({value: TeacherContextSourceArtifact => "sha256:${teacherStableHash(value.raw)}"}))
            Directory.create(Path("${root}/independent-source/sources"), recursive: true)
            Directory.create(Path("${root}/independent-protected"), recursive: true)
            _ = teacherAtomicWrite("${root}/independent-source/source-manifest.json",
                renderTeacherContextSourceManifest(source) + "\n")
            for (value in sources) {
                _ = teacherAtomicWrite("${root}/independent-source/sources/${value.sourceId}.txt", value.raw)
                _ = teacherAtomicWrite("${root}/independent-protected/${value.sourceId}.txt", value.raw)
            }
            let independentClosure = loadTeacherContextSourceClosure(root,
                "${root}/independent-source", "${root}/independent-protected")
            let independentAtom = s2AtomBundle(atomHash, "independent")
            let ruleProposal = parseTeacherFailureAssetGenerationResponse(S2Generator().generate(
                TeacherFailureAssetGenerationRequest(String(Array<Rune>(64, repeat: r'a')),
                    String(Array<Rune>(64, repeat: r'b')), "rules", "independent Rune gap")))
            let skillProposal = parseTeacherFailureAssetGenerationResponse(S2Generator().generate(
                TeacherFailureAssetGenerationRequest(String(Array<Rune>(64, repeat: r'a')),
                    String(Array<Rune>(64, repeat: r'b')), "skill", "independent Rune gap")))
            let seed = buildTeacherIndependentContextSeed(TeacherIndependentSeedRequestV2(
                independentClosure, ruleProposal, skillProposal, s2FullFixtures("seed-rule"),
                s2FullFixtures("seed-skill"), FakeTeacherAssetFixtureExecutor(),
                TeacherFailureKnowledgeRequest("g-rune", "compiler missing 'Rune'", independentAtom[0],
                    independentAtom[1], "${root}/atom-seed", []),
                ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), "synthetic-seed-v2",
                "seed-rule", "seed-rule-concept", "seed-skill", root, "${root}/exports"))
            @Expect(seed.rules.lineage, "independent")
            @Expect(seed.skills.lineage, "independent")
            @Expect(seed.knowledge.lineage, "independent")
            @Expect(seed.classificationManifestHash, "")
            // R6-T1-NEG: scaffold execution files cannot be re-labelled student_validated.
            var relabelDiagnostic = ""
            try { _ = sealTeacherContextCandidateSetV2("forged-student-seed", "none",
                "student_validated", "", independentClosure, seed.rules, seed.skills,
                seed.knowledge, seed.knowledgeTargetVersion) }
            catch (e: Exception) { relabelDiagnostic = e.message }
            @Expect(relabelDiagnostic, "candidate_test_evidence_invalid")

            // R6-T1-POS/BND: the real mode seed is validated against both exact lane projections.
            let realExecutor = R6CandidateAwareFixtureExecutor()
            let realSeed = buildTeacherIndependentContextSeed(TeacherIndependentSeedRequestV2(
                independentClosure, ruleProposal, skillProposal, s2FullFixtures("real-seed-rule"),
                s2FullFixtures("real-seed-skill"), realExecutor,
                TeacherFailureKnowledgeRequest("g-rune", "compiler missing 'Rune'", independentAtom[0],
                    independentAtom[1], "${root}/atom-real-seed", []),
                ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), "student-seed-v2",
                "real-seed-rule", "real-seed-rule-concept", "real-seed-skill",
                root, "${root}/exports"))
            @Expect(realSeed.validationLevel, "student_validated")
            @Expect(realExecutor.lanes.contains("rules"), true)
            @Expect(realExecutor.lanes.contains("skills"), true)
            @Expect(realExecutor.projectionHashes.contains(realSeed.rules.hash), true)
            @Expect(realExecutor.projectionHashes.contains(realSeed.skills.hash), true)
            @Expect(parseTeacherContextCandidateSetDirectoryV2(root,
                "${root}/exports/student-seed-v2").validationLevel, "student_validated")

            // R6-T2-NEG: production frozen knowledge cannot execute or trust inline atom/authority input.
            var frozenAtom = ""
            try { _ = FrozenTeacherFailureKnowledgeAdapter().buildIndependent(
                TeacherFailureKnowledgeRequest("frozen", "", independentAtom[0], independentAtom[1],
                    "", [])) }
            catch (e: Exception) { frozenAtom = e.message }
            @Expect(frozenAtom, "failure_knowledge_adapter_invalid")
            var frozenAuthority = ""
            try { _ = FrozenTeacherFailureKnowledgeAdapter().buildIndependent(
                TeacherFailureKnowledgeRequest("frozen", "inline authority", "", independentAtom[1],
                    "", [])) }
            catch (e: Exception) { frozenAuthority = e.message }
            @Expect(frozenAuthority, "failure_knowledge_adapter_invalid")

            // TLA-PIPE-01/02: JSON schema envelopes are not protected content,
            // but an exact frozen-reference payload remains blocked.
            let schemaAuditScope = "{\"schemaVersion\":\"teacher-protected-audit-scope-v1\"," +
                "\"allowedContent\":\"public reusable material\",\"forbiddenContent\":[\"private input\"]}"
            let safeFrozen = FrozenTeacherFailureKnowledgeAdapter().buildIndependent(
                TeacherFailureKnowledgeRequest("frozen", "", "", independentAtom[1], "", [schemaAuditScope]))
            @Expect(safeFrozen.reference.raw, independentAtom[1])
            var frozenLeak = ""
            try { _ = FrozenTeacherFailureKnowledgeAdapter().buildIndependent(
                TeacherFailureKnowledgeRequest("frozen", "", "", independentAtom[1], "", [independentAtom[1]])) }
            catch (e: Exception) { frozenLeak = e.message }
            @Expect(frozenLeak, "protected_asset_combination")
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }

        let internal = s2InternalClassification("all_assets_gap", true, true, true, "multiple_reusable_gaps")
        // TLA-PIPE-03: unrelated lanes cannot pool distant fuzzy grams into
        // one protected window; the exact split-leak case below still fails closed.
        @Expect(auditTeacherAssetCombinationLeakage("abcdefgh unrelated material",
            "ijklmnop separate material", "qrstuvwx independent material",
            ["abcdefghijklmnopqrstuvwx"]).passed, true)
        var leakRejected = ""
        let source = buildTeacherContextSourceManifest("independent_sources", [
            "sha256:${teacherStableHash("official Cangjie Rune docs")}",
            "sha256:${teacherStableHash("non-HumanEval Unicode fixtures")}" ])
        try { _ = buildTeacherIndependentContextSeed(source, "bad-seed",
            "safe rule prefix", "safe skill middle", "protected suffix", "v1",
            protectedArtifacts: ["prefix safe skill middle protected"]) }
        catch (e: Exception) { leakRejected = e.message }
        @Expect(leakRejected, "protected_asset_combination")

        var disagreement = ""
        try { _ = buildTeacherFailureAssets(failure, internal,
            s2InternalClassification("rules_gap", false, false, true, "missing_global_invariant"),
            "safe gap", S2Generator()) }
        catch (e: Exception) { disagreement = e.message }
        @Expect(disagreement, "classification_requires_review")

        // T-OPS-CLI-DEFAULT/T-OPS-CLI-EXPLICIT: defaults preserve add semantics while
        // trusted explicit operation metadata is carried without provider inference.
        let defaultOps = parseTeacherCliOptions(["failure-assets-build"])
        @Expect(defaultOps.ruleOperation, "add")
        @Expect(defaultOps.ruleExpectedOldHash, "")
        @Expect(defaultOps.skillOperation, "add")
        @Expect(defaultOps.skillExpectedOldHash, "")
        let oldHash = "sha256:${String(Array<Rune>(64, repeat: r'a'))}"
        let explicitOps = parseTeacherCliOptions(["failure-assets-build",
            "--rule-asset-id", "existing-rule", "--rule-operation", "replace",
            "--rule-expected-old-hash", oldHash,
            "--skill-asset-id", "existing-skill", "--skill-operation", "replace",
            "--skill-expected-old-hash", oldHash])
        @Expect(explicitOps.ruleAssetId, "existing-rule")
        @Expect(explicitOps.ruleOperation, "replace")
        @Expect(explicitOps.ruleExpectedOldHash, oldHash)
        @Expect(explicitOps.skillAssetId, "existing-skill")
        @Expect(explicitOps.skillOperation, "replace")
        @Expect(explicitOps.skillExpectedOldHash, oldHash)

        let parsedCli = parseTeacherCliOptions(["failure-assets-build", "--failure", "failure.json",
            "--expected-hash", "abc", "--base-context-manifest", "none", "--output-root", "out"])
        @Expect(parsedCli.failurePath, "failure.json")
        @Expect(parsedCli.baseContextManifest, "none")
    }

    // RBM-T-P01/T-OPS-REPLACE-STALE: Rules can exceed the retired 8192 lane cap, while
    // exact replace identity and the remaining lane contracts still fail closed.
    @TestCase public func failureAssetOperationsEnforceBaseAwareBudgetBeforeValidation(): Unit {
        let failure = parseTeacherCompletionFailureInput(teacherReadUtf8File(
            "fixtures/completion_failure_assets/completion-failure-v1-utf8.json").trimAscii())
        let classification = s2InternalClassification(
            "rules_gap", false, false, true, "missing_global_invariant")
        let source = buildTeacherContextSourceManifest("completion_failures",
            ["sha256:${failure.evidenceHash}"])
        let root = "/tmp/teacher-budget-operations-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/exports"), recursive: true)
            Directory.create(Path("${root}/source/sources"), recursive: true)
            Directory.create(Path("${root}/protected"), recursive: true)
            _ = teacherAtomicWrite("${root}/source/source-manifest.json",
                renderTeacherContextSourceManifest(source) + "\n")
            _ = teacherAtomicWrite("${root}/source/sources/completion-failure.json",
                renderTeacherCompletionFailureInput(failure) + "\n")
            _ = teacherAtomicWrite("${root}/protected/completion-failure.json",
                renderTeacherCompletionFailureInput(failure) + "\n")
            let closure = loadTeacherContextSourceClosure(root, "${root}/source", "${root}/protected")
            let basePath = s2BudgetRulesBase(root)
            let base = loadTeacherContextBaseStateV2(root, basePath)
            @Expect(base.rulesVisible.toArray().size, Int64(7916))
            let deltaOverhead = "\n## Budget delta\n\n\n\nTrigger: budget\nScope: global\n".toArray().size
            let generator = S2SizedRuleGenerator(Int64(1345) - deltaOverhead)
            let fixtures = s2FullFixtures("budget-rule")
            let atom = s2AtomBundle(
                "sha256:${String(Array<Rune>(64, repeat: r'4'))}", "humaneval_164_derived")
            let unusedKnowledge = TeacherFailureKnowledgeRequest("unused", "unused", atom[0], atom[1],
                "${root}/unused", closure.protectedArtifacts)

            let missingUnitList = ArrayList<TeacherAssetFixture>()
            for (fixture in fixtures) {
                if (fixture.kind != "unit") { missingUnitList.add(fixture) }
            }
            let missingUnit = missingUnitList.toArray()
            let coverageGenerator = S2CountingGenerator()
            let coverageExecutor = S2CountingFixtureExecutor()
            var coverageDiagnostic = ""
            try { _ = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                classification, classification, "fixture coverage", coverageGenerator,
                missingUnit, fixtures, coverageExecutor, unusedKnowledge,
                ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), closure, base,
                "coverage-missing-unit", "coverage-rule", "coverage-concept", "unused-skill",
                "add", "", "add", "", root, "${root}/exports")) }
            catch (e: Exception) { coverageDiagnostic = e.message }
            @Expect(coverageDiagnostic, "candidate_test_category_count_invalid")
            @Expect(coverageGenerator.calls, Int64(0))
            @Expect(coverageExecutor.calls, Int64(0))
            @Expect(exists(Path("${root}/exports/coverage-missing-unit")), false)

            let addExecutor = S2CountingFixtureExecutor()
            let added = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                classification, classification, "base-aware budget", generator, fixtures, fixtures,
                addExecutor, unusedKnowledge, ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()),
                closure, base, "budget-add-over", "new-budget-rule", "new-budget-concept",
                "unused-skill", "add", "", "add", "", root, "${root}/exports"))
            match (added.candidateSetV2) {
                case Some(candidate) =>
                    @Expect(candidate.rules.visibleContent.toArray().size > 8192, true)
                    @Expect(candidate.rules.visibleContent.toArray().size, Int64(9261))
                case None => @Expect(true, false)
            }
            @Expect(addExecutor.calls, fixtures.size)
            @Expect(exists(Path("${root}/exports/budget-add-over")), true)

            let staleExecutor = S2CountingFixtureExecutor()
            var staleDiagnostic = ""
            try { _ = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                classification, classification, "base-aware budget", generator, fixtures, fixtures,
                staleExecutor, unusedKnowledge, ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()),
                closure, base, "budget-replace-stale", "base-a", "replacement-concept",
                "unused-skill", "replace",
                "sha256:${String(Array<Rune>(64, repeat: r'f'))}", "add", "",
                root, "${root}/exports")) }
            catch (e: Exception) { staleDiagnostic = e.message }
            @Expect(staleDiagnostic, "candidate_replace_hash_mismatch")
            @Expect(staleExecutor.calls, Int64(0))
            @Expect(exists(Path("${root}/exports/budget-replace-stale")), false)

            var baseAHash = ""
            for (asset in base.rulesAssets) { if (asset.assetId == "base-a") { baseAHash = asset.hash } }
            let replaceExecutor = S2CountingFixtureExecutor()
            let replaceGenerator = S2SizedRuleGenerator(100)
            let replaced = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                classification, classification, "base-aware budget", replaceGenerator, fixtures, fixtures,
                replaceExecutor, unusedKnowledge, ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()),
                closure, base, "budget-replace-ok", "base-a", "base-a-concept",
                "unused-skill", "replace", baseAHash, "add", "",
                root, "${root}/exports"))
            match (replaced.candidateSetV2) {
                case Some(candidate) =>
                    @Expect(candidate.rules.count, Int64(2))
                    @Expect(candidate.rules.visibleContent.toArray().size <= 8192, true)
                case None => @Expect(true, false)
            }
            @Expect(replaceExecutor.calls, fixtures.size)
            @Expect(exists(Path("${root}/exports/budget-replace-ok")), true)

            let identities = ArrayList<TeacherContextBaseAssetIdentity>()
            let identityHash = "sha256:${String(Array<Rune>(64, repeat: r'b'))}"
            for (i in 0..17) { identities.add(TeacherContextBaseAssetIdentity(
                "asset-${i}", identityHash, content: "x")) }
            var countDiagnostic = ""
            try { validateTeacherFailureAssetLaneBudget("skills", identities.toArray(), "x") }
            catch (e: Exception) { countDiagnostic = e.message }
            @Expect(countDiagnostic, "candidate_lane_budget_exceeded")
            var skillBudgetDiagnostic = ""
            try { validateTeacherFailureAssetLaneBudget("skills", [identities[0]],
                String(Array<Rune>(24577, repeat: r'x'))) }
            catch (e: Exception) { skillBudgetDiagnostic = e.message }
            @Expect(skillBudgetDiagnostic, "candidate_lane_budget_exceeded")
            validateTeacherFailureAssetLaneBudget("rules", [identities[0]],
                String(Array<Rune>(12557, repeat: r'x')))
            validateTeacherFailureAssetLaneBudget("skills", [identities[0]],
                String(Array<Rune>(24576, repeat: r'x')))
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    // CC2-UT-01/CC2-POS-01/CC2-BND-01: two sibling replacements against the
    // same base are combined into one stable, priority-ordered projection and
    // resealed with one fresh all-category Student execution set.
    @TestCase public func combinesTwoDifferentRuleReplacementsAgainstSameBase(): Unit {
        let failure = parseTeacherCompletionFailureInput(teacherReadUtf8File(
            "fixtures/completion_failure_assets/completion-failure-v1-utf8.json").trimAscii())
        let classification = s2InternalClassification(
            "rules_gap", false, false, true, "missing_global_invariant")
        let source = buildTeacherContextSourceManifest("completion_failures",
            ["sha256:${failure.evidenceHash}"])
        let root = "/tmp/teacher-two-replacements-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/exports"), recursive: true)
            Directory.create(Path("${root}/source/sources"), recursive: true)
            Directory.create(Path("${root}/protected"), recursive: true)
            _ = teacherAtomicWrite("${root}/source/source-manifest.json",
                renderTeacherContextSourceManifest(source) + "\n")
            _ = teacherAtomicWrite("${root}/source/sources/completion-failure.json",
                renderTeacherCompletionFailureInput(failure) + "\n")
            _ = teacherAtomicWrite("${root}/protected/completion-failure.json",
                renderTeacherCompletionFailureInput(failure) + "\n")
            let closure = loadTeacherContextSourceClosure(root, "${root}/source", "${root}/protected")
            let basePath = s2BudgetRulesBase(root)
            let base = loadTeacherContextBaseStateV2(root, basePath)
            let fixtures = s2FullFixtures("two-replace")
            let atom = s2AtomBundle(
                "sha256:${String(Array<Rune>(64, repeat: r'4'))}", "humaneval_164_derived")
            let unusedKnowledge = TeacherFailureKnowledgeRequest("unused", "unused", atom[0], atom[1],
                "${root}/unused", closure.protectedArtifacts)
            var baseAHash = ""; var baseBHash = ""
            for (asset in base.rulesAssets) {
                if (asset.assetId == "base-a") { baseAHash = asset.hash }
                if (asset.assetId == "base-b") { baseBHash = asset.hash }
            }
            let first = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                classification, classification, "replace base a", S2ReplaceBaselineGenerator(),
                fixtures, fixtures, R6CandidateAwareFixtureExecutor(), unusedKnowledge,
                ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), closure, base,
                "replace-base-a", "base-a", "base-a-concept", "unused-skill",
                "replace", baseAHash, "add", "", root, "${root}/exports"))
            let second = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure,
                classification, classification, "replace base b", S2ReplaceBaselineGenerator(),
                fixtures, fixtures, R6CandidateAwareFixtureExecutor(), unusedKnowledge,
                ScaffoldTeacherFailureKnowledgeAdapter(S2AtomExecutor()), closure, base,
                "replace-base-b", "base-b", "base-b-concept", "unused-skill",
                "replace", baseBHash, "add", "", root, "${root}/exports"))
            @Expect(first.candidateSetV2.isSome(), true)
            @Expect(second.candidateSetV2.isSome(), true)
            let executor = R6CandidateAwareFixtureExecutor()
            let combined = combineTeacherContextCandidateSetsV2(
                TeacherContextCandidateCombineRequestV2(root,
                    ["${root}/exports/replace-base-a", "${root}/exports/replace-base-b"],
                    basePath, closure, fixtures, executor, "combined-two-replacements",
                    "${root}/exports"))
            @Expect(combined.rules.count, Int64(2))
            @Expect(combined.rules.visibleContent.contains("追加新约束🙂"), true)
            @Expect(combined.rules.visibleContent.startsWith("# Student Rules\n\n## Base A"), true)
            @Expect(executor.projectionHashes.size, fixtures.size)
            for (hash in executor.projectionHashes) { @Expect(hash, combined.rules.hash) }
            let reloaded = parseTeacherContextCandidateSetDirectoryV2(root,
                "${root}/exports/combined-two-replacements", baseContextRoot: basePath)
            @Expect(reloaded.rules.visibleContent, combined.rules.visibleContent)
            @Expect(reloaded.candidateSetHash, combined.candidateSetHash)
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }
}

private func s2CandidatePart(value:String):String{"${value.toArray().size}:${value}"}

@Test public class FrozenReferenceAuditTest {
    @TestCase public func fref01FrozenProtocolMetadataDoesNotLeakFailureContent(): Unit {
        let failure = parseTeacherCompletionFailureInput(teacherReadUtf8File(
            "fixtures/completion_failure_assets/completion-failure-v1-utf8.json").trimAscii())
        let first = s2InternalClassification("knowledge_gap", true, false, false, "missing_versioned_fact")
        let classification = reconcileTeacherFailureAssetClassifications(first, first)
        let reference = s2AtomBundle("sha256:${String(Array<Rune>(64, repeat: r'4'))}",
            "humaneval_164_derived")[1]
        let protection = renderTeacherCompletionFailureInput(failure)
        let asset = FrozenTeacherFailureKnowledgeAdapter().build(classification,
            TeacherFailureKnowledgeRequest("g-rune", "", "", reference, "", [protection]))
        @Expect(asset.visibleContent, reference + "\n")
        @Expect(asset.files[0].content, reference + "\n")
        let root = "/tmp/teacher-fref-pipeline-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/exports"), recursive: true)
            teacherCopyTree("fixtures/failure_assets_e2e/base-context", "${root}/base-context")
            Directory.create(Path("${root}/source/sources"), recursive: true)
            Directory.create(Path("${root}/protected"), recursive: true)
            _ = teacherAtomicWrite("${root}/source/source-manifest.json",
                renderTeacherContextSourceManifest(buildTeacherContextSourceManifest(
                    "completion_failures", ["sha256:${failure.evidenceHash}"])) + "\n")
            _ = teacherAtomicWrite("${root}/source/sources/failure.json", protection + "\n")
            _ = teacherAtomicWrite("${root}/protected/failure.json", protection + "\n")
            let closure = loadTeacherContextSourceClosure(root, "${root}/source", "${root}/protected")
            let executor = S2CountingFixtureExecutor()
            let base = s2Base(root)
            let candidate = buildTeacherFailureAssets(TeacherFailureAssetBuildRequestV2(failure, first, first,
                "Reusable Rune case fact", S2Generator(), [], [], executor,
                TeacherFailureKnowledgeRequest("", "", "", reference, "", closure.protectedArtifacts),
                FrozenTeacherFailureKnowledgeAdapter(), closure, base, "frozen-only", "unused-rule",
                "unused-concept", "unused-skill", "add", "", "add", "", root, "${root}/exports"))
                .candidateSetV2.getOrThrow()
            @Expect(candidate.knowledge.visibleContent, reference + "\n")
            @Expect(candidate.rules.visibleContent, base.rulesVisible)
            @Expect(candidate.skills.visibleContent, base.skillsVisible)
            @Expect(candidate.validationLevel, "scaffold_contract")
            @Expect(executor.calls, 0)
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }
    @TestCase public func fref02ProtectedVersionRemainsRejected(): Unit {
        let reference = s2AtomBundle("sha256:${String(Array<Rune>(64, repeat: r'4'))}", "independent")[1]
            .replace("cangjie-1.0.0-synthetic", "private_orchid_9527")
        var diagnostic = ""
        try { _ = FrozenTeacherFailureKnowledgeAdapter().buildIndependent(
            TeacherFailureKnowledgeRequest("", "", "", reference, "", ["private_orchid_9527"])) }
        catch (e: Exception) { diagnostic = e.message }
        @Expect(diagnostic, "protected_asset_combination")
    }
    @TestCase public func fref03ProtectedHashRemainsRejected(): Unit {
        let hash = "sha256:${String(Array<Rune>(64, repeat: r'4'))}"
        let reference = s2AtomBundle(hash, "independent")[1]
        var diagnostic = ""
        try { _ = FrozenTeacherFailureKnowledgeAdapter().buildIndependent(
            TeacherFailureKnowledgeRequest("", "", "", reference, "", [hash])) }
        catch (e: Exception) { diagnostic = e.message }
        @Expect(diagnostic, "protected_asset_combination")
    }
    @TestCase public func fref04WholePrivateReferenceRemainsRejected(): Unit {
        let reference = s2AtomBundle("sha256:${String(Array<Rune>(64, repeat: r'4'))}", "independent")[1]
        var diagnostic = ""
        try { _ = FrozenTeacherFailureKnowledgeAdapter().buildIndependent(
            TeacherFailureKnowledgeRequest("", "", "", reference, "", [reference])) }
        catch (e: Exception) { diagnostic = e.message }
        @Expect(diagnostic, "protected_asset_combination")
    }
    @TestCase public func fref05StrictSchemaAndEncodingRemainClosed(): Unit {
        let reference = s2AtomBundle("sha256:${String(Array<Rune>(64, repeat: r'4'))}", "independent")[1]
        for (raw in [reference.replace("\"schemaVersion\"", "\"extra\":\"中文🙂\",\"schemaVersion\""),
            reference.replace("\"independent\"", "\"untrusted\""), "{bad中文🙂"]) {
            var rejected = false
            try { _ = parseTeacherFrozenKnowledgeReference(raw) } catch (_: Exception) { rejected = true }
            @Expect(rejected, true)
        }
        var encodingRejected = false
        try { _ = String.fromUtf8([UInt8(0xff), UInt8(0xfe)]) } catch (_: Exception) { encodingRejected = true }
        @Expect(encodingRejected, true)
    }
    @TestCase public func fref06CrossLanePrivateCombinationRemainsRejected(): Unit {
        let reference = s2AtomBundle("sha256:${String(Array<Rune>(64, repeat: r'4'))}", "independent")[1]
            .replace("cangjie-1.0.0-synthetic", "lantern")
        let privateValue = "violet maple orchard summit lantern"
        let asset = FrozenTeacherFailureKnowledgeAdapter().buildIndependent(
            TeacherFailureKnowledgeRequest("", "", "", reference, "", [privateValue]))
        @Expect(auditTeacherAssetCombinationLeakage("violet maple orchard summit", "",
            asset.auditContent, [privateValue]).passed, false)
    }
    @TestCase public func fref07UnicodeValuesAndCanonicalVisibilityRemainExact(): Unit {
        let longText = String(Array<Rune>(1024, repeat: r'中')) + "🙂"
        let reference = s2AtomBundle("sha256:${String(Array<Rune>(64, repeat: r'4'))}", "independent")[1]
            .replace("cangjie-1.0.0-synthetic", longText)
        let asset = FrozenTeacherFailureKnowledgeAdapter().buildIndependent(
            TeacherFailureKnowledgeRequest("", "", "", reference, "", []))
        @Expect(asset.reference.knowledgeVersion, longText)
        @Expect(asset.visibleContent, reference + "\n")
        @Expect(asset.auditContent.contains(longText), true)
        @Expect(auditTextAgainstProtectedArtifacts("private_orchid_9527", ["private_orchid_9527"]).passed, false)
    }

}
