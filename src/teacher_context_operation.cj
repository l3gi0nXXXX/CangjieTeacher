package cangjie_teacher

import std.collection.*
import std.sort.*
import stdx.encoding.json.*

public class TeacherContextBaseAssetIdentity {
    public let assetId: String
    public let hash: String
    public let content: String
    public let priority: Int64
    public let title: String
    public let conceptId: String
    public let version: String
    public let baselineContent: String
    public let trigger: String
    public let scope: String
    public let applicability: String
    public init(assetId: String, hash: String, content!: String = "", priority!: Int64 = 0,
        title!: String = "", conceptId!: String = "", version!: String = "", baselineContent!: String = "", trigger!: String = "",
        scope!: String = "", applicability!: String = "") {
        this.assetId = assetId; this.hash = hash; this.content = content; this.priority = priority
        this.title = title; this.conceptId = conceptId; this.version = version
        this.baselineContent = baselineContent; this.trigger = trigger
        this.scope = scope; this.applicability = applicability
    }
}

public func applyTeacherContextAssetOperation(baseAssets: Array<TeacherContextBaseAssetIdentity>,
    operation: TeacherContextAssetOperation, content: String, priority!: Int64 = 0,
    replacement!: Option<TeacherContextBaseAssetIdentity> = None): Array<TeacherContextBaseAssetIdentity> {
    _ = renderTeacherContextAssetOperation(operation)
    _ = buildTeacherContextAssetOperation(operation.assetRole, operation.assetId,
        operation.operation, operation.expectedOldHash, operation.newHash, baseAssets)
    if (content.isEmpty()) { throw IllegalArgumentException("candidate_lane_hash_mismatch") }
    let out = ArrayList<TeacherContextBaseAssetIdentity>()
    for (asset in baseAssets) {
        if (asset.assetId != operation.assetId) { out.add(asset) }
    }
    match (replacement) {
        case Some(asset) =>
            if (operation.assetRole != "skills" || asset.assetId != operation.assetId ||
                asset.hash != operation.newHash || asset.content != content ||
                !teacherSkillIdentityMatchesContent(asset)) {
                throw IllegalArgumentException("skill_projection_metadata_invalid")
            }
            out.add(asset)
        case None => out.add(TeacherContextBaseAssetIdentity(operation.assetId, operation.newHash,
            content: content, priority: priority))
    }
    let ids = out.toArray().map({asset: TeacherContextBaseAssetIdentity => asset.assetId}); sort(ids)
    let sorted = ArrayList<TeacherContextBaseAssetIdentity>()
    for (id in ids) { for (asset in out) { if (asset.assetId == id) { sorted.add(asset); break } } }
    sorted.toArray()
}

public func teacherContextAssetProjection(assetRole: String,
    assets: Array<TeacherContextBaseAssetIdentity>,
    skillProjectionPolicy!: String = "full-skill-v1"): String {
    if (!teacherSkillProjectionPolicyValid(skillProjectionPolicy)) {
        throw IllegalArgumentException("skill_projection_policy_invalid")
    }
    if (!["rules", "skills"].contains(assetRole)) { throw IllegalArgumentException("candidate_lane_hash_mismatch") }
    var out = if (assetRole == "rules") { "# Student Rules\n" } else { "" }
    if (assetRole == "rules") {
        var priority: Int64 = 1000
        while (priority >= 0) {
            let ids = ArrayList<String>()
            for (asset in assets) {
                if (asset.priority < 0 || asset.priority > 1000) {
                    throw IllegalArgumentException("candidate_base_composite_mismatch")
                }
                if (asset.priority == priority) { ids.add(asset.assetId) }
            }
            let sortedIds = ids.toArray(); sort(sortedIds)
            for (id in sortedIds) { for (asset in assets) { if (asset.assetId == id) {
                if (asset.content.isEmpty()) { throw IllegalArgumentException("candidate_base_composite_mismatch") }
                out += asset.content; break
            } } }
            priority -= 1
        }
    } else {
        let ids = assets.map({asset: TeacherContextBaseAssetIdentity => asset.assetId}); sort(ids)
        for (id in ids) {
            for (asset in assets) {
                if (asset.assetId == id) {
                    if (asset.content.isEmpty()) { throw IllegalArgumentException("candidate_base_composite_mismatch") }
                    out += if (skillProjectionPolicy == "full-skill-v1") { asset.content }
                        else { renderTeacherProjectedSkill(asset) }; break
                }
            }
        }
    }
    out
}

public class TeacherContextAssetOperation {
    public let assetRole: String
    public let assetId: String
    public let operation: String
    public let expectedOldHash: String
    public let newHash: String
    public let preservationPolicy: String
    public let preservationContractHash: String
    public let preservationReviewHash: String
    public init(assetRole: String, assetId: String, operation: String,
        expectedOldHash: String, newHash: String, preservationPolicy!: String = "",
        preservationContractHash!: String = "", preservationReviewHash!: String = "") {
        this.assetRole = assetRole; this.assetId = assetId; this.operation = operation
        this.expectedOldHash = expectedOldHash; this.newHash = newHash
        this.preservationPolicy = preservationPolicy; this.preservationContractHash = preservationContractHash
        this.preservationReviewHash = preservationReviewHash
    }
}

