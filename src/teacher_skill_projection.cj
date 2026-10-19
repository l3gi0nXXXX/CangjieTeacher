package cangjie_teacher

import std.collection.*
import std.sort.*
import stdx.encoding.json.*

public class TeacherStudentSkillProjectionBundle {
    public var ok = false
    public var diagnostic = "skill_bundle_identity_invalid"
    public var bundleVersion = ""
    public var canonicalHash = ""
    public var canonicalJson = ""
    public var artifactContentBytes: Int64 = 0
    public var modelPromptBytes: Int64 = 0
    public var modelPromptHash = ""
    public var prompt = ""
    public var lineage = "independent"
    public var assets: Array<TeacherContextBaseAssetIdentity> = []
    public init() {}
}

public func teacherSkillProjectionPolicyValid(policy: String): Bool {
    policy == "full-skill-v1" || policy == "id-title-applicability-procedure-v1"
}

private func teacherProjectionString(object: JsonObject, key: String): String {
    object.get(key).getOrThrow().asString().getValue()
}
private func teacherProjectionInt(object: JsonObject, key: String): Int64 {
    object.get(key).getOrThrow().asInt().getValue()
}
private func teacherProjectionPart(value: String): String { "${value.toArray().size}:${value}" }
private func teacherProjectionHash(value: String): String { "sha256:${teacherStableHash(value)}" }
private func teacherProjectionEscape(value: String): String {
    value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
        .replace("\r", "\\r").replace("\t", "\\t")
}
private func teacherProjectionHashValid(value: String): Bool {
    let runes = value.toRuneArray()
    if (!value.startsWith("sha256:") || runes.size != 71) { return false }
    for (rune in runes[7..]) {
        if (!((rune >= r'0' && rune <= r'9') || (rune >= r'a' && rune <= r'f'))) { return false }
    }
    true
}

// Metadata is accepted only when it describes the complete canonical artifact.
public func teacherSkillIdentityMatchesContent(asset: TeacherContextBaseAssetIdentity): Bool {
    if (asset.title.isEmpty() || asset.version.isEmpty() || asset.baselineContent.isEmpty() ||
        asset.applicability.isEmpty() || !teacherArtifactSafeComponent(asset.assetId) ||
        !teacherProjectionHashValid(asset.hash)) { return false }
    for ((source, lineage) in [("general_engineering", "independent"), ("teacher_derived", "teacher_derived")]) {
        let full = "---\nname: ${asset.assetId}\nversion: ${asset.version}\nsource: ${source}\n" +
            "lineage: ${lineage}\ncontent-hash: ${asset.hash}\n---\n\n# ${asset.title}\n\n" +
            "Applicability: ${asset.applicability}\n\n${asset.baselineContent}\n"
        if (asset.content == full) { return true }
    }
    false
}

public func teacherContextSkillIdentity(candidate: TeacherSkillCandidate): TeacherContextBaseAssetIdentity {
    let content = renderCandidateSkillExport(candidate)
    TeacherContextBaseAssetIdentity(candidate.skillId, candidate.contentHash, content: content,
        title: candidate.title, version: candidate.version, baselineContent: candidate.procedure,
        applicability: candidate.applicability)
}

public func renderTeacherProjectedSkill(asset: TeacherContextBaseAssetIdentity): String {
    if (!teacherSkillIdentityMatchesContent(asset)) {
        throw IllegalArgumentException("skill_projection_metadata_invalid")
    }
    "## ${asset.assetId}: ${asset.title}\nApplicability: ${asset.applicability}\n\n${asset.baselineContent}\n\n"
}

