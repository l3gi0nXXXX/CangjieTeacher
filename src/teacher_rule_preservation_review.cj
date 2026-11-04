package cangjie_teacher

import std.collection.*
import std.fs.*
import std.sort.*
import std.time.*
import stdx.encoding.json.*

private func teacherRuleReviewSortedIds(values: Array<String>): Array<String> {
    try { teacherPreservationSortedIds(values) }
    catch (_: IllegalArgumentException) { throw IllegalArgumentException("rule_preservation_review_invalid") }
}

public class TeacherRulePreservationWitness {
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

public class TeacherRulePreservationReview {
    public let draftHash: String
    public let proposal: String
    public let proposalHash: String
    public let newContentHash: String
    public let bodyHash: String
    public let contractHash: String
    public let fixtureEvidenceHash: String
    public let executionEvidenceHash: String
    public let modelViewHash: String
    public let reviewer: String
    public let reviewedAtUtc: String
    public let obligations: Array<TeacherRulePreservationWitness>
    public init(draftHash: String, proposal: String, proposalHash: String, newContentHash: String,
        bodyHash: String, contractHash: String, fixtureEvidenceHash: String,
        executionEvidenceHash: String, modelViewHash: String, reviewer: String, reviewedAtUtc: String, obligations: Array<TeacherRulePreservationWitness>) {
        this.draftHash = draftHash; this.proposal = proposal; this.proposalHash = proposalHash
        this.newContentHash = newContentHash; this.bodyHash = bodyHash
        this.contractHash = contractHash; this.fixtureEvidenceHash = fixtureEvidenceHash
        this.executionEvidenceHash = executionEvidenceHash; this.modelViewHash = modelViewHash
        this.reviewer = reviewer; this.reviewedAtUtc = reviewedAtUtc; this.obligations = obligations
    }
}

func teacherRuleReviewWitnessesFromObject(object: JsonObject): Array<TeacherRulePreservationWitness> {
    let out = ArrayList<TeacherRulePreservationWitness>()
    for (item in object.get("obligations").getOrThrow().asArray().getItems()) {
        let row = item.asObject()
        if (row.getFields().size != 5) { throw IllegalArgumentException("rule_preservation_review_invalid") }
        out.add(TeacherRulePreservationWitness(teacherPreservationString(row, "obligationId"),
            teacherPreservationString(row, "status"), row.get("runeStart").getOrThrow().asInt().getValue(),
            row.get("runeCount").getOrThrow().asInt().getValue(), teacherPreservationString(row, "quote")))
    }
    out.toArray()
}

func teacherRuleReviewRenderWitnesses(values: Array<TeacherRulePreservationWitness>): String {
    let ids = teacherRuleReviewSortedIds(values.map({row => row.obligationId}))
    if (ids.size > 64) { throw IllegalArgumentException("rule_preservation_review_invalid") }
    let rows = ArrayList<String>()
    for (id in ids) { for (row in values) { if (row.obligationId == id) {
        if (row.status != "retained" || row.runeStart < 0 || row.runeCount < 1 ||
            !teacherPreservationText(row.evidenceQuote, maxBytes: 24576)) {
            throw IllegalArgumentException("rule_preservation_review_invalid")
        }
        rows.add("{\"obligationId\":${teacherPreservationJson(id)},\"status\":\"retained\"," +
            "\"runeStart\":${row.runeStart},\"runeCount\":${row.runeCount},\"quote\":${teacherPreservationJson(row.evidenceQuote)}}")
    } } }
    "[${teacherJoin(rows.toArray(), ",")}]"
}

public func renderTeacherRulePreservationReview(value: TeacherRulePreservationReview): String {
    for (hash in [value.draftHash, value.proposalHash, value.newContentHash, value.bodyHash,
        value.contractHash, value.fixtureEvidenceHash, value.executionEvidenceHash, value.modelViewHash]) {
        if (!teacherPreservationHash(hash)) { throw IllegalArgumentException("rule_preservation_review_invalid") }
    }
    if (!teacherArtifactSafeComponent(value.reviewer) || value.reviewedAtUtc.toRuneArray().size != 20 ||
        !value.reviewedAtUtc.endsWith("Z") || value.proposal.toArray().size > 32768) {
        throw IllegalArgumentException("rule_preservation_review_invalid")
    }
    try { _ = DateTime.parse(value.reviewedAtUtc) }
    catch (_: Exception) { throw IllegalArgumentException("rule_preservation_review_invalid") }
    let raw = "{\"schemaVersion\":\"teacher-rule-preservation-review-v1\",\"draftHash\":${teacherPreservationJson(value.draftHash)}," +
        "\"proposal\":${teacherPreservationJson(value.proposal)},\"proposalHash\":${teacherPreservationJson(value.proposalHash)}," +
        "\"newContentHash\":${teacherPreservationJson(value.newContentHash)},\"bodyHash\":${teacherPreservationJson(value.bodyHash)}," +
        "\"contractHash\":${teacherPreservationJson(value.contractHash)},\"fixtureEvidenceHash\":${teacherPreservationJson(value.fixtureEvidenceHash)}," +
        "\"executionEvidenceHash\":${teacherPreservationJson(value.executionEvidenceHash)},\"modelViewHash\":${teacherPreservationJson(value.modelViewHash)}," +
        "\"reviewer\":${teacherPreservationJson(value.reviewer)},\"reviewedAtUtc\":${teacherPreservationJson(value.reviewedAtUtc)}," +
        "\"obligations\":${teacherRuleReviewRenderWitnesses(value.obligations)}}"
    if (raw.toArray().size > 131072) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
    raw
}

public func parseTeacherRulePreservationReview(raw: String): TeacherRulePreservationReview {
    if (raw.toArray().size > 131072) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
    try {
        let object = JsonValue.fromStr(raw).asObject()
        if (object.getFields().size != 13 || teacherPreservationString(object, "schemaVersion") !=
            "teacher-rule-preservation-review-v1") { throw IllegalArgumentException("rule_preservation_review_invalid") }
        let value = TeacherRulePreservationReview(teacherPreservationString(object, "draftHash"),
            teacherPreservationString(object, "proposal"), teacherPreservationString(object, "proposalHash"),
            teacherPreservationString(object, "newContentHash"), teacherPreservationString(object, "bodyHash"),
            teacherPreservationString(object, "contractHash"), teacherPreservationString(object, "fixtureEvidenceHash"),
            teacherPreservationString(object, "executionEvidenceHash"), teacherPreservationString(object, "modelViewHash"),
            teacherPreservationString(object, "reviewer"), teacherPreservationString(object, "reviewedAtUtc"),
            teacherRuleReviewWitnessesFromObject(object))
        if (raw != renderTeacherRulePreservationReview(value)) { throw IllegalArgumentException("rule_preservation_review_invalid") }
        value
    } catch (e: IllegalArgumentException) {
        if (e.message.startsWith("rule_preservation_")) { throw e }
        throw IllegalArgumentException("malformed_json")
    } catch (_: Exception) { throw IllegalArgumentException("malformed_json") }
}

// Quote positions use Rune counts. Check subtraction before adding untrusted
// counts, so neither a byte split nor an Int64 overflow can escape this boundary.
public func validateTeacherRulePreservationReview(value: TeacherRulePreservationReview,
    contract: TeacherRulePreservationContract, body: String, newContentHash: String,
    fixtureEvidenceHash: String, executionEvidenceHash: String, modelViewHash: String, draftHash!: String = ""): Unit {
    _ = renderTeacherRulePreservationReview(value)
    if (value.contractHash != teacherRulePreservationContractHash(contract) ||
        value.bodyHash != "sha256:${teacherStableHash(body)}" ||
        value.newContentHash != newContentHash || value.fixtureEvidenceHash != fixtureEvidenceHash ||
        value.executionEvidenceHash != executionEvidenceHash || value.modelViewHash != modelViewHash ||
        (!draftHash.isEmpty() && value.draftHash != draftHash)) {
        throw IllegalArgumentException("rule_preservation_review_mismatch")
    }
    let proposal = parseTeacherFailureAssetGenerationResponseBoundedForPreservation(value.proposal)
    if (proposal.lane != "rules" || proposal.content != body || proposal.proposalHash != value.proposalHash) {
        throw IllegalArgumentException("rule_preservation_review_mismatch")
    }
    let ids = teacherRuleReviewSortedIds(contract.obligations.map({row => row.obligationId}))
    if (ids != teacherRuleReviewSortedIds(value.obligations.map({row => row.obligationId}))) {
        throw IllegalArgumentException("rule_preservation_coverage_mismatch")
    }
    let runes = body.toRuneArray()
    for (row in value.obligations) {
        if (row.runeStart > runes.size || row.runeCount > runes.size - row.runeStart ||
            String(runes[row.runeStart..row.runeStart + row.runeCount]) != row.evidenceQuote) {
            throw IllegalArgumentException("rule_preservation_quote_mismatch")
        }
    }
}

func teacherValidateRulePreservationFiles(files: Array<TeacherArtifactFile>, id: String,
    operation: TeacherContextAssetOperation, candidate: JsonObject, base: TeacherContextBaseStateV2, modelViewHash: String): Unit {
    let contractRaw = teacherRuleDraftFile(files, "${id}/preservation-contract.json")
    let reviewRaw = teacherRuleDraftFile(files, "${id}/preservation-review.json")
    if (contractRaw != contractRaw.trimAscii() + "\n" || reviewRaw != reviewRaw.trimAscii() + "\n" ||
        operation.preservationContractHash != "sha256:${teacherStableHash(contractRaw.trimAscii())}" ||
        operation.preservationReviewHash != "sha256:${teacherStableHash(reviewRaw.trimAscii())}") {
        throw IllegalArgumentException("rule_preservation_review_mismatch")
    }
    let contract = parseTeacherRulePreservationContract(contractRaw.trimAscii())
    let review = parseTeacherRulePreservationReview(reviewRaw.trimAscii())
    let baseline = buildTeacherFailureAssetReplaceBaseline("rules", id, operation.expectedOldHash, base.rulesAssets)
    validateTeacherRulePreservationContract(contract, baseline, base.compositeHash,
        teacherRuleDraftFixtureIds(files, id))
    if (teacherPreservationString(candidate, "title") != baseline.title ||
        teacherPreservationString(candidate, "scope") != baseline.scope ||
        teacherPreservationString(candidate, "trigger") != baseline.trigger ||
        candidate.get("priority").getOrThrow().asInt().getValue() != baseline.priority ||
        teacherPreservationString(candidate, "conceptId") != baseline.conceptId) {
        throw IllegalArgumentException("candidate_replace_preservation_invalid")
    }
    let proposal = parseTeacherFailureAssetGenerationResponseBoundedForPreservation(review.proposal)
    if (proposal.content != teacherPreservationString(candidate, "body") || proposal.title != baseline.title || proposal.scope != baseline.scope || proposal.trigger != baseline.trigger || proposal.priority != baseline.priority) {
        throw IllegalArgumentException("candidate_replace_preservation_invalid")
    }
    validateTeacherRulePreservationReview(review, contract, teacherPreservationString(candidate, "body"),
        teacherPreservationString(candidate, "canonicalHash"), teacherRulePreservationFixtureHash(files, id),
        teacherRulePreservationExecutionHash(files, id), modelViewHash)
}

public func parseTeacherRulePreservationWitnesses(raw: String): Array<TeacherRulePreservationWitness> {
    if (raw.toArray().size > 131072) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
    try {
        let object = JsonValue.fromStr(raw).asObject()
        if (object.getFields().size != 2 || teacherPreservationString(object, "schemaVersion") !=
            "teacher-rule-preservation-witnesses-v1") { throw IllegalArgumentException("rule_preservation_review_invalid") }
        let rows = teacherRuleReviewWitnessesFromObject(object)
        if (raw != "{\"schemaVersion\":\"teacher-rule-preservation-witnesses-v1\",\"obligations\":" +
            teacherRuleReviewRenderWitnesses(rows) + "}") { throw IllegalArgumentException("rule_preservation_review_invalid") }
        rows
    } catch (e: IllegalArgumentException) {
        if (e.message.startsWith("rule_preservation_")) { throw e }
        throw IllegalArgumentException("malformed_json")
    } catch (_: Exception) { throw IllegalArgumentException("malformed_json") }
}

private func teacherRuleReviewCheckSource(draft: TeacherRuleSemanticDraft, allowedRoot: String,
    sourceRoot: String, protectedRoot: String, baseContextRoot: String): Unit {
    let base = loadTeacherContextBaseStateV2(allowedRoot, baseContextRoot)
    let closure = bindTeacherContextSourceClosureToBase(loadTeacherContextSourceClosure(allowedRoot,
        sourceRoot, protectedRoot), base.closureBindings)
    let candidate = draft.candidate
    if (base.compositeHash != candidate.baseCompositeHash ||
        closure.manifest.sourceManifestHash != candidate.sourceEvidenceManifestHash ||
        closure.sourceClosureHash != candidate.sourceClosureHash ||
        closure.protectedClosureHash != candidate.protectedClosureHash) {
        throw IllegalArgumentException("rule_preservation_source_mismatch")
    }
}

public func writeTeacherRulePreservationReview(allowedRoot: String, draftRoot: String,
    baseContextRoot: String, expectedDraftHash: String, witnesses: Array<TeacherRulePreservationWitness>,
    reviewer: String, reviewedAtUtc: String, outputPath: String): String {
    let draft = readTeacherRuleSemanticDraft(allowedRoot, draftRoot, baseContextRoot, expectedDraftHash)
    let contract = draft.generationRequest.rulePreservationContract.getOrThrow()
    let manifest = JsonValue.fromStr(teacherRuleDraftFile(draft.candidate.rules.files,
        "${contract.assetId}/candidate-manifest.json").trimAscii()).asObject()
    let review = TeacherRulePreservationReview(draft.draftHash, renderTeacherFailureAssetGenerationResponse(draft.proposal),
        draft.proposal.proposalHash, teacherPreservationString(manifest, "canonicalHash"),
        "sha256:${teacherStableHash(draft.proposal.content)}", teacherRulePreservationContractHash(contract),
        teacherRulePreservationFixtureHash(draft.candidate.rules.files, contract.assetId),
        teacherRulePreservationExecutionHash(draft.candidate.rules.files, contract.assetId), draft.candidate.rules.hash,
        reviewer, reviewedAtUtc, witnesses)
    validateTeacherRulePreservationReview(review, contract, draft.proposal.content,
        review.newContentHash, review.fixtureEvidenceHash,
        teacherRulePreservationExecutionHash(draft.candidate.rules.files, contract.assetId), draft.candidate.rules.hash,
        draftHash: draft.draftHash)
    let raw = renderTeacherRulePreservationReview(review)
    let path = Path(outputPath)
    let parent = if (path.parent.toString() == allowedRoot.trimEnd('/')) {
        teacherCanonicalArtifactRoot(allowedRoot)
    } else { teacherResolveArtifactInput(allowedRoot, path.parent.toString(), directory: true) }
    let leaf = path.fileName
    if (!leaf.endsWith(".json") || !teacherArtifactSafeComponent(String(leaf.toRuneArray()[..leaf.toRuneArray().size - 5]))) {
        throw IllegalArgumentException("artifact_output_invalid")
    }
    for (entry in Directory.readFrom(Path(parent))) {
        if (entry.name == leaf) { throw IllegalArgumentException("rule_preservation_output_exists") }
    }
    let stage = teacherArtifactStagePath(parent, "preservation-review", teacherStableHash(raw))
    if (exists(Path(stage))) { throw IllegalArgumentException("artifact_stage_invalid") }
    var created = false
    try {
        Directory.create(Path(stage), recursive: false); created = true
        _ = teacherAtomicWrite("${stage}/review.json", raw + "\n")
        _ = parseTeacherRulePreservationReview(teacherReadUtf8File("${stage}/review.json").trimAscii())
        _ = readTeacherRuleSemanticDraft(allowedRoot, draftRoot, baseContextRoot, expectedDraftHash)
        rename(Path("${stage}/review.json"), to: Path(parent).join(leaf), overwrite: false)
    } finally {
        if (created) { try { teacherRemoveCreatedArtifactStage(parent, stage) } catch (_: Exception) {} }
    }
    raw
}

// File-only finalization: no generator, executor or model transport is accepted.
// Ordinary candidate approval remains a separate operation on the final hash.
public func finalizeTeacherRuleSemanticDraft(allowedRoot: String, draftRoot: String,
    baseContextRoot: String, expectedDraftHash: String, reviewPath: String, expectedReviewHash: String,
    sourceRoot: String, protectedRoot: String, outputRoot: String): TeacherContextCandidateSetV2 {
    let draft = readTeacherRuleSemanticDraft(allowedRoot, draftRoot, baseContextRoot, expectedDraftHash)
    let base = loadTeacherContextBaseStateV2(allowedRoot, baseContextRoot)
    teacherRuleReviewCheckSource(draft, allowedRoot, sourceRoot, protectedRoot, baseContextRoot)
    let reviewDisk = teacherRuleDraftRead(allowedRoot, reviewPath)
    let reviewRaw = reviewDisk.trimAscii()
    if (reviewDisk != reviewRaw + "\n" || "sha256:${teacherStableHash(reviewRaw)}" != expectedReviewHash) {
        throw IllegalArgumentException("rule_preservation_review_mismatch")
    }
    let review = parseTeacherRulePreservationReview(reviewRaw)
    let contract = draft.generationRequest.rulePreservationContract.getOrThrow()
    let manifest = JsonValue.fromStr(teacherRuleDraftFile(draft.candidate.rules.files,
        "${contract.assetId}/candidate-manifest.json").trimAscii()).asObject()
    validateTeacherRulePreservationReview(review, contract, draft.proposal.content,
        teacherPreservationString(manifest, "canonicalHash"), teacherRulePreservationFixtureHash(draft.candidate.rules.files, contract.assetId),
        teacherRulePreservationExecutionHash(draft.candidate.rules.files, contract.assetId), draft.candidate.rules.hash,
        draftHash: draft.draftHash)
    if (review.proposal != renderTeacherFailureAssetGenerationResponse(draft.proposal)) {
        throw IllegalArgumentException("rule_preservation_review_mismatch")
    }
    let id = contract.assetId
    let files = ArrayList<TeacherArtifactFile>()
    for (file in draft.candidate.rules.files) {
        if (file.path != "${id}/operation.json") { files.add(file) }
    }
    let operation = TeacherContextAssetOperation("rules", id, "replace", contract.expectedOldHash,
        review.newContentHash, preservationPolicy: "reviewed-rule-semantic-v1",
        preservationContractHash: teacherRulePreservationContractHash(contract), preservationReviewHash: expectedReviewHash)
    files.add(TeacherArtifactFile("${id}/operation.json", renderTeacherContextAssetOperation(operation) + "\n"))
    files.add(TeacherArtifactFile("${id}/preservation-contract.json", renderTeacherRulePreservationContract(contract) + "\n"))
    files.add(TeacherArtifactFile("${id}/preservation-review.json", reviewDisk))
    let candidate = teacherRebindRuleCandidateFilesV2(draft.candidate, files.toArray(), base)
    let output = teacherResolveArtifactInput(allowedRoot, outputRoot, directory: true)
    if (exists(Path(output).join(candidate.candidateSetId))) { throw IllegalArgumentException("rule_preservation_output_exists") }
    _ = readTeacherRuleSemanticDraft(allowedRoot, draftRoot, baseContextRoot, expectedDraftHash)
    if (teacherRuleDraftRead(allowedRoot, reviewPath) != reviewDisk) {
        throw IllegalArgumentException("rule_preservation_review_mismatch")
    }
    teacherRuleReviewCheckSource(draft, allowedRoot, sourceRoot, protectedRoot, baseContextRoot)
    _ = exportTeacherContextCandidateSetV2(candidate, allowedRoot, outputRoot, baseContextRoot: baseContextRoot)
    candidate
}

public func renderTeacherRulePreservationOutput(action: String, hash: String, json: Bool): String {
    if (!["draft", "review", "finalize"].contains(action) || !teacherPreservationHash(hash)) {
        throw IllegalArgumentException("rule_preservation_artifact_invalid")
    }
    if (json) { return "{\"ok\":true,\"action\":\"${action}\",\"artifactHash\":\"${hash}\"}" }
    if (action == "draft") { return "Rule replacement draft ready; preservation review required." }
    if (action == "review") { return "Rule preservation review sealed; finalization required." }
    "Rule replacement finalized; normal candidate approval required."
}

func teacherRulePreservationExecutionHash(files: Array<TeacherArtifactFile>, id: String): String {
    let executions = ArrayList<TeacherArtifactFile>()
    for (file in files) {
        if (file.path.startsWith("${id}/tests/")) { executions.add(file) }
    }
    if (executions.isEmpty()) { throw IllegalArgumentException("rule_preservation_fixture_mismatch") }
    teacherContextLaneTreeHashV2(executions.toArray())
}

func teacherRulePreservationFixtureHash(files: Array<TeacherArtifactFile>, id: String): String {
    let fixtures = ArrayList<TeacherArtifactFile>()
    for (file in files) {
        if (file.path.startsWith("${id}/tests/") && file.path.endsWith("/fixture.json")) { fixtures.add(file) }
    }
    if (fixtures.isEmpty()) { throw IllegalArgumentException("rule_preservation_fixture_mismatch") }
    teacherContextLaneTreeHashV2(fixtures.toArray())
}

public func parseTeacherRulePreservationReviewBytes(bytes: Array<UInt8>): TeacherRulePreservationReview {
    if (bytes.size > 131072) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
    let raw = try { String.fromUtf8(bytes) } catch (_: Exception) { throw IllegalArgumentException("invalid_response_encoding") }
    parseTeacherRulePreservationReview(raw)
}
