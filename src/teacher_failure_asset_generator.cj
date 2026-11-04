package cangjie_teacher

import std.collection.*
import std.fs.*
import stdx.encoding.json.*

public class TeacherFailureAssetReplaceBaseline {
    public let lane: String
    public let assetId: String
    public let expectedOldHash: String
    public let title: String
    public let conceptId: String
    public let version: String
    public let content: String
    public let trigger: String
    public let scope: String
    public let applicability: String
    public let priority: Int64
    public let baselineHash: String
    public init(lane: String, assetId: String, expectedOldHash: String, title: String, conceptId: String, version: String,
        content: String, trigger: String, scope: String, applicability: String,
        priority: Int64, baselineHash: String) {
        this.lane = lane; this.assetId = assetId; this.expectedOldHash = expectedOldHash
        this.title = title; this.conceptId = conceptId; this.version = version
        this.content = content; this.trigger = trigger; this.scope = scope
        this.applicability = applicability; this.priority = priority; this.baselineHash = baselineHash
    }
}

public class TeacherFailureAssetGenerationRequest {
    public let failureEvidenceHash: String
    public let classificationEvidenceHash: String
    public let lane: String
    public let gapDescription: String
    public let operation: String
    public let baseline: ?TeacherFailureAssetReplaceBaseline
    public let preservationPolicy: String
    public let preservationContract: ?TeacherSkillPreservationContract
    public let rulePreservationContract: ?TeacherRulePreservationContract
    public init(failureEvidenceHash: String, classificationEvidenceHash: String, lane: String,
        gapDescription: String, operation!: String = "add",
        baseline!: ?TeacherFailureAssetReplaceBaseline = None<TeacherFailureAssetReplaceBaseline>,
        preservationPolicy!: String = "",
        preservationContract!: ?TeacherSkillPreservationContract = None<TeacherSkillPreservationContract>,
        rulePreservationContract!: ?TeacherRulePreservationContract = None<TeacherRulePreservationContract>) {
        this.failureEvidenceHash = failureEvidenceHash
        this.classificationEvidenceHash = classificationEvidenceHash
        this.lane = lane; this.gapDescription = gapDescription; this.operation = operation
        this.baseline = baseline; this.preservationPolicy = preservationPolicy
        this.preservationContract = preservationContract
        this.rulePreservationContract = rulePreservationContract
    }
}

public class TeacherFailureAssetGenerationResponse {
    public let lane: String
    public let title: String
    public let content: String
    public let trigger: String
    public let scope: String
    public let priority: Int64
    public let proposalHash: String
    public init(lane: String, title: String, content: String, trigger: String, scope: String,
        priority: Int64, proposalHash: String) {
        this.lane = lane; this.title = title; this.content = content
        this.trigger = trigger; this.scope = scope; this.priority = priority
        this.proposalHash = proposalHash
    }
}

public interface TeacherFailureAssetGenerator {
    func generate(request: TeacherFailureAssetGenerationRequest): String
}

private func teacherGeneratorExecutable(value: String, expectedHash: String): Bool {
    let path = Path(value)
    if (!path.isAbsolute() || !exists(path) || !expectedHash.startsWith("sha256:")) { return false }
    try {
        !FileInfo(path).isSymbolicLink() && FileInfo(path).isRegular() &&
            canonicalize(path).toString() == value &&
            teacherValidationExecutableHash(value) == expectedHash
    } catch (_: Exception) { false }
}

