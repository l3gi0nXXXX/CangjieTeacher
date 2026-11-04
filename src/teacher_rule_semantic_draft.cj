package cangjie_teacher

import std.collection.*
import std.fs.*
import std.sort.*
import stdx.encoding.json.*

func teacherRuleDraftFile(files: Array<TeacherArtifactFile>, path: String): String {
    var found: ?String = None<String>
    for (file in files) { if (file.path == path) {
        if (found.isSome()) { throw IllegalArgumentException("rule_preservation_artifact_invalid") }
        found = Some(file.content)
    } }
    match (found) { case Some(value) => value
        case None => throw IllegalArgumentException("rule_preservation_artifact_invalid") }
}
func teacherRuleDraftFixtureIds(files: Array<TeacherArtifactFile>, id: String): Array<String> {
    let ids = ArrayList<String>()
    for (file in files) {
        if (file.path.startsWith("${id}/tests/") && file.path.endsWith("/fixture.json")) {
            let object = JsonValue.fromStr(file.content.trimAscii()).asObject()
            ids.add(teacherPreservationString(object, "fixtureId"))
        }
    }
    let values = ids.toArray(); sort(values)
    if (values.isEmpty()) { throw IllegalArgumentException("rule_preservation_fixture_mismatch") }
    values
}

public class TeacherRuleSemanticDraft {
    public let generationRequest: TeacherFailureAssetGenerationRequest
    public let proposal: TeacherFailureAssetGenerationResponse
    // Keep fixture evidence inside the review/finalization boundary. A draft
    // must never supply a standard candidate to an external SDK exporter.
    internal let candidate: TeacherContextCandidateSetV2
    public let status: String = "pending_preservation_review"
    public let ruleCount: Int64
    public let modelViewHash: String
    public let draftHash: String
    init(generationRequest: TeacherFailureAssetGenerationRequest, proposal: TeacherFailureAssetGenerationResponse,
        candidate: TeacherContextCandidateSetV2, draftHash: String) {
        this.generationRequest = generationRequest; this.proposal = proposal
        this.candidate = candidate; this.ruleCount = candidate.rules.count
        this.modelViewHash = candidate.rules.hash; this.draftHash = draftHash
    }
}

private func teacherRuleDraftAllFiles(candidate: TeacherContextCandidateSetV2): Array<TeacherArtifactFile> {
    let out = ArrayList<TeacherArtifactFile>()
    for ((prefix, files) in [("rules", candidate.rules.files), ("skills", candidate.skills.files),
        ("knowledge", candidate.knowledge.files), ("audit", candidate.auditFiles)]) {
        for (file in files) { out.add(TeacherArtifactFile("${prefix}/${file.path}", file.content)) }
    }
    out.toArray()
}

// Pending evidence uses a distinct schema/hash and is never a normal candidate
// manifest, even if an external consumer unwraps the draft's file array.
private func teacherRuleDraftCandidateEvidence(candidate: TeacherContextCandidateSetV2): String {
    let canonical = renderTeacherContextCandidateSetManifestV2(candidate)
    let parts = canonical.split(",\"candidateSetHash\":")
    if (parts.size != 2) { throw IllegalArgumentException("rule_preservation_draft_invalid") }
    let schema = if (candidate.skillProjectionPolicy == "full-skill-v1") {
        "teacher-student-context-candidate-set-v2"
    } else { "teacher-student-context-candidate-set-v3" }
    let kind = if (candidate.validationLevel == "student_validated") { "student_completion_non_humaneval" }
        else if (candidate.validationLevel == "scaffold_contract") { "fake_contract" }
        else { throw IllegalArgumentException("rule_preservation_draft_invalid") }
    let prefix = parts[0].replace("\"schemaVersion\":\"${schema}\"",
        "\"schemaVersion\":\"teacher-rule-semantic-evidence-v1\"").replace(
        "\"validationLevel\":\"${candidate.validationLevel}\"", "\"validationLevel\":\"pending_preservation_review\"") +
        ",\"fixtureExecutorKind\":\"${kind}\""
    prefix + ",\"draftEvidenceHash\":\"sha256:${teacherStableHash(prefix + "}")}\"}"
}

