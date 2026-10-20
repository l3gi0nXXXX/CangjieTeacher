package cangjie_teacher

import std.collection.*
import std.fs.*
import std.sort.*
import std.time.*
import stdx.encoding.json.*

public class TeacherSkillPreservationWitness {
    public let obligationId: String
    public let status: String
    public let runeStart: Int64
    public let runeCount: Int64
    public let evidenceQuote: String
    public init(obligationId: String, status: String, runeStart: Int64, runeCount: Int64, evidenceQuote: String) {
        this.obligationId = obligationId; this.status = status
        this.runeStart = runeStart; this.runeCount = runeCount; this.evidenceQuote = evidenceQuote
    }
}

public class TeacherSkillPreservationReview {
    public let draftHash: String
    public let proposal: String
    public let proposalHash: String
    public let newContentHash: String
    public let procedureHash: String
    public let contractHash: String
    public let fixtureEvidenceHash: String
    public let executionEvidenceHash: String
    public let modelViewHash: String
    public let reviewer: String
    public let reviewedAtUtc: String
    public let obligations: Array<TeacherSkillPreservationWitness>
    public init(draftHash: String, proposal: String, proposalHash: String, newContentHash: String,
        procedureHash: String, contractHash: String, fixtureEvidenceHash: String,
        executionEvidenceHash: String, modelViewHash: String, reviewer: String, reviewedAtUtc: String, obligations: Array<TeacherSkillPreservationWitness>) {
        this.draftHash = draftHash; this.proposal = proposal; this.proposalHash = proposalHash
        this.newContentHash = newContentHash; this.procedureHash = procedureHash
        this.contractHash = contractHash; this.fixtureEvidenceHash = fixtureEvidenceHash
        this.executionEvidenceHash = executionEvidenceHash; this.modelViewHash = modelViewHash
        this.reviewer = reviewer; this.reviewedAtUtc = reviewedAtUtc; this.obligations = obligations
    }
}

func teacherPreservationWitnessesFromObject(object: JsonObject): Array<TeacherSkillPreservationWitness> {
    let out = ArrayList<TeacherSkillPreservationWitness>()
    for (item in object.get("obligations").getOrThrow().asArray().getItems()) {
        let row = item.asObject()
        if (row.getFields().size != 5) { throw IllegalArgumentException("skill_preservation_review_invalid") }
        out.add(TeacherSkillPreservationWitness(teacherPreservationString(row, "obligationId"),
            teacherPreservationString(row, "status"), row.get("runeStart").getOrThrow().asInt().getValue(),
            row.get("runeCount").getOrThrow().asInt().getValue(), teacherPreservationString(row, "quote")))
    }
    out.toArray()
}

func teacherPreservationRenderWitnesses(values: Array<TeacherSkillPreservationWitness>): String {
    let ids = teacherPreservationSortedIds(values.map({row => row.obligationId}))
    if (ids.size > 64) { throw IllegalArgumentException("skill_preservation_review_invalid") }
    let rows = ArrayList<String>()
    for (id in ids) { for (row in values) { if (row.obligationId == id) {
        if (row.status != "retained" || row.runeStart < 0 || row.runeCount < 1 ||
            !teacherPreservationText(row.evidenceQuote, maxBytes: 24576)) {
            throw IllegalArgumentException("skill_preservation_review_invalid")
        }
        rows.add("{\"obligationId\":${teacherPreservationJson(id)},\"status\":\"retained\"," +
            "\"runeStart\":${row.runeStart},\"runeCount\":${row.runeCount},\"quote\":${teacherPreservationJson(row.evidenceQuote)}}")
    } } }
    "[${teacherJoin(rows.toArray(), ",")}]"
}