// The frozen generator adapter receives one canonical sanitized lane request and writes
// one strict proposal response. Provider console output is never treated as evidence.
public class StrictProcessTeacherFailureAssetGenerator <: TeacherFailureAssetGenerator {
    private let executable: String
    private let executableHash: String
    private let workspaceRoot: String
    private let executor: TeacherCommandExecutor
    private let timeoutMillis: Int64
    public init(executable: String, executableHash: String, allowedRoot: String,
        workspaceRoot: String, executor!: TeacherCommandExecutor = NativeTeacherCommandExecutor(),
        timeoutMillis!: Int64 = 600000) {
        if (!teacherGeneratorExecutable(executable, executableHash) || timeoutMillis < 1 ||
            timeoutMillis > 3600000) { throw IllegalArgumentException("candidate_generation_invalid") }
        this.executable = executable; this.executableHash = executableHash
        this.workspaceRoot = teacherResolveArtifactInput(allowedRoot, workspaceRoot, directory: true)
        this.executor = executor; this.timeoutMillis = timeoutMillis
    }
    public func generate(request: TeacherFailureAssetGenerationRequest): String {
        let canonicalRequest = renderTeacherFailureAssetGenerationRequest(request)
        let requestHash = teacherStableHash(canonicalRequest)
        let runRoot = Path(workspaceRoot).join("generation-${request.lane}-${requestHash}")
        if (exists(runRoot)) { throw IllegalArgumentException("candidate_generation_invalid") }
        Directory.create(runRoot, recursive: true)
        let requestPath = runRoot.join("request.json").toString()
        let outputPath = runRoot.join("response.json").toString()
        _ = teacherAtomicWrite(requestPath, canonicalRequest + "\n")
        let result = executor.execute(TeacherCommandSpec(executable,
            ["--request", requestPath, "--output", outputPath], runRoot.toString(),
            env: [("CANGJIE_TEACHER_ADAPTER_EXECUTABLE_HASH", executableHash)],
            timeoutMillis: timeoutMillis))
        if (result.timedOut || result.exitCode != 0 || !exists(Path(outputPath))) {
            throw IllegalArgumentException("candidate_generation_invalid")
        }
        let raw = teacherReadUtf8File(outputPath).trimAscii()
        if (raw.toArray().size > 32768) { throw IllegalArgumentException("candidate_generation_invalid") }
        let parsed = parseTeacherFailureAssetGenerationResponseForRequest(raw, request)
        if (parsed.lane != request.lane || raw != renderTeacherFailureAssetGenerationResponse(parsed)) {
            throw IllegalArgumentException("candidate_generation_invalid")
        }
        raw
    }
}

private func teacherGenerationEscape(value: String): String {
    value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
        .replace("\r", "\\r").replace("\t", "\\t")
}

private func teacherGenerationString(value: JsonObject, name: String): String {
    match (value.get(name)) { case Some(v) => v.asString().getValue(); case None => "" }
}

private func teacherGenerationSafe(value: String): Bool {
    if (value.isEmpty() || value.toArray().size > 8192) { return false }
    let lower = value.toAsciiLower()
    for (marker in ["cj-humaneval-", "caseid", "hidden_test", "expectedoutput", "solution_cj",
        "reference solution", "/users/", "/home/", "/private/", "token=", "password="]) {
        if (lower.contains(marker)) { return false }
    }
    !teacherGenerationCredentialShaped(lower)
}

private func teacherGenerationAssetTextSafe(value: String): Bool {
    if (value.isEmpty() || value.toArray().size > 24576) { return false }
    let lower = value.toAsciiLower()
    for (marker in ["cj-humaneval-", "caseid", "hidden_test", "expectedoutput", "solution_cj",
        "reference solution", "/users/", "/home/", "/private/", "token=", "password="]) {
        if (lower.contains(marker)) { return false }
    }
    !teacherGenerationCredentialShaped(lower)
}

private func teacherGenerationCredentialShaped(lower: String): Bool {
    let compact = lower.replace(" ", "").replace("\t", "").replace("\r", "").replace("\n", "")
    for (marker in ["authorization:", "authorization=", "\"authorization\":",
        "\\\"authorization\\\":"]) {
        if (compact.contains(marker)) { return true }
    }
    lower.contains("bearer ") || lower.contains("bearer\t") || lower.contains("bearer\\t")
}

private func teacherGenerationHash(value: String): Bool {
    let runes = value.toRuneArray()
    if (!value.startsWith("sha256:") || runes.size != 71) { return false }
    for (rune in runes[7..]) {
        if (!((rune >= r'0' && rune <= r'9') || (rune >= r'a' && rune <= r'f'))) { return false }
    }
    true
}

private func teacherGenerationBareHash(value: String): Bool {
    let runes = value.toRuneArray()
    if (runes.size != 64) { return false }
    for (rune in runes) {
        if (!((rune >= r'0' && rune <= r'9') || (rune >= r'a' && rune <= r'f'))) { return false }
    }
    true
}