private func teacherRuleDraftParseDraftEvidence(raw: String, rules: Array<TeacherArtifactFile>,
    skills: Array<TeacherArtifactFile>, knowledge: Array<TeacherArtifactFile>, audit: Array<TeacherArtifactFile>,
    base: TeacherContextBaseStateV2): TeacherContextCandidateSetV2 {
    let object = JsonValue.fromStr(raw).asObject()
    if (teacherPreservationString(object, "schemaVersion") != "teacher-rule-semantic-evidence-v1" ||
        teacherPreservationString(object, "validationLevel") != "pending_preservation_review") {
        throw IllegalArgumentException("rule_preservation_draft_invalid")
    }
    let kind = teacherPreservationString(object, "fixtureExecutorKind")
    let level = if (kind == "student_completion_non_humaneval") { "student_validated" }
        else if (kind == "fake_contract") { "scaffold_contract" }
        else { throw IllegalArgumentException("rule_preservation_draft_invalid") }
    let schema = if (object.get("skillProjectionPolicy").isSome()) {
        "teacher-student-context-candidate-set-v3"
    } else { "teacher-student-context-candidate-set-v2" }
    let parts = raw.split(",\"draftEvidenceHash\":")
    let suffix = ",\"fixtureExecutorKind\":\"${kind}\""
    if (parts.size != 2 || !parts[0].endsWith(suffix)) { throw IllegalArgumentException("rule_preservation_draft_invalid") }
    let runes = parts[0].toRuneArray()
    let prefix = String(runes[..runes.size - suffix.toRuneArray().size]).replace(
        "\"schemaVersion\":\"teacher-rule-semantic-evidence-v1\"", "\"schemaVersion\":\"${schema}\"").replace(
        "\"validationLevel\":\"pending_preservation_review\"", "\"validationLevel\":\"${level}\"")
    let canonical = prefix + ",\"candidateSetHash\":\"sha256:${teacherStableHash(prefix + "}")}\"}"
    let candidate = teacherParseContextCandidateFilesV2(canonical, rules, skills, knowledge, audit, Some(base))
    if (raw != teacherRuleDraftCandidateEvidence(candidate)) { throw IllegalArgumentException("rule_preservation_draft_invalid") }
    candidate
}

private func teacherRuleDraftRaw(request: TeacherFailureAssetGenerationRequest,
    proposal: TeacherFailureAssetGenerationResponse, candidate: TeacherContextCandidateSetV2): String {
    let files = teacherRuleDraftAllFiles(candidate)
    let paths = files.map({file => file.path}); sort(paths)
    let rows = ArrayList<String>()
    for (path in paths) {
        rows.add("{\"path\":${teacherPreservationJson(path)},\"content\":${teacherPreservationJson(teacherRuleDraftFile(files, path))}}")
    }
    let canonical = "{\"schemaVersion\":\"teacher-rule-semantic-draft-v1\",\"status\":\"pending_preservation_review\"," +
        "\"generationRequest\":${teacherPreservationJson(renderTeacherFailureAssetGenerationRequest(request))}," +
        "\"proposal\":${teacherPreservationJson(renderTeacherFailureAssetGenerationResponse(proposal))}," +
        "\"candidateEvidence\":${teacherPreservationJson(teacherRuleDraftCandidateEvidence(candidate))}," +
        "\"files\":[${teacherJoin(rows.toArray(), ",")}]}"
    if (canonical.toArray().size > 16777216) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
    canonical
}