public func renderTeacherSkillPreservationReview(value: TeacherSkillPreservationReview): String {
    for (hash in [value.draftHash, value.proposalHash, value.newContentHash, value.procedureHash,
        value.contractHash, value.fixtureEvidenceHash, value.executionEvidenceHash, value.modelViewHash]) {
        if (!teacherPreservationHash(hash)) { throw IllegalArgumentException("skill_preservation_review_invalid") }
    }
    if (!teacherArtifactSafeComponent(value.reviewer) || value.reviewedAtUtc.toRuneArray().size != 20 ||
        !value.reviewedAtUtc.endsWith("Z") || value.proposal.toArray().size > 32768) {
        throw IllegalArgumentException("skill_preservation_review_invalid")
    }
    try { _ = DateTime.parse(value.reviewedAtUtc) }
    catch (_: Exception) { throw IllegalArgumentException("skill_preservation_review_invalid") }
    let raw = "{\"schemaVersion\":\"teacher-skill-preservation-review-v1\",\"draftHash\":${teacherPreservationJson(value.draftHash)}," +
        "\"proposal\":${teacherPreservationJson(value.proposal)},\"proposalHash\":${teacherPreservationJson(value.proposalHash)}," +
        "\"newContentHash\":${teacherPreservationJson(value.newContentHash)},\"procedureHash\":${teacherPreservationJson(value.procedureHash)}," +
        "\"contractHash\":${teacherPreservationJson(value.contractHash)},\"fixtureEvidenceHash\":${teacherPreservationJson(value.fixtureEvidenceHash)}," +
        "\"executionEvidenceHash\":${teacherPreservationJson(value.executionEvidenceHash)},\"modelViewHash\":${teacherPreservationJson(value.modelViewHash)}," +
        "\"reviewer\":${teacherPreservationJson(value.reviewer)},\"reviewedAtUtc\":${teacherPreservationJson(value.reviewedAtUtc)}," +
        "\"obligations\":${teacherPreservationRenderWitnesses(value.obligations)}}"
    if (raw.toArray().size > 131072) { throw IllegalArgumentException("skill_preservation_payload_too_large") }
    raw
}

public func parseTeacherSkillPreservationReview(raw: String): TeacherSkillPreservationReview {
    if (raw.toArray().size > 131072) { throw IllegalArgumentException("skill_preservation_payload_too_large") }
    try {
        let object = JsonValue.fromStr(raw).asObject()
        if (object.getFields().size != 13 || teacherPreservationString(object, "schemaVersion") !=
            "teacher-skill-preservation-review-v1") { throw IllegalArgumentException("skill_preservation_review_invalid") }
        let value = TeacherSkillPreservationReview(teacherPreservationString(object, "draftHash"),
            teacherPreservationString(object, "proposal"), teacherPreservationString(object, "proposalHash"),
            teacherPreservationString(object, "newContentHash"), teacherPreservationString(object, "procedureHash"),
            teacherPreservationString(object, "contractHash"), teacherPreservationString(object, "fixtureEvidenceHash"),
            teacherPreservationString(object, "executionEvidenceHash"), teacherPreservationString(object, "modelViewHash"),
            teacherPreservationString(object, "reviewer"), teacherPreservationString(object, "reviewedAtUtc"),
            teacherPreservationWitnessesFromObject(object))
        if (raw != renderTeacherSkillPreservationReview(value)) { throw IllegalArgumentException("skill_preservation_review_invalid") }
        value
    } catch (e: IllegalArgumentException) {
        if (e.message.startsWith("skill_preservation_")) { throw e }
        throw IllegalArgumentException("malformed_json")
    } catch (_: Exception) { throw IllegalArgumentException("malformed_json") }
}

// Quote positions use Rune counts. Check subtraction before adding untrusted
// counts, so neither a byte split nor an Int64 overflow can escape this boundary.
public func validateTeacherSkillPreservationReview(value: TeacherSkillPreservationReview,
    contract: TeacherSkillPreservationContract, procedure: String, newContentHash: String,
    fixtureEvidenceHash: String, executionEvidenceHash: String, modelViewHash: String, draftHash!: String = ""): Unit {
    _ = renderTeacherSkillPreservationReview(value)
    if (value.contractHash != teacherSkillPreservationContractHash(contract) ||
        value.procedureHash != "sha256:${teacherStableHash(procedure)}" ||
        value.newContentHash != newContentHash || value.fixtureEvidenceHash != fixtureEvidenceHash ||
        value.executionEvidenceHash != executionEvidenceHash || value.modelViewHash != modelViewHash ||
        (!draftHash.isEmpty() && value.draftHash != draftHash)) {
        throw IllegalArgumentException("skill_preservation_review_mismatch")
    }
    let proposal = parseTeacherFailureAssetGenerationResponseBoundedForPreservation(value.proposal)
    if (proposal.lane != "skill" || proposal.content != procedure || proposal.proposalHash != value.proposalHash) {
        throw IllegalArgumentException("skill_preservation_review_mismatch")
    }
    let ids = teacherPreservationSortedIds(contract.obligations.map({row => row.obligationId}))
    if (ids != teacherPreservationSortedIds(value.obligations.map({row => row.obligationId}))) {
        throw IllegalArgumentException("skill_preservation_coverage_mismatch")
    }
    let runes = procedure.toRuneArray()
    for (row in value.obligations) {
        if (row.runeStart > runes.size || row.runeCount > runes.size - row.runeStart ||
            String(runes[row.runeStart..row.runeStart + row.runeCount]) != row.evidenceQuote) {
            throw IllegalArgumentException("skill_preservation_quote_mismatch")
        }
    }
}