private func teacherGenerationBaselineEvidence(value: TeacherFailureAssetReplaceBaseline): String {
    "{\"schemaVersion\":\"teacher-failure-asset-replace-baseline-v1\"," +
        "\"lane\":\"${value.lane}\",\"assetId\":\"${teacherGenerationEscape(value.assetId)}\"," +
        "\"expectedOldHash\":\"${value.expectedOldHash}\",\"title\":\"${teacherGenerationEscape(value.title)}\"," +
        "\"conceptId\":\"${teacherGenerationEscape(value.conceptId)}\"," +
        "\"version\":\"${teacherGenerationEscape(value.version)}\"," +
        "\"content\":\"${teacherGenerationEscape(value.content)}\",\"trigger\":\"${teacherGenerationEscape(value.trigger)}\"," +
        "\"scope\":\"${teacherGenerationEscape(value.scope)}\",\"applicability\":\"${teacherGenerationEscape(value.applicability)}\"," +
        "\"priority\":${value.priority}}"
}

public func renderTeacherFailureAssetReplaceBaseline(value: TeacherFailureAssetReplaceBaseline): String {
    let evidence = teacherGenerationBaselineEvidence(value)
    let laneFieldsValid = if (value.lane == "rules") {
        teacherArtifactSafeComponent(value.conceptId) && value.version.isEmpty() &&
            teacherGenerationSafe(value.trigger) && teacherGenerationSafe(value.scope) &&
            value.applicability.isEmpty() && value.priority >= 0 && value.priority <= 1000
    } else {
        value.conceptId.isEmpty() && value.version == "1.0.0" && value.trigger.isEmpty() &&
            value.scope.isEmpty() && teacherGenerationSafe(value.applicability) &&
            value.priority == -1
    }
    if (!["rules", "skill"].contains(value.lane) || !teacherArtifactSafeComponent(value.assetId) ||
        !teacherGenerationHash(value.expectedOldHash) || !teacherGenerationSafe(value.title) ||
        !teacherGenerationAssetTextSafe(value.content) || !laneFieldsValid ||
        value.baselineHash != "sha256:${teacherStableHash(evidence)}") {
        throw IllegalArgumentException("candidate_replace_baseline_invalid")
    }
    let runes = evidence.toRuneArray()
    String(runes[..runes.size - 1]) + ",\"baselineHash\":\"${value.baselineHash}\"}"
}

private func teacherGenerationBaselineFromObject(object: JsonObject): TeacherFailureAssetReplaceBaseline {
    if (object.getFields().size != 13 || teacherGenerationString(object, "schemaVersion") !=
        "teacher-failure-asset-replace-baseline-v1") {
        throw IllegalArgumentException("candidate_replace_baseline_invalid")
    }
    let priority = match (object.get("priority")) {
        case Some(value) => value.asInt().getValue()
        case None => Int64(-2)
    }
    TeacherFailureAssetReplaceBaseline(teacherGenerationString(object, "lane"),
        teacherGenerationString(object, "assetId"), teacherGenerationString(object, "expectedOldHash"),
        teacherGenerationString(object, "title"), teacherGenerationString(object, "conceptId"),
        teacherGenerationString(object, "version"),
        teacherGenerationString(object, "content"),
        teacherGenerationString(object, "trigger"), teacherGenerationString(object, "scope"),
        teacherGenerationString(object, "applicability"), priority,
        teacherGenerationString(object, "baselineHash"))
}

public func buildTeacherFailureAssetReplaceBaseline(lane: String, assetId: String,
    expectedOldHash: String, assets: Array<TeacherContextBaseAssetIdentity>): TeacherFailureAssetReplaceBaseline {
    var found: ?TeacherContextBaseAssetIdentity = None<TeacherContextBaseAssetIdentity>
    for (asset in assets) {
        if (asset.assetId == assetId) {
            match (found) {
                case Some(_) => throw IllegalArgumentException("candidate_base_composite_mismatch")
                case None => found = Some<TeacherContextBaseAssetIdentity>(asset)
            }
        }
    }
    let asset = match (found) {
        case Some(value) => value
        case None => throw IllegalArgumentException("candidate_replace_hash_mismatch")
    }
    if (asset.hash != expectedOldHash) { throw IllegalArgumentException("candidate_replace_hash_mismatch") }
    let provisional = if (lane == "rules") {
        TeacherFailureAssetReplaceBaseline(lane, assetId, expectedOldHash, asset.title, asset.conceptId, "",
            asset.baselineContent, asset.trigger, asset.scope, "", asset.priority, "")
    } else if (lane == "skill") {
        TeacherFailureAssetReplaceBaseline(lane, assetId, expectedOldHash, asset.title, "", asset.version,
            asset.baselineContent, "", "", asset.applicability, -1, "")
    } else { throw IllegalArgumentException("candidate_replace_baseline_invalid") }
    let hash = "sha256:${teacherStableHash(teacherGenerationBaselineEvidence(provisional))}"
    let sealed = TeacherFailureAssetReplaceBaseline(provisional.lane, provisional.assetId,
        provisional.expectedOldHash, provisional.title, provisional.conceptId, provisional.version,
        provisional.content, provisional.trigger,
        provisional.scope, provisional.applicability, provisional.priority, hash)
    _ = renderTeacherFailureAssetReplaceBaseline(sealed)
    sealed
}