public func parseTeacherRuleSemanticDraft(raw: String, base: TeacherContextBaseStateV2): TeacherRuleSemanticDraft {
    if (raw.toArray().size > 16777216) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
    try {
        let object = JsonValue.fromStr(raw).asObject()
        if (object.getFields().size != 6 || teacherPreservationString(object, "schemaVersion") !=
            "teacher-rule-semantic-draft-v1" || teacherPreservationString(object, "status") != "pending_preservation_review") {
            throw IllegalArgumentException("rule_preservation_draft_invalid")
        }
        let request = parseTeacherFailureAssetGenerationRequest(teacherPreservationString(object, "generationRequest"))
        if (request.preservationPolicy != "reviewed-rule-semantic-v1") { throw IllegalArgumentException("rule_preservation_policy_invalid") }
        let proposal = parseTeacherFailureAssetGenerationResponseForRequest(teacherPreservationString(object, "proposal"), request)
        let rules = ArrayList<TeacherArtifactFile>(); let skills = ArrayList<TeacherArtifactFile>()
        let knowledge = ArrayList<TeacherArtifactFile>(); let audit = ArrayList<TeacherArtifactFile>()
        let seen = HashSet<String>()
        for (item in object.get("files").getOrThrow().asArray().getItems()) {
            let row = item.asObject()
            if (row.getFields().size != 2) { throw IllegalArgumentException("rule_preservation_draft_invalid") }
            let path = teacherPreservationString(row, "path"); let content = teacherPreservationString(row, "content")
            if (seen.contains(path) || seen.size >= 4096) { throw IllegalArgumentException("rule_preservation_draft_invalid") }
            seen.add(path)
            let parts = path.split("/")
            if (parts.size < 2) { throw IllegalArgumentException("rule_preservation_draft_invalid") }
            let relative = String(path.toRuneArray()[parts[0].toRuneArray().size + 1..])
            let file = TeacherArtifactFile(relative, content)
            match (parts[0]) {
                case "rules" => rules.add(file); case "skills" => skills.add(file)
                case "knowledge" => knowledge.add(file); case "audit" => audit.add(file)
                case _ => throw IllegalArgumentException("rule_preservation_draft_invalid")
            }
        }
        let candidate = teacherRuleDraftParseDraftEvidence(teacherPreservationString(object, "candidateEvidence"),
            rules.toArray(), skills.toArray(), knowledge.toArray(), audit.toArray(), base)
        if (!candidate.rules.eligible || candidate.skills.eligible || candidate.knowledge.eligible ||
            !["student_validated", "scaffold_contract"].contains(candidate.validationLevel)) {
            throw IllegalArgumentException("rule_preservation_draft_invalid")
        }
        let baseline = request.baseline.getOrThrow(); let contract = request.rulePreservationContract.getOrThrow()
        let id = contract.assetId
        for (file in rules) {
            if (!file.path.startsWith("${id}/")) { throw IllegalArgumentException("rule_preservation_draft_invalid") }
        }
        let actualBaseline = buildTeacherFailureAssetReplaceBaseline("rules", id, contract.expectedOldHash, base.rulesAssets)
        if (renderTeacherFailureAssetReplaceBaseline(baseline) != renderTeacherFailureAssetReplaceBaseline(actualBaseline)) {
            throw IllegalArgumentException("rule_preservation_baseline_mismatch")
        }
        validateTeacherRulePreservationContract(contract, actualBaseline, base.compositeHash,
            teacherRuleDraftFixtureIds(rules.toArray(), id))
        let manifest = JsonValue.fromStr(teacherRuleDraftFile(rules.toArray(), "${id}/candidate-manifest.json").trimAscii()).asObject()
        let operation = parseTeacherContextAssetOperation(teacherRuleDraftFile(rules.toArray(), "${id}/operation.json").trimAscii())
        if (operation.assetId != id || operation.operation != "replace" || !operation.preservationPolicy.isEmpty() ||
            operation.expectedOldHash != contract.expectedOldHash ||
            proposal.content != teacherPreservationString(manifest, "body") ||
            proposal.title != teacherPreservationString(manifest, "title") ||
            proposal.scope != teacherPreservationString(manifest, "scope") ||
            proposal.trigger != teacherPreservationString(manifest, "trigger") ||
            proposal.priority != manifest.get("priority").getOrThrow().asInt().getValue() ||
            teacherPreservationString(manifest, "conceptId") != actualBaseline.conceptId) {
            throw IllegalArgumentException("rule_preservation_draft_invalid")
        }
        if (raw != teacherRuleDraftRaw(request, proposal, candidate)) {
            throw IllegalArgumentException("rule_preservation_draft_invalid")
        }
        TeacherRuleSemanticDraft(request, proposal, candidate, "sha256:${teacherStableHash(raw)}")
    } catch (e: IllegalArgumentException) {
        if (e.message.startsWith("rule_preservation_") || e.message.startsWith("candidate_") ||
            e.message == "student_validation_identity_mismatch") { throw e }
        throw IllegalArgumentException("rule_preservation_draft_invalid")
    } catch (_: Exception) { throw IllegalArgumentException("rule_preservation_draft_invalid") }
}