func teacherPreservationFile(files: Array<TeacherArtifactFile>, path: String): String {
    var found: ?String = None<String>
    for (file in files) { if (file.path == path) {
        if (found.isSome()) { throw IllegalArgumentException("skill_preservation_artifact_invalid") }
        found = Some(file.content)
    } }
    match (found) { case Some(value) => value
        case None => throw IllegalArgumentException("skill_preservation_artifact_invalid") }
}

func teacherPreservationFixtureIds(files: Array<TeacherArtifactFile>, id: String): Array<String> {
    let ids = ArrayList<String>()
    for (file in files) {
        if (file.path.startsWith("${id}/executions/") && file.path.endsWith("/fixture.json")) {
            let object = JsonValue.fromStr(file.content.trimAscii()).asObject()
            ids.add(teacherPreservationString(object, "fixtureId"))
        }
    }
    teacherPreservationSortedIds(ids.toArray())
}

func teacherValidateSkillPreservationFiles(files: Array<TeacherArtifactFile>, id: String,
    operation: TeacherContextAssetOperation, candidate: JsonObject, base: TeacherContextBaseStateV2, modelViewHash: String): Unit {
    let contractRaw = teacherPreservationFile(files, "${id}/preservation-contract.json")
    let reviewRaw = teacherPreservationFile(files, "${id}/preservation-review.json")
    if (contractRaw != contractRaw.trimAscii() + "\n" || reviewRaw != reviewRaw.trimAscii() + "\n" ||
        operation.preservationContractHash != "sha256:${teacherStableHash(contractRaw.trimAscii())}" ||
        operation.preservationReviewHash != "sha256:${teacherStableHash(reviewRaw.trimAscii())}") {
        throw IllegalArgumentException("skill_preservation_review_mismatch")
    }
    let contract = parseTeacherSkillPreservationContract(contractRaw.trimAscii())
    let review = parseTeacherSkillPreservationReview(reviewRaw.trimAscii())
    let baseline = buildTeacherFailureAssetReplaceBaseline("skill", id, operation.expectedOldHash, base.skillsAssets)
    validateTeacherSkillPreservationContract(contract, baseline, base.compositeHash,
        teacherPreservationFixtureIds(files, id))
    if (teacherPreservationString(candidate, "title") != baseline.title ||
        teacherPreservationString(candidate, "applicability") != baseline.applicability) {
        throw IllegalArgumentException("candidate_replace_preservation_invalid")
    }
    let proposal = parseTeacherFailureAssetGenerationResponseBoundedForPreservation(review.proposal)
    if (proposal.title != baseline.title || proposal.scope != baseline.applicability) {
        throw IllegalArgumentException("candidate_replace_preservation_invalid")
    }
    validateTeacherSkillPreservationReview(review, contract, teacherPreservationString(candidate, "procedure"),
        teacherPreservationString(candidate, "candidateContentHash"), teacherPreservationString(candidate, "testEvidenceHash"),
        teacherSkillPreservationExecutionHash(files, id), modelViewHash)
}

public class TeacherSkillSemanticDraft {
    public let generationRequest: TeacherFailureAssetGenerationRequest
    public let proposal: TeacherFailureAssetGenerationResponse
    // Keep fixture evidence inside the review/finalization boundary. A draft
    // must never supply a standard candidate to an external SDK exporter.
    internal let candidate: TeacherContextCandidateSetV2
    public let status: String = "pending_preservation_review"
    public let skillCount: Int64
    public let modelViewHash: String
    public let draftHash: String
    init(generationRequest: TeacherFailureAssetGenerationRequest, proposal: TeacherFailureAssetGenerationResponse,
        candidate: TeacherContextCandidateSetV2, draftHash: String) {
        this.generationRequest = generationRequest; this.proposal = proposal
        this.candidate = candidate; this.skillCount = candidate.skills.count
        this.modelViewHash = candidate.skills.hash; this.draftHash = draftHash
    }
}

private func teacherPreservationAllFiles(candidate: TeacherContextCandidateSetV2): Array<TeacherArtifactFile> {
    let out = ArrayList<TeacherArtifactFile>()
    for ((prefix, files) in [("rules", candidate.rules.files), ("skills", candidate.skills.files),
        ("knowledge", candidate.knowledge.files), ("audit", candidate.auditFiles)]) {
        for (file in files) { out.add(TeacherArtifactFile("${prefix}/${file.path}", file.content)) }
    }
    out.toArray()
}