public func renderTeacherFailureAssetGenerationRequest(value: TeacherFailureAssetGenerationRequest): String {
    let ruleSemantic = value.rulePreservationContract.isSome() || value.preservationPolicy == "reviewed-rule-semantic-v1"
    let semantic = !value.preservationPolicy.isEmpty() || value.preservationContract.isSome()
    if (ruleSemantic && (value.preservationPolicy != "reviewed-rule-semantic-v1" || value.lane != "rules" ||
        value.operation != "replace" || value.preservationContract.isSome())) {
        throw IllegalArgumentException("rule_preservation_policy_invalid")
    }
    if (!ruleSemantic && semantic && (value.preservationPolicy != "reviewed-semantic-v1" || value.lane != "skill" ||
        value.operation != "replace")) { throw IllegalArgumentException("skill_preservation_policy_invalid") }
    if (!["knowledge", "skill", "rules"].contains(value.lane) ||
        value.failureEvidenceHash.toRuneArray().size != 64 ||
        value.classificationEvidenceHash.toRuneArray().size != 64 ||
        !teacherGenerationSafe(value.gapDescription)) {
        throw IllegalArgumentException("candidate_generation_invalid")
    }
    if (value.operation == "add") {
        match (value.baseline) {
            case Some(_) => throw IllegalArgumentException("candidate_generation_invalid")
            case None => ()
        }
        return "{\"schemaVersion\":\"teacher-failure-asset-generation-request-v1\"," +
        "\"failureEvidenceHash\":\"${value.failureEvidenceHash}\"," +
        "\"classificationEvidenceHash\":\"${value.classificationEvidenceHash}\"," +
        "\"lane\":\"${value.lane}\",\"gapDescription\":\"${teacherGenerationEscape(value.gapDescription)}\"}"
    }
    if (value.operation != "replace") { throw IllegalArgumentException("candidate_generation_invalid") }
    if (!teacherGenerationBareHash(value.failureEvidenceHash) ||
        !teacherGenerationBareHash(value.classificationEvidenceHash)) {
        throw IllegalArgumentException("candidate_generation_invalid")
    }
    let baseline = match (value.baseline) {
        case Some(item) => item
        case None => throw IllegalArgumentException("candidate_replace_baseline_invalid")
    }
    if (baseline.lane != value.lane || value.lane == "knowledge") {
        throw IllegalArgumentException("candidate_replace_baseline_invalid")
    }
    if (ruleSemantic) {
        let contract = match (value.rulePreservationContract) {
            case Some(item) => item
            case None => throw IllegalArgumentException("rule_preservation_contract_invalid")
        }
        validateTeacherRulePreservationContract(contract, baseline, contract.baseCompositeHash, contract.fixtureIds)
        let raw = "{\"schemaVersion\":\"teacher-failure-asset-generation-request-v4\"," +
            "\"failureEvidenceHash\":\"${value.failureEvidenceHash}\"," +
            "\"classificationEvidenceHash\":\"${value.classificationEvidenceHash}\"," +
            "\"lane\":\"rules\",\"gapDescription\":\"${teacherGenerationEscape(value.gapDescription)}\"," +
            "\"operation\":\"replace\",\"baseline\":${renderTeacherFailureAssetReplaceBaseline(baseline)}," +
            "\"preservationPolicy\":\"reviewed-rule-semantic-v1\"," +
            "\"preservationContractHash\":\"${teacherRulePreservationContractHash(contract)}\"," +
            "\"preservationContract\":${renderTeacherRulePreservationContract(contract)}}"
        if (raw.toArray().size > 196608) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
        return raw
    }
    if (semantic) {
        let contract = match (value.preservationContract) {
            case Some(item) => item
            case None => throw IllegalArgumentException("skill_preservation_contract_invalid")
        }
        validateTeacherSkillPreservationContract(contract, baseline, contract.baseCompositeHash, contract.fixtureIds)
        let raw = "{\"schemaVersion\":\"teacher-failure-asset-generation-request-v3\"," +
            "\"failureEvidenceHash\":\"${value.failureEvidenceHash}\"," +
            "\"classificationEvidenceHash\":\"${value.classificationEvidenceHash}\"," +
            "\"lane\":\"skill\",\"gapDescription\":\"${teacherGenerationEscape(value.gapDescription)}\"," +
            "\"operation\":\"replace\",\"baseline\":${renderTeacherFailureAssetReplaceBaseline(baseline)}," +
            "\"preservationPolicy\":\"reviewed-semantic-v1\"," +
            "\"preservationContractHash\":\"${teacherSkillPreservationContractHash(contract)}\"," +
            "\"preservationContract\":${renderTeacherSkillPreservationContract(contract)}}"
        if (raw.toArray().size > 196608) { throw IllegalArgumentException("skill_preservation_payload_too_large") }
        return raw
    }
    let rendered = "{\"schemaVersion\":\"teacher-failure-asset-generation-request-v2\"," +
        "\"failureEvidenceHash\":\"${value.failureEvidenceHash}\"," +
        "\"classificationEvidenceHash\":\"${value.classificationEvidenceHash}\"," +
        "\"lane\":\"${value.lane}\",\"gapDescription\":\"${teacherGenerationEscape(value.gapDescription)}\"," +
        "\"operation\":\"replace\",\"baseline\":${renderTeacherFailureAssetReplaceBaseline(baseline)}}"
    if (rendered.toArray().size > 32768) {
        throw IllegalArgumentException("candidate_generation_invalid")
    }
    rendered
}