func teacherRuleDraftRead(allowedRoot: String, path: String, maxBytes!: Int64 = 131072): String {
    let input = teacherResolveArtifactInput(allowedRoot, path)
    let bytes = try { File.readFrom(Path(input)) } catch (_: Exception) {
        throw IllegalArgumentException("rule_preservation_artifact_invalid")
    }
    if (bytes.size > maxBytes) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
    try { String.fromUtf8(bytes) } catch (_: Exception) { throw IllegalArgumentException("invalid_response_encoding") }
}

public func readTeacherRuleSemanticDraft(allowedRoot: String, draftRoot: String,
    baseContextRoot: String, expectedHash: String): TeacherRuleSemanticDraft {
    if (!teacherPreservationHash(expectedHash)) { throw IllegalArgumentException("rule_preservation_draft_mismatch") }
    let root = teacherResolveArtifactInput(allowedRoot, draftRoot, directory: true)
    var count: Int64 = 0
    for (entry in Directory.readFrom(Path(root))) {
        if (entry.name != "draft.json" || entry.isSymbolicLink() || !entry.isRegular()) {
            throw IllegalArgumentException("rule_preservation_draft_invalid")
        }
        count += 1
    }
    if (count != 1) { throw IllegalArgumentException("rule_preservation_draft_invalid") }
    // Use preserved lexical paths for path safety, including /tmp on macOS.
    let raw = teacherRuleDraftRead(allowedRoot, "${draftRoot}/draft.json", maxBytes: 16777216)
    if (raw != raw.trimAscii() + "\n" || "sha256:${teacherStableHash(raw.trimAscii())}" != expectedHash) {
        throw IllegalArgumentException("rule_preservation_draft_mismatch")
    }
    parseTeacherRuleSemanticDraft(raw.trimAscii(), loadTeacherContextBaseStateV2(allowedRoot, baseContextRoot))
}

func writeTeacherRuleSemanticDraft(request: TeacherFailureAssetGenerationRequest,
    proposal: TeacherFailureAssetGenerationResponse, candidate: TeacherContextCandidateSetV2,
    allowedRoot: String, outputRoot: String, base: TeacherContextBaseStateV2): String {
    let raw = teacherRuleDraftRaw(request, proposal, candidate)
    _ = parseTeacherRuleSemanticDraft(raw, base)
    let output = teacherResolveArtifactInput(allowedRoot, outputRoot, directory: true)
    let target = Path(output).join(candidate.candidateSetId)
    if (exists(target)) { throw IllegalArgumentException("rule_preservation_output_exists") }
    let stage = teacherArtifactStagePath(output, candidate.candidateSetId, teacherStableHash(raw))
    if (exists(Path(stage))) { throw IllegalArgumentException("artifact_stage_invalid") }
    var created = false
    try {
        Directory.create(Path(stage), recursive: false); created = true
        _ = teacherAtomicWrite("${stage}/draft.json", raw + "\n")
        if (teacherReadUtf8File("${stage}/draft.json") != raw + "\n") {
            throw IllegalArgumentException("rule_preservation_draft_mismatch")
        }
        rename(Path(stage), to: target, overwrite: false); created = false
    } catch (e: IllegalArgumentException) { throw e }
    catch (_: Exception) { throw IllegalArgumentException("rule_preservation_artifact_invalid") }
    finally {
        if (created) { try { teacherRemoveCreatedArtifactStage(output, stage) } catch (_: Exception) {} }
    }
    "sha256:${teacherStableHash(raw)}"
}