// Pending evidence uses a distinct schema/hash and is never a normal candidate
// manifest, even if an external consumer unwraps the draft's file array.
private func teacherPreservationDraftCandidateEvidence(candidate: TeacherContextCandidateSetV2): String {
    let canonical = renderTeacherContextCandidateSetManifestV2(candidate)
    let parts = canonical.split(",\"candidateSetHash\":")
    if (parts.size != 2) { throw IllegalArgumentException("skill_preservation_draft_invalid") }
    let schema = if (candidate.skillProjectionPolicy == "full-skill-v1") {
        "teacher-student-context-candidate-set-v2"
    } else { "teacher-student-context-candidate-set-v3" }
    let kind = if (candidate.validationLevel == "student_validated") { "student_completion_non_humaneval" }
        else if (candidate.validationLevel == "scaffold_contract") { "fake_contract" }
        else { throw IllegalArgumentException("skill_preservation_draft_invalid") }
    let prefix = parts[0].replace("\"schemaVersion\":\"${schema}\"",
        "\"schemaVersion\":\"teacher-skill-semantic-evidence-v1\"").replace(
        "\"validationLevel\":\"${candidate.validationLevel}\"", "\"validationLevel\":\"pending_preservation_review\"") +
        ",\"fixtureExecutorKind\":\"${kind}\""
    prefix + ",\"draftEvidenceHash\":\"sha256:${teacherStableHash(prefix + "}")}\"}"
}

private func teacherPreservationParseDraftEvidence(raw: String, rules: Array<TeacherArtifactFile>,
    skills: Array<TeacherArtifactFile>, knowledge: Array<TeacherArtifactFile>, audit: Array<TeacherArtifactFile>,
    base: TeacherContextBaseStateV2): TeacherContextCandidateSetV2 {
    let object = JsonValue.fromStr(raw).asObject()
    if (teacherPreservationString(object, "schemaVersion") != "teacher-skill-semantic-evidence-v1" ||
        teacherPreservationString(object, "validationLevel") != "pending_preservation_review") {
        throw IllegalArgumentException("skill_preservation_draft_invalid")
    }
    let kind = teacherPreservationString(object, "fixtureExecutorKind")
    let level = if (kind == "student_completion_non_humaneval") { "student_validated" }
        else if (kind == "fake_contract") { "scaffold_contract" }
        else { throw IllegalArgumentException("skill_preservation_draft_invalid") }
    let schema = if (object.get("skillProjectionPolicy").isSome()) {
        "teacher-student-context-candidate-set-v3"
    } else { "teacher-student-context-candidate-set-v2" }
    let parts = raw.split(",\"draftEvidenceHash\":")
    let suffix = ",\"fixtureExecutorKind\":\"${kind}\""
    if (parts.size != 2 || !parts[0].endsWith(suffix)) { throw IllegalArgumentException("skill_preservation_draft_invalid") }
    let runes = parts[0].toRuneArray()
    let prefix = String(runes[..runes.size - suffix.toRuneArray().size]).replace(
        "\"schemaVersion\":\"teacher-skill-semantic-evidence-v1\"", "\"schemaVersion\":\"${schema}\"").replace(
        "\"validationLevel\":\"pending_preservation_review\"", "\"validationLevel\":\"${level}\"")
    let canonical = prefix + ",\"candidateSetHash\":\"sha256:${teacherStableHash(prefix + "}")}\"}"
    let candidate = teacherParseContextCandidateFilesV2(canonical, rules, skills, knowledge, audit, Some(base))
    if (raw != teacherPreservationDraftCandidateEvidence(candidate)) { throw IllegalArgumentException("skill_preservation_draft_invalid") }
    candidate
}

private func teacherPreservationDraftRaw(request: TeacherFailureAssetGenerationRequest,
    proposal: TeacherFailureAssetGenerationResponse, candidate: TeacherContextCandidateSetV2): String {
    let files = teacherPreservationAllFiles(candidate)
    let paths = files.map({file => file.path}); sort(paths)
    let rows = ArrayList<String>()
    for (path in paths) {
        rows.add("{\"path\":${teacherPreservationJson(path)},\"content\":${teacherPreservationJson(teacherPreservationFile(files, path))}}")
    }
    let canonical = "{\"schemaVersion\":\"teacher-skill-semantic-draft-v1\",\"status\":\"pending_preservation_review\"," +
        "\"generationRequest\":${teacherPreservationJson(renderTeacherFailureAssetGenerationRequest(request))}," +
        "\"proposal\":${teacherPreservationJson(renderTeacherFailureAssetGenerationResponse(proposal))}," +
        "\"candidateEvidence\":${teacherPreservationJson(teacherPreservationDraftCandidateEvidence(candidate))}," +
        "\"files\":[${teacherJoin(rows.toArray(), ",")}]}"
    if (canonical.toArray().size > 16777216) { throw IllegalArgumentException("skill_preservation_payload_too_large") }
    canonical
}