private func teacherOperationHash(value: String): Bool {
    if (!value.startsWith("sha256:") || value.toRuneArray().size != 71) { return false }
    for (rune in value.toRuneArray()[7..]) {
        if (!((rune >= r'0' && rune <= r'9') || (rune >= r'a' && rune <= r'f'))) { return false }
    }
    true
}

public func buildTeacherContextAssetOperation(assetRole: String, assetId: String,
    requestedOperation: String, expectedOldHash: String, newHash: String,
    baseAssets: Array<TeacherContextBaseAssetIdentity>): TeacherContextAssetOperation {
    if (!["rules", "skills"].contains(assetRole) || !teacherArtifactSafeComponent(assetId) ||
        !["add", "replace"].contains(requestedOperation) || !teacherOperationHash(newHash)) {
        throw IllegalArgumentException("candidate_operation_invalid")
    }
    var found = ""
    for (base in baseAssets) {
        if (!teacherArtifactSafeComponent(base.assetId) || !teacherOperationHash(base.hash)) {
            throw IllegalArgumentException("candidate_base_composite_mismatch")
        }
        if (base.assetId == assetId) {
            if (!found.isEmpty()) { throw IllegalArgumentException("candidate_base_composite_mismatch") }
            found = base.hash
        }
    }
    if (requestedOperation == "add") {
        if (!expectedOldHash.isEmpty() || !found.isEmpty()) {
            throw IllegalArgumentException("candidate_operation_invalid")
        }
    } else if (found.isEmpty() || expectedOldHash != found) {
        throw IllegalArgumentException("candidate_replace_hash_mismatch")
    }
    TeacherContextAssetOperation(assetRole, assetId, requestedOperation, expectedOldHash, newHash)
}

public func renderTeacherContextAssetOperation(value: TeacherContextAssetOperation): String {
    if (!["rules", "skills"].contains(value.assetRole) ||
        !teacherArtifactSafeComponent(value.assetId) || !["add", "replace"].contains(value.operation) ||
        !teacherOperationHash(value.newHash) ||
        (value.operation == "add" && !value.expectedOldHash.isEmpty()) ||
        (value.operation == "replace" && !teacherOperationHash(value.expectedOldHash))) {
        throw IllegalArgumentException("candidate_operation_invalid")
    }
    if (!value.preservationPolicy.isEmpty() || !value.preservationContractHash.isEmpty() ||
        !value.preservationReviewHash.isEmpty()) {
        let skill = value.assetRole == "skills" && value.preservationPolicy == "reviewed-semantic-v1"
        let rule = value.assetRole == "rules" && value.preservationPolicy == "reviewed-rule-semantic-v1"
        if ((!skill && !rule) || value.operation != "replace" ||
            !teacherOperationHash(value.preservationContractHash) || !teacherOperationHash(value.preservationReviewHash)) {
            throw IllegalArgumentException("candidate_operation_invalid")
        }
        let schema = if (rule) { "teacher-context-asset-operation-v3" } else { "teacher-context-asset-operation-v2" }
        return "{\"schemaVersion\":\"${schema}\",\"assetRole\":\"${value.assetRole}\"," +
            "\"assetId\":\"${value.assetId}\",\"operation\":\"replace\"," +
            "\"expectedOldHash\":\"${value.expectedOldHash}\",\"newHash\":\"${value.newHash}\"," +
            "\"preservationPolicy\":\"${value.preservationPolicy}\"," +
            "\"preservationContractHash\":\"${value.preservationContractHash}\"," +
            "\"preservationReviewHash\":\"${value.preservationReviewHash}\"}"
    }
    "{\"schemaVersion\":\"teacher-context-asset-operation-v1\",\"assetRole\":\"${value.assetRole}\"," +
        "\"assetId\":\"${value.assetId}\",\"operation\":\"${value.operation}\"," +
        "\"expectedOldHash\":\"${value.expectedOldHash}\",\"newHash\":\"${value.newHash}\"}"
}

public func parseTeacherContextAssetOperation(raw: String): TeacherContextAssetOperation {
    try {
        let object = JsonValue.fromStr(raw).asObject()
        let schema = teacherPreservationString(object, "schemaVersion")
        let semantic = schema == "teacher-context-asset-operation-v2" || schema == "teacher-context-asset-operation-v3"
        if ((!semantic && schema != "teacher-context-asset-operation-v1") ||
            object.getFields().size != if (semantic) { 9 } else { 6 }) {
            throw IllegalArgumentException("candidate_operation_invalid")
        }
        let value = TeacherContextAssetOperation(teacherPreservationString(object, "assetRole"),
            teacherPreservationString(object, "assetId"), teacherPreservationString(object, "operation"),
            teacherPreservationString(object, "expectedOldHash"), teacherPreservationString(object, "newHash"),
            preservationPolicy: if (semantic) { teacherPreservationString(object, "preservationPolicy") } else { "" },
            preservationContractHash: if (semantic) { teacherPreservationString(object, "preservationContractHash") } else { "" },
            preservationReviewHash: if (semantic) { teacherPreservationString(object, "preservationReviewHash") } else { "" })
        let canonical = renderTeacherContextAssetOperation(value)
        if (semantic && raw != canonical) { throw IllegalArgumentException("candidate_operation_invalid") }
        value
    } catch (_: Exception) { throw IllegalArgumentException("candidate_operation_invalid") }
}