public func parseTeacherFailureAssetGenerationRequest(raw: String): TeacherFailureAssetGenerationRequest {
    try {
        let object = JsonValue.fromStr(raw).asObject()
        let schema = teacherGenerationString(object, "schemaVersion")
        let value = if (schema == "teacher-failure-asset-generation-request-v1" &&
            object.getFields().size == 5) {
            TeacherFailureAssetGenerationRequest(teacherGenerationString(object, "failureEvidenceHash"),
                teacherGenerationString(object, "classificationEvidenceHash"),
                teacherGenerationString(object, "lane"), teacherGenerationString(object, "gapDescription"))
        } else if (schema == "teacher-failure-asset-generation-request-v2" &&
            object.getFields().size == 7 && teacherGenerationString(object, "operation") == "replace") {
            let baseline = match (object.get("baseline")) {
                case Some(item) => teacherGenerationBaselineFromObject(item.asObject())
                case None => throw IllegalArgumentException("candidate_replace_baseline_invalid")
            }
            TeacherFailureAssetGenerationRequest(teacherGenerationString(object, "failureEvidenceHash"),
                teacherGenerationString(object, "classificationEvidenceHash"),
                teacherGenerationString(object, "lane"), teacherGenerationString(object, "gapDescription"),
                operation: "replace", baseline: Some<TeacherFailureAssetReplaceBaseline>(baseline))
        } else if (schema == "teacher-failure-asset-generation-request-v3" && object.getFields().size == 10) {
            let baseline = teacherGenerationBaselineFromObject(object.get("baseline").getOrThrow().asObject())
            let contract = teacherSkillPreservationContractFromObject(object.get("preservationContract").getOrThrow().asObject())
            if (teacherGenerationString(object, "preservationContractHash") != teacherSkillPreservationContractHash(contract)) {
                throw IllegalArgumentException("skill_preservation_contract_invalid")
            }
            TeacherFailureAssetGenerationRequest(teacherGenerationString(object, "failureEvidenceHash"),
                teacherGenerationString(object, "classificationEvidenceHash"),
                teacherGenerationString(object, "lane"), teacherGenerationString(object, "gapDescription"),
                operation: teacherGenerationString(object, "operation"),
                baseline: Some<TeacherFailureAssetReplaceBaseline>(baseline),
                preservationPolicy: teacherGenerationString(object, "preservationPolicy"),
                preservationContract: Some<TeacherSkillPreservationContract>(contract))
        } else if (schema == "teacher-failure-asset-generation-request-v4" && object.getFields().size == 10) {
            let baseline = teacherGenerationBaselineFromObject(object.get("baseline").getOrThrow().asObject())
            let contract = teacherRulePreservationContractFromObject(object.get("preservationContract").getOrThrow().asObject())
            if (teacherGenerationString(object, "preservationContractHash") != teacherRulePreservationContractHash(contract)) {
                throw IllegalArgumentException("rule_preservation_contract_invalid")
            }
            TeacherFailureAssetGenerationRequest(teacherGenerationString(object, "failureEvidenceHash"),
                teacherGenerationString(object, "classificationEvidenceHash"), teacherGenerationString(object, "lane"),
                teacherGenerationString(object, "gapDescription"), operation: teacherGenerationString(object, "operation"),
                baseline: Some<TeacherFailureAssetReplaceBaseline>(baseline),
                preservationPolicy: teacherGenerationString(object, "preservationPolicy"),
                rulePreservationContract: Some<TeacherRulePreservationContract>(contract))
        } else { throw IllegalArgumentException("candidate_generation_invalid") }
        if (raw != renderTeacherFailureAssetGenerationRequest(value)) {
            throw IllegalArgumentException("candidate_generation_invalid")
        }
        value
    } catch (e: IllegalArgumentException) { throw e }
    catch (_: Exception) { throw IllegalArgumentException("malformed_json") }
}