public func parseTeacherSkillSemanticDraft(raw: String, base: TeacherContextBaseStateV2): TeacherSkillSemanticDraft {
    if (raw.toArray().size > 16777216) { throw IllegalArgumentException("skill_preservation_payload_too_large") }
    try {
        let object = JsonValue.fromStr(raw).asObject()
        if (object.getFields().size != 6 || teacherPreservationString(object, "schemaVersion") !=
            "teacher-skill-semantic-draft-v1" || teacherPreservationString(object, "status") != "pending_preservation_review") {
            throw IllegalArgumentException("skill_preservation_draft_invalid")
        }
        let request = parseTeacherFailureAssetGenerationRequest(teacherPreservationString(object, "generationRequest"))
        if (request.preservationPolicy != "reviewed-semantic-v1") { throw IllegalArgumentException("skill_preservation_policy_invalid") }
        let proposal = parseTeacherFailureAssetGenerationResponseForRequest(teacherPreservationString(object, "proposal"), request)
        let rules = ArrayList<TeacherArtifactFile>(); let skills = ArrayList<TeacherArtifactFile>()
        let knowledge = ArrayList<TeacherArtifactFile>(); let audit = ArrayList<TeacherArtifactFile>()
        let seen = HashSet<String>()
        for (item in object.get("files").getOrThrow().asArray().getItems()) {
            let row = item.asObject()
            if (row.getFields().size != 2) { throw IllegalArgumentException("skill_preservation_draft_invalid") }
            let path = teacherPreservationString(row, "path"); let content = teacherPreservationString(row, "content")
            if (seen.contains(path) || seen.size >= 4096) { throw IllegalArgumentException("skill_preservation_draft_invalid") }
            seen.add(path)
            let parts = path.split("/")
            if (parts.size < 2) { throw IllegalArgumentException("skill_preservation_draft_invalid") }
            let relative = String(path.toRuneArray()[parts[0].toRuneArray().size + 1..])
            let file = TeacherArtifactFile(relative, content)
            match (parts[0]) {
                case "rules" => rules.add(file); case "skills" => skills.add(file)
                case "knowledge" => knowledge.add(file); case "audit" => audit.add(file)
                case _ => throw IllegalArgumentException("skill_preservation_draft_invalid")
            }
        }
        let candidate = teacherPreservationParseDraftEvidence(teacherPreservationString(object, "candidateEvidence"),
            rules.toArray(), skills.toArray(), knowledge.toArray(), audit.toArray(), base)
        if (!candidate.skills.eligible || candidate.rules.eligible || candidate.knowledge.eligible ||
            !["student_validated", "scaffold_contract"].contains(candidate.validationLevel)) {
            throw IllegalArgumentException("skill_preservation_draft_invalid")
        }
        let baseline = request.baseline.getOrThrow(); let contract = request.preservationContract.getOrThrow()
        let id = contract.assetId
        for (file in skills) {
            if (!file.path.startsWith("${id}/")) { throw IllegalArgumentException("skill_preservation_draft_invalid") }
        }
        let actualBaseline = buildTeacherFailureAssetReplaceBaseline("skill", id, contract.expectedOldHash, base.skillsAssets)
        if (renderTeacherFailureAssetReplaceBaseline(baseline) != renderTeacherFailureAssetReplaceBaseline(actualBaseline)) {
            throw IllegalArgumentException("skill_preservation_baseline_mismatch")
        }
        validateTeacherSkillPreservationContract(contract, actualBaseline, base.compositeHash,
            teacherPreservationFixtureIds(skills.toArray(), id))
        let manifest = JsonValue.fromStr(teacherPreservationFile(skills.toArray(), "${id}/candidate-manifest.json").trimAscii()).asObject()
        let operation = parseTeacherContextAssetOperation(teacherPreservationFile(skills.toArray(), "${id}/operation.json").trimAscii())
        if (operation.assetId != id || operation.operation != "replace" || !operation.preservationPolicy.isEmpty() ||
            operation.expectedOldHash != contract.expectedOldHash ||
            proposal.content != teacherPreservationString(manifest, "procedure") ||
            proposal.title != teacherPreservationString(manifest, "title") ||
            proposal.scope != teacherPreservationString(manifest, "applicability")) {
            throw IllegalArgumentException("skill_preservation_draft_invalid")
        }
        if (raw != teacherPreservationDraftRaw(request, proposal, candidate)) {
            throw IllegalArgumentException("skill_preservation_draft_invalid")
        }
        TeacherSkillSemanticDraft(request, proposal, candidate, "sha256:${teacherStableHash(raw)}")
    } catch (e: IllegalArgumentException) {
        if (e.message.startsWith("skill_preservation_") || e.message.startsWith("candidate_") ||
            e.message == "student_validation_identity_mismatch") { throw e }
        throw IllegalArgumentException("skill_preservation_draft_invalid")
    } catch (_: Exception) { throw IllegalArgumentException("skill_preservation_draft_invalid") }
}