// This parser consumes only the new protocol. Legacy base parsing stays unchanged.
public func parseTeacherStudentSkillProjectionBundle(bytes: Array<UInt8>): TeacherStudentSkillProjectionBundle {
    let out = TeacherStudentSkillProjectionBundle()
    let raw = try { String.fromUtf8(bytes) } catch (_: Exception) {
        out.diagnostic = "invalid_response_encoding"; return out
    }
    try {
        let object = JsonValue.fromStr(raw).asObject()
        let schema = "ckb-student-skill-bundle-v2"
        let policy = "id-title-applicability-procedure-v1"
        if (object.getFields().size != 9 || teacherProjectionString(object, "schemaVersion") != schema ||
            teacherProjectionString(object, "projectionPolicy") != policy) { return out }
        let version = teacherProjectionString(object, "bundleVersion")
        if (version.isEmpty()) { return out }
        let assets = ArrayList<TeacherContextBaseAssetIdentity>()
        let rows = ArrayList<String>(); let ids = ArrayList<String>()
        var artifactBytes: Int64 = 0
        for (value in object.get("skills").getOrThrow().asArray().getItems()) {
            let row = value.asObject()
            if (row.getFields().size != 11) { return out }
            let fields = ["id", "version", "title", "procedure", "sourceCategory", "applicability",
                "lineage", "skillContentHash", "testEvidenceHash", "candidateContentHash", "content"]
            let values = fields.map({key: String => teacherProjectionString(row, key)})
            let id = values[0]; let lineage = values[6]
            if (!((values[4] == "general_engineering" && lineage == "independent") ||
                (values[4] == "teacher_derived" && lineage == "humaneval_164_derived")) ||
                !teacherProjectionHashValid(values[8])) { return out }
            let identity = teacherJoin([values[0], values[1], values[2], values[3], values[4],
                values[5], values[6], values[8]].map({v: String => teacherProjectionPart(v)}), "")
            let asset = TeacherContextBaseAssetIdentity(id, values[9], content: values[10],
                title: values[2], version: values[1], baselineContent: values[3], applicability: values[5])
            if (teacherProjectionHash(identity) != values[9] ||
                teacherProjectionHash(values[10]) != values[7] || !teacherSkillIdentityMatchesContent(asset) ||
                !teacherSkillCandidateTextSafe(id + "\n" + values[2] + "\n" + values[3] + "\n" + values[5] + "\n" + values[10])) {
                return out
            }
            if (lineage == "humaneval_164_derived") { out.lineage = lineage }
            var canonical = "{"
            for (i in 0..fields.size) {
                if (i > 0) { canonical += "," }
                canonical += "\"${fields[i]}\":\"${teacherProjectionEscape(values[i])}\""
            }
            rows.add(canonical + "}"); ids.add(id); assets.add(asset)
            artifactBytes += Int64(values[10].toArray().size)
        }
        let sorted = ids.toArray(); sort(sorted)
        if (ids.isEmpty() || ids.size > 16 || ids.toArray() != sorted ||
            HashSet<String>(sorted).size != sorted.size) { return out }
        let prompt = teacherJoin(assets.toArray().map({a: TeacherContextBaseAssetIdentity => renderTeacherProjectedSkill(a)}), "")
        let promptBytes = Int64(prompt.toArray().size); let promptHash = teacherProjectionHash(prompt)
        let body = "[${teacherJoin(rows.toArray(), ",")}]"
        let seed = teacherJoin([schema, version, ids.size.toString(), artifactBytes.toString(), policy,
            promptBytes.toString(), promptHash, body].map({v: String => teacherProjectionPart(v)}), "")
        let hash = teacherProjectionHash(seed)
        let canonical = "{\"schemaVersion\":\"${schema}\",\"bundleVersion\":\"${teacherProjectionEscape(version)}\"," +
            "\"skillCount\":${ids.size},\"artifactContentBytes\":${artifactBytes},\"projectionPolicy\":\"${policy}\"," +
            "\"modelPromptBytes\":${promptBytes},\"modelPromptHash\":\"${promptHash}\",\"skills\":${body},\"canonicalHash\":\"${hash}\"}"
        if (promptBytes > 24576 || raw != canonical + "\n" ||
            teacherProjectionInt(object, "skillCount") != ids.size ||
            teacherProjectionInt(object, "artifactContentBytes") != artifactBytes ||
            teacherProjectionInt(object, "modelPromptBytes") != promptBytes ||
            teacherProjectionString(object, "modelPromptHash") != promptHash ||
            teacherProjectionString(object, "canonicalHash") != hash) { return out }
        out.bundleVersion = version; out.canonicalHash = hash; out.canonicalJson = canonical
        out.artifactContentBytes = artifactBytes; out.modelPromptBytes = promptBytes
        out.modelPromptHash = promptHash; out.prompt = prompt; out.assets = assets.toArray()
        out.ok = true; out.diagnostic = "ok"; out
    } catch (_: Exception) { out.diagnostic = "malformed_json"; out }
}

public func resolveTeacherSkillProjectionPolicy(basePolicy: String, requested: String): String {
    let policy = if (requested.isEmpty()) { basePolicy } else { requested }
    if (!teacherSkillProjectionPolicyValid(basePolicy) || !teacherSkillProjectionPolicyValid(policy) ||
        (basePolicy != "full-skill-v1" && policy != basePolicy)) {
        throw IllegalArgumentException("skill_projection_policy_invalid")
    }
    policy
}