private func teacherGenerationEvidence(value: TeacherFailureAssetGenerationResponse): String {
    "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\",\"lane\":\"${value.lane}\"," +
        "\"title\":\"${teacherGenerationEscape(value.title)}\",\"content\":\"${teacherGenerationEscape(value.content)}\"," +
        "\"trigger\":\"${teacherGenerationEscape(value.trigger)}\",\"scope\":\"${teacherGenerationEscape(value.scope)}\"," +
        "\"priority\":${value.priority}}"
}

public func renderTeacherFailureAssetGenerationResponse(value: TeacherFailureAssetGenerationResponse): String {
    let evidence = teacherGenerationEvidence(value)
    if (value.proposalHash != "sha256:${teacherStableHash(evidence)}") {
        throw IllegalArgumentException("candidate_generation_invalid")
    }
    let runes = evidence.toRuneArray()
    String(runes[..runes.size - 1]) + ",\"proposalHash\":\"${value.proposalHash}\"}"
}

private func parseTeacherFailureAssetGenerationResponseBounded(raw: String,
    extendedContent: Bool): TeacherFailureAssetGenerationResponse {
    try {
        let object = JsonValue.fromStr(raw).asObject()
        if (object.getFields().size != 8 ||
            teacherGenerationString(object, "schemaVersion") != "teacher-failure-asset-generation-response-v1") {
            throw IllegalArgumentException("candidate_generation_invalid")
        }
        let priority = match (object.get("priority")) {
            case Some(v) => v.asInt().getValue(); case None => Int64(-1)
        }
        let value = TeacherFailureAssetGenerationResponse(teacherGenerationString(object, "lane"),
            teacherGenerationString(object, "title"), teacherGenerationString(object, "content"),
            teacherGenerationString(object, "trigger"), teacherGenerationString(object, "scope"),
            priority, teacherGenerationString(object, "proposalHash"))
        let contentSafe = if (extendedContent) { teacherGenerationAssetTextSafe(value.content) }
            else { teacherGenerationSafe(value.content) }
        if (!["knowledge", "skill", "rules"].contains(value.lane) || !teacherGenerationSafe(value.title) ||
            !contentSafe || !teacherGenerationSafe(value.trigger) ||
            !teacherGenerationSafe(value.scope) || value.priority < 0 || value.priority > 1000 ||
            raw != renderTeacherFailureAssetGenerationResponse(value)) {
            throw IllegalArgumentException("candidate_generation_invalid")
        }
        value
    } catch (e: IllegalArgumentException) {
        if (e.message == "candidate_generation_invalid") { throw e }
        throw IllegalArgumentException("malformed_json")
    } catch (_: Exception) { throw IllegalArgumentException("malformed_json") }
}