func teacherPreservationRead(allowedRoot: String, path: String, maxBytes!: Int64 = 131072): String {
    let input = teacherResolveArtifactInput(allowedRoot, path)
    let bytes = try { File.readFrom(Path(input)) } catch (_: Exception) {
        throw IllegalArgumentException("skill_preservation_artifact_invalid")
    }
    if (bytes.size > maxBytes) { throw IllegalArgumentException("skill_preservation_payload_too_large") }
    try { String.fromUtf8(bytes) } catch (_: Exception) { throw IllegalArgumentException("invalid_response_encoding") }
}

public func readTeacherSkillSemanticDraft(allowedRoot: String, draftRoot: String,
    baseContextRoot: String, expectedHash: String): TeacherSkillSemanticDraft {
    if (!teacherPreservationHash(expectedHash)) { throw IllegalArgumentException("skill_preservation_draft_mismatch") }
    let root = teacherResolveArtifactInput(allowedRoot, draftRoot, directory: true)
    var count: Int64 = 0
    for (entry in Directory.readFrom(Path(root))) {
        if (entry.name != "draft.json" || entry.isSymbolicLink() || !entry.isRegular()) {
            throw IllegalArgumentException("skill_preservation_draft_invalid")
        }
        count += 1
    }
    if (count != 1) { throw IllegalArgumentException("skill_preservation_draft_invalid") }
    // Use preserved lexical paths for path safety, including /tmp on macOS.
    let raw = teacherPreservationRead(allowedRoot, "${draftRoot}/draft.json", maxBytes: 16777216)
    if (raw != raw.trimAscii() + "\n" || "sha256:${teacherStableHash(raw.trimAscii())}" != expectedHash) {
        throw IllegalArgumentException("skill_preservation_draft_mismatch")
    }
    parseTeacherSkillSemanticDraft(raw.trimAscii(), loadTeacherContextBaseStateV2(allowedRoot, baseContextRoot))
}

func writeTeacherSkillSemanticDraft(request: TeacherFailureAssetGenerationRequest,
    proposal: TeacherFailureAssetGenerationResponse, candidate: TeacherContextCandidateSetV2,
    allowedRoot: String, outputRoot: String, base: TeacherContextBaseStateV2): String {
    let raw = teacherPreservationDraftRaw(request, proposal, candidate)
    _ = parseTeacherSkillSemanticDraft(raw, base)
    let output = teacherResolveArtifactInput(allowedRoot, outputRoot, directory: true)
    let target = Path(output).join(candidate.candidateSetId)
    if (exists(target)) { throw IllegalArgumentException("skill_preservation_output_exists") }
    let stage = teacherArtifactStagePath(output, candidate.candidateSetId, teacherStableHash(raw))
    if (exists(Path(stage))) { throw IllegalArgumentException("artifact_stage_invalid") }
    var created = false
    try {
        Directory.create(Path(stage), recursive: false); created = true
        _ = teacherAtomicWrite("${stage}/draft.json", raw + "\n")
        if (teacherReadUtf8File("${stage}/draft.json") != raw + "\n") {
            throw IllegalArgumentException("skill_preservation_draft_mismatch")
        }
        rename(Path(stage), to: target, overwrite: false); created = false
    } catch (e: IllegalArgumentException) { throw e }
    catch (_: Exception) { throw IllegalArgumentException("skill_preservation_artifact_invalid") }
    finally {
        if (created) { try { teacherRemoveCreatedArtifactStage(output, stage) } catch (_: Exception) {} }
    }
    "sha256:${teacherStableHash(raw)}"
}