public func parseTeacherFailureAssetGenerationResponse(raw: String): TeacherFailureAssetGenerationResponse {
    parseTeacherFailureAssetGenerationResponseBounded(raw, false)
}

public func parseTeacherFailureAssetGenerationResponseForRequest(raw: String,
    request: TeacherFailureAssetGenerationRequest): TeacherFailureAssetGenerationResponse {
    let value = parseTeacherFailureAssetGenerationResponseBounded(raw, request.operation == "replace")
    if (value.lane != request.lane) { throw IllegalArgumentException("candidate_generation_invalid") }
    validateTeacherFailureAssetReplacement(request, value)
    value
}

public func validateTeacherFailureAssetReplacement(request: TeacherFailureAssetGenerationRequest,
    proposal: TeacherFailureAssetGenerationResponse): Unit {
    _ = renderTeacherFailureAssetGenerationRequest(request)
    if (request.preservationPolicy == "reviewed-rule-semantic-v1") {
        let baseline = request.baseline.getOrThrow()
        if (proposal.lane != "rules" || proposal.title != baseline.title || proposal.trigger != baseline.trigger ||
            proposal.scope != baseline.scope || proposal.priority != baseline.priority || !teacherGenerationAssetTextSafe(proposal.content)) {
            throw IllegalArgumentException("candidate_replace_preservation_invalid")
        }
        return
    }
    if (request.preservationPolicy == "reviewed-semantic-v1") {
        let baseline = request.baseline.getOrThrow()
        if (proposal.lane != "skill" || proposal.title != baseline.title ||
            proposal.scope != baseline.applicability || !teacherGenerationAssetTextSafe(proposal.content)) {
            throw IllegalArgumentException("candidate_replace_preservation_invalid")
        }
        return
    }
    if (request.operation == "add") { return }
    let baseline = match (request.baseline) {
        case Some(value) => value
        case None => throw IllegalArgumentException("candidate_replace_baseline_invalid")
    }
    if (proposal.title != baseline.title ||
        !proposal.content.startsWith(baseline.content + "\n\n") ||
        proposal.content.toArray().size <= baseline.content.toArray().size + 2) {
        throw IllegalArgumentException("candidate_replace_preservation_invalid")
    }
    if ((request.lane == "rules" && (proposal.trigger != baseline.trigger ||
        proposal.scope != baseline.scope || proposal.priority != baseline.priority)) ||
        (request.lane == "skill" && proposal.scope != baseline.applicability)) {
        throw IllegalArgumentException("candidate_replace_preservation_invalid")
    }
}