public func parseTeacherSkillPreservationWitnesses(raw: String): Array<TeacherSkillPreservationWitness> {
    if (raw.toArray().size > 131072) { throw IllegalArgumentException("skill_preservation_payload_too_large") }
    try {
        let object = JsonValue.fromStr(raw).asObject()
        if (object.getFields().size != 2 || teacherPreservationString(object, "schemaVersion") !=
            "teacher-skill-preservation-witnesses-v1") { throw IllegalArgumentException("skill_preservation_review_invalid") }
        let rows = teacherPreservationWitnessesFromObject(object)
        if (raw != "{\"schemaVersion\":\"teacher-skill-preservation-witnesses-v1\",\"obligations\":" +
            teacherPreservationRenderWitnesses(rows) + "}") { throw IllegalArgumentException("skill_preservation_review_invalid") }
        rows
    } catch (e: IllegalArgumentException) {
        if (e.message.startsWith("skill_preservation_")) { throw e }
        throw IllegalArgumentException("malformed_json")
    } catch (_: Exception) { throw IllegalArgumentException("malformed_json") }
}

private func teacherPreservationCheckSource(draft: TeacherSkillSemanticDraft, allowedRoot: String,
    sourceRoot: String, protectedRoot: String, baseContextRoot: String): Unit {
    let base = loadTeacherContextBaseStateV2(allowedRoot, baseContextRoot)
    let closure = bindTeacherContextSourceClosureToBase(loadTeacherContextSourceClosure(allowedRoot,
        sourceRoot, protectedRoot), base.closureBindings)
    let candidate = draft.candidate
    if (base.compositeHash != candidate.baseCompositeHash ||
        closure.manifest.sourceManifestHash != candidate.sourceEvidenceManifestHash ||
        closure.sourceClosureHash != candidate.sourceClosureHash ||
        closure.protectedClosureHash != candidate.protectedClosureHash) {
        throw IllegalArgumentException("skill_preservation_source_mismatch")
    }
}

public func writeTeacherSkillPreservationReview(allowedRoot: String, draftRoot: String,
    baseContextRoot: String, expectedDraftHash: String, witnesses: Array<TeacherSkillPreservationWitness>,
    reviewer: String, reviewedAtUtc: String, outputPath: String): String {
    let draft = readTeacherSkillSemanticDraft(allowedRoot, draftRoot, baseContextRoot, expectedDraftHash)
    let contract = draft.generationRequest.preservationContract.getOrThrow()
    let manifest = JsonValue.fromStr(teacherPreservationFile(draft.candidate.skills.files,
        "${contract.assetId}/candidate-manifest.json").trimAscii()).asObject()
    let review = TeacherSkillPreservationReview(draft.draftHash, renderTeacherFailureAssetGenerationResponse(draft.proposal),
        draft.proposal.proposalHash, teacherPreservationString(manifest, "candidateContentHash"),
        "sha256:${teacherStableHash(draft.proposal.content)}", teacherSkillPreservationContractHash(contract),
        teacherPreservationString(manifest, "testEvidenceHash"),
        teacherSkillPreservationExecutionHash(draft.candidate.skills.files, contract.assetId), draft.candidate.skills.hash,
        reviewer, reviewedAtUtc, witnesses)
    validateTeacherSkillPreservationReview(review, contract, draft.proposal.content,
        review.newContentHash, review.fixtureEvidenceHash,
        teacherSkillPreservationExecutionHash(draft.candidate.skills.files, contract.assetId), draft.candidate.skills.hash,
        draftHash: draft.draftHash)
    let raw = renderTeacherSkillPreservationReview(review)
    let path = Path(outputPath)
    let parent = if (path.parent.toString() == allowedRoot.trimEnd('/')) {
        teacherCanonicalArtifactRoot(allowedRoot)
    } else { teacherResolveArtifactInput(allowedRoot, path.parent.toString(), directory: true) }
    let leaf = path.fileName
    if (!leaf.endsWith(".json") || !teacherArtifactSafeComponent(String(leaf.toRuneArray()[..leaf.toRuneArray().size - 5]))) {
        throw IllegalArgumentException("artifact_output_invalid")
    }
    for (entry in Directory.readFrom(Path(parent))) {
        if (entry.name == leaf) { throw IllegalArgumentException("skill_preservation_output_exists") }
    }
    let stage = teacherArtifactStagePath(parent, "preservation-review", teacherStableHash(raw))
    if (exists(Path(stage))) { throw IllegalArgumentException("artifact_stage_invalid") }
    var created = false
    try {
        Directory.create(Path(stage), recursive: false); created = true
        _ = teacherAtomicWrite("${stage}/review.json", raw + "\n")
        _ = parseTeacherSkillPreservationReview(teacherReadUtf8File("${stage}/review.json").trimAscii())
        _ = readTeacherSkillSemanticDraft(allowedRoot, draftRoot, baseContextRoot, expectedDraftHash)
        rename(Path("${stage}/review.json"), to: Path(parent).join(leaf), overwrite: false)
    } finally {
        if (created) { try { teacherRemoveCreatedArtifactStage(parent, stage) } catch (_: Exception) {} }
    }
    raw
}

// File-only finalization: no generator, executor or model transport is accepted.
// Ordinary candidate approval remains a separate operation on the final hash.
public func finalizeTeacherSkillSemanticDraft(allowedRoot: String, draftRoot: String,
    baseContextRoot: String, expectedDraftHash: String, reviewPath: String, expectedReviewHash: String,
    sourceRoot: String, protectedRoot: String, outputRoot: String): TeacherContextCandidateSetV2 {
    let draft = readTeacherSkillSemanticDraft(allowedRoot, draftRoot, baseContextRoot, expectedDraftHash)
    let base = loadTeacherContextBaseStateV2(allowedRoot, baseContextRoot)
    teacherPreservationCheckSource(draft, allowedRoot, sourceRoot, protectedRoot, baseContextRoot)
    let reviewDisk = teacherPreservationRead(allowedRoot, reviewPath)
    let reviewRaw = reviewDisk.trimAscii()
    if (reviewDisk != reviewRaw + "\n" || "sha256:${teacherStableHash(reviewRaw)}" != expectedReviewHash) {
        throw IllegalArgumentException("skill_preservation_review_mismatch")
    }
    let review = parseTeacherSkillPreservationReview(reviewRaw)
    let contract = draft.generationRequest.preservationContract.getOrThrow()
    validateTeacherSkillPreservationReview(review, contract, draft.proposal.content,
        review.newContentHash, review.fixtureEvidenceHash,
        teacherSkillPreservationExecutionHash(draft.candidate.skills.files, contract.assetId), draft.candidate.skills.hash,
        draftHash: draft.draftHash)
    if (review.proposal != renderTeacherFailureAssetGenerationResponse(draft.proposal)) {
        throw IllegalArgumentException("skill_preservation_review_mismatch")
    }
    let id = contract.assetId
    let files = ArrayList<TeacherArtifactFile>()
    for (file in draft.candidate.skills.files) {
        if (file.path != "${id}/operation.json") { files.add(file) }
    }
    let operation = TeacherContextAssetOperation("skills", id, "replace", contract.expectedOldHash,
        review.newContentHash, preservationPolicy: "reviewed-semantic-v1",
        preservationContractHash: teacherSkillPreservationContractHash(contract), preservationReviewHash: expectedReviewHash)
    files.add(TeacherArtifactFile("${id}/operation.json", renderTeacherContextAssetOperation(operation) + "\n"))
    files.add(TeacherArtifactFile("${id}/preservation-contract.json", renderTeacherSkillPreservationContract(contract) + "\n"))
    files.add(TeacherArtifactFile("${id}/preservation-review.json", reviewDisk))
    let candidate = teacherRebindSkillCandidateFilesV2(draft.candidate, files.toArray(), base)
    let output = teacherResolveArtifactInput(allowedRoot, outputRoot, directory: true)
    if (exists(Path(output).join(candidate.candidateSetId))) { throw IllegalArgumentException("skill_preservation_output_exists") }
    _ = readTeacherSkillSemanticDraft(allowedRoot, draftRoot, baseContextRoot, expectedDraftHash)
    if (teacherPreservationRead(allowedRoot, reviewPath) != reviewDisk) {
        throw IllegalArgumentException("skill_preservation_review_mismatch")
    }
    teacherPreservationCheckSource(draft, allowedRoot, sourceRoot, protectedRoot, baseContextRoot)
    _ = exportTeacherContextCandidateSetV2(candidate, allowedRoot, outputRoot, baseContextRoot: baseContextRoot)
    candidate
}

public func renderTeacherSkillPreservationOutput(action: String, hash: String, json: Bool): String {
    if (!["draft", "review", "finalize"].contains(action) || !teacherPreservationHash(hash)) {
        throw IllegalArgumentException("skill_preservation_artifact_invalid")
    }
    if (json) { return "{\"ok\":true,\"action\":\"${action}\",\"artifactHash\":\"${hash}\"}" }
    if (action == "draft") { return "Skill replacement draft ready; preservation review required." }
    if (action == "review") { return "Skill preservation review sealed; finalization required." }
    "Skill replacement finalized; normal candidate approval required."
}

func teacherSkillPreservationExecutionHash(files: Array<TeacherArtifactFile>, id: String): String {
    let executions = ArrayList<TeacherArtifactFile>()
    for (file in files) {
        if (file.path.startsWith("${id}/executions/")) { executions.add(file) }
    }
    if (executions.isEmpty()) { throw IllegalArgumentException("skill_preservation_fixture_mismatch") }
    teacherContextLaneTreeHashV2(executions.toArray())
}