public func generateTeacherFailureAssetProposals(classification: TeacherFailureAssetClassification,
    gapDescription: String, generator: TeacherFailureAssetGenerator,
    base!: ?TeacherContextBaseStateV2 = None<TeacherContextBaseStateV2>, ruleId!: String = "",
    ruleConceptId!: String = "", ruleOperation!: String = "add", ruleExpectedOldHash!: String = "", skillId!: String = "",
    skillOperation!: String = "add", skillExpectedOldHash!: String = "",
    skillReplacementPolicy!: String = "",
    skillPreservationContract!: ?TeacherSkillPreservationContract = None<TeacherSkillPreservationContract>,
    ruleReplacementPolicy!: String = "",
    rulePreservationContract!: ?TeacherRulePreservationContract = None<TeacherRulePreservationContract>): Array<TeacherFailureAssetGenerationResponse> {
    if (classification.schemaVersion != "ckb-completion-failure-classification-v2") {
        throw IllegalArgumentException("candidate_generation_invalid")
    }
    if (!ruleReplacementPolicy.isEmpty() || rulePreservationContract.isSome()) {
        if (ruleReplacementPolicy != "reviewed-rule-semantic-v1" || ruleOperation != "replace" ||
            !classification.rulesEligible || classification.skillEligible || classification.knowledgeEligible ||
            !skillReplacementPolicy.isEmpty() || skillPreservationContract.isSome()) {
            throw IllegalArgumentException("rule_preservation_policy_invalid")
        }
        let baseValue = match (base) { case Some(item) => item
            case None => throw IllegalArgumentException("rule_preservation_baseline_mismatch") }
        let contract = match (rulePreservationContract) { case Some(item) => item
            case None => throw IllegalArgumentException("rule_preservation_contract_invalid") }
        validateTeacherRulePreservationContract(contract, buildTeacherFailureAssetReplaceBaseline("rules",
            ruleId, ruleExpectedOldHash, baseValue.rulesAssets), baseValue.compositeHash, contract.fixtureIds)
    }
    if (!skillReplacementPolicy.isEmpty() || skillPreservationContract.isSome()) {
        if (skillReplacementPolicy != "reviewed-semantic-v1" || skillOperation != "replace" ||
            !classification.skillEligible || classification.rulesEligible || classification.knowledgeEligible) {
            throw IllegalArgumentException("skill_preservation_policy_invalid")
        }
        let baseValue = match (base) { case Some(item) => item
            case None => throw IllegalArgumentException("skill_preservation_baseline_mismatch") }
        let contract = match (skillPreservationContract) { case Some(item) => item
            case None => throw IllegalArgumentException("skill_preservation_contract_invalid") }
        validateTeacherSkillPreservationContract(contract, buildTeacherFailureAssetReplaceBaseline("skill",
            skillId, skillExpectedOldHash, baseValue.skillsAssets), baseValue.compositeHash, contract.fixtureIds)
    }
    let lanes = ArrayList<String>()
    if (classification.knowledgeEligible) { lanes.add("knowledge") }
    if (classification.skillEligible) { lanes.add("skill") }
    if (classification.rulesEligible) { lanes.add("rules") }
    let results = ArrayList<TeacherFailureAssetGenerationResponse>()
    let contents = HashSet<String>()
    for (lane in lanes) {
        let operation = if (lane == "rules") { ruleOperation }
            else if (lane == "skill") { skillOperation } else { "add" }
        let baseline: ?TeacherFailureAssetReplaceBaseline = if (operation == "replace") {
            let baseValue = match (base) {
                case Some(value) => value
                case None => throw IllegalArgumentException("candidate_replace_baseline_invalid")
            }
            if (lane == "rules") {
                let value = buildTeacherFailureAssetReplaceBaseline(
                    lane, ruleId, ruleExpectedOldHash, baseValue.rulesAssets)
                if (value.conceptId != ruleConceptId) {
                    throw IllegalArgumentException("candidate_replace_baseline_invalid")
                }
                Some<TeacherFailureAssetReplaceBaseline>(value)
            } else if (lane == "skill") {
                Some<TeacherFailureAssetReplaceBaseline>(buildTeacherFailureAssetReplaceBaseline(
                    lane, skillId, skillExpectedOldHash, baseValue.skillsAssets))
            } else { throw IllegalArgumentException("candidate_replace_baseline_invalid") }
        } else { None<TeacherFailureAssetReplaceBaseline> }
        let request = TeacherFailureAssetGenerationRequest(classification.failureEvidenceHash,
            classification.classificationEvidenceHash, lane, gapDescription,
            operation: operation, baseline: baseline,
            preservationPolicy: if (lane == "skill") { skillReplacementPolicy } else if (lane == "rules") { ruleReplacementPolicy } else { "" },
            preservationContract: if (lane == "skill") { skillPreservationContract } else { None<TeacherSkillPreservationContract> },
            rulePreservationContract: if (lane == "rules") { rulePreservationContract } else { None<TeacherRulePreservationContract> })
        _ = renderTeacherFailureAssetGenerationRequest(request)
        let proposal = parseTeacherFailureAssetGenerationResponseForRequest(generator.generate(request), request)
        if (proposal.lane != lane || contents.contains(proposal.content)) {
            throw IllegalArgumentException("candidate_generation_invalid")
        }
        contents.add(proposal.content); results.add(proposal)
    }
    results.toArray()
}

func parseTeacherFailureAssetGenerationResponseBoundedForPreservation(raw: String): TeacherFailureAssetGenerationResponse {
    if (raw.toArray().size > 32768) { throw IllegalArgumentException("candidate_generation_invalid") }
    let proposal = parseTeacherFailureAssetGenerationResponseBounded(raw, true)
    if (raw != renderTeacherFailureAssetGenerationResponse(proposal)) {
        throw IllegalArgumentException("candidate_generation_invalid")
    }
    proposal
}
