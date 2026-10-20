package cangjie_teacher

import std.collection.*
import std.sort.*
import stdx.encoding.json.*

// This contract records reviewer-owned coverage. Hashes and fixtures bind that
// review to one baseline; they do not infer equivalence of natural-language text.
public class TeacherSkillPreservationObligation {
    public let obligationId: String
    public let kind: String
    public let requirement: String
    public let fixtureIds: Array<String>
    public init(obligationId: String, kind: String, requirement: String, fixtureIds: Array<String>) {
        this.obligationId = obligationId; this.kind = kind
        this.requirement = requirement; this.fixtureIds = fixtureIds
    }
}

public class TeacherSkillPreservationContract {
    public let assetId: String
    public let baseCompositeHash: String
    public let expectedOldHash: String
    public let baselineProcedureHash: String
    public let coverageReviewer: String
    public let fullBaselineReviewed: Bool
    public let legacyObligationIds: Array<String>
    public let fixtureIds: Array<String>
    public let obligations: Array<TeacherSkillPreservationObligation>
    public init(assetId: String, baseCompositeHash: String, expectedOldHash: String,
        baselineProcedureHash: String, coverageReviewer: String, fullBaselineReviewed: Bool,
        legacyObligationIds: Array<String>, fixtureIds: Array<String>,
        obligations: Array<TeacherSkillPreservationObligation>) {
        this.assetId = assetId; this.baseCompositeHash = baseCompositeHash
        this.expectedOldHash = expectedOldHash; this.baselineProcedureHash = baselineProcedureHash
        this.coverageReviewer = coverageReviewer; this.fullBaselineReviewed = fullBaselineReviewed
        this.legacyObligationIds = legacyObligationIds; this.fixtureIds = fixtureIds
        this.obligations = obligations
    }
}

func teacherPreservationJson(value: String): String { JsonString(value).toJsonString() }
func teacherPreservationString(value: JsonObject, key: String): String {
    value.get(key).getOrThrow().asString().getValue()
}
func teacherPreservationStrings(value: JsonObject, key: String): Array<String> {
    let out = ArrayList<String>()
    for (item in value.get(key).getOrThrow().asArray().getItems()) { out.add(item.asString().getValue()) }
    out.toArray()
}
func teacherPreservationHash(value: String): Bool {
    let runes = value.toRuneArray()
    if (runes.size != 71 || !value.startsWith("sha256:")) { return false }
    for (rune in runes[7..]) {
        if (!((rune >= r'0' && rune <= r'9') || (rune >= r'a' && rune <= r'f'))) { return false }
    }
    true
}
func teacherPreservationText(value: String, maxBytes!: Int64 = 4096): Bool {
    if (value.trimAscii().isEmpty() || value.toArray().size > maxBytes) { return false }
    let lower = value.toAsciiLower()
    let compact = lower.replace(" ", "").replace("\t", "").replace("\r", "").replace("\n", "")
    for (marker in ["cj-humaneval-", "caseid", "case_id", "hidden_test", "hidden-test",
        "reference solution", "solution_cj", "expectedoutput", "/users/", "/home/", "/private/",
        "token=", "password=", "api_key", "secret="]) {
        if (lower.contains(marker)) { return false }
    }
    !compact.contains("authorization:") && !compact.contains("authorization=") &&
        !compact.contains("\"authorization\":") && !lower.contains("bearer ") && !lower.contains("bearer\t")
}
func teacherPreservationId(value: String): Bool {
    let runes = value.toRuneArray()
    if (runes.isEmpty() || runes.size > 128 || value == "." || value == "..") { return false }
    for (rune in runes) {
        if (!((rune >= r'a' && rune <= r'z') || (rune >= r'A' && rune <= r'Z') ||
            (rune >= r'0' && rune <= r'9') || rune == r'-' || rune == r'_')) { return false }
    }
    true
}
func teacherPreservationSortedIds(values: Array<String>): Array<String> {
    if (values.isEmpty() || values.size > 256) {
        throw IllegalArgumentException("skill_preservation_contract_invalid")
    }
    let ids = values.clone(); sort(ids)
    var previous = ""
    for (id in ids) {
        if (!teacherPreservationId(id) || id == previous) {
            throw IllegalArgumentException("skill_preservation_contract_invalid")
        }
        previous = id
    }
    ids
}
func teacherPreservationJsonIds(values: Array<String>): String {
    "[" + teacherJoin(values.map({item => teacherPreservationJson(item)}), ",") + "]"
}

public func renderTeacherSkillPreservationContract(value: TeacherSkillPreservationContract): String {
    if (!teacherArtifactSafeComponent(value.assetId) ||
        !teacherPreservationHash(value.baseCompositeHash) ||
        !teacherPreservationHash(value.expectedOldHash) ||
        !teacherPreservationHash(value.baselineProcedureHash) ||
        !teacherArtifactSafeComponent(value.coverageReviewer) || !value.fullBaselineReviewed ||
        value.obligations.isEmpty() || value.obligations.size > 64) {
        throw IllegalArgumentException("skill_preservation_contract_invalid")
    }
    let legacy = teacherPreservationSortedIds(value.legacyObligationIds)
    let fixtures = teacherPreservationSortedIds(value.fixtureIds)
    let ids = teacherPreservationSortedIds(value.obligations.map({row => row.obligationId}))
    let rows = ArrayList<String>(); let actualLegacy = ArrayList<String>()
    let usedFixtures = HashSet<String>()
    for (id in ids) { for (row in value.obligations) { if (row.obligationId == id) {
        if (!["legacy", "new"].contains(row.kind) || !teacherPreservationText(row.requirement)) {
            throw IllegalArgumentException("skill_preservation_contract_invalid")
        }
        let rowFixtures = teacherPreservationSortedIds(row.fixtureIds)
        for (fixture in rowFixtures) {
            if (!fixtures.contains(fixture)) { throw IllegalArgumentException("skill_preservation_fixture_mismatch") }
            usedFixtures.add(fixture)
        }
        if (row.kind == "legacy") { actualLegacy.add(id) }
        rows.add("{\"obligationId\":${teacherPreservationJson(id)},\"kind\":${teacherPreservationJson(row.kind)}," +
            "\"requirement\":${teacherPreservationJson(row.requirement)},\"fixtureIds\":${teacherPreservationJsonIds(rowFixtures)}}")
    } } }
    if (actualLegacy.toArray() != legacy || usedFixtures.size != fixtures.size) {
        throw IllegalArgumentException("skill_preservation_contract_invalid")
    }
    let canonical = "{\"schemaVersion\":\"teacher-skill-preservation-contract-v1\",\"assetId\":${teacherPreservationJson(value.assetId)}," +
        "\"baseCompositeHash\":${teacherPreservationJson(value.baseCompositeHash)}," +
        "\"expectedOldHash\":${teacherPreservationJson(value.expectedOldHash)}," +
        "\"baselineProcedureHash\":${teacherPreservationJson(value.baselineProcedureHash)}," +
        "\"coverageReviewer\":${teacherPreservationJson(value.coverageReviewer)},\"fullBaselineReviewed\":true," +
        "\"legacyObligationIds\":${teacherPreservationJsonIds(legacy)}," +
        "\"fixtureIds\":${teacherPreservationJsonIds(fixtures)},\"obligations\":[${teacherJoin(rows.toArray(), ",")}]}"
    if (canonical.toArray().size > 131072) { throw IllegalArgumentException("skill_preservation_payload_too_large") }
    canonical
}

public func parseTeacherSkillPreservationContract(raw: String): TeacherSkillPreservationContract {
    if (raw.toArray().size > 131072) { throw IllegalArgumentException("skill_preservation_payload_too_large") }
    try {
        let value = teacherSkillPreservationContractFromObject(JsonValue.fromStr(raw).asObject())
        if (raw != renderTeacherSkillPreservationContract(value)) {
            throw IllegalArgumentException("skill_preservation_contract_invalid")
        }
        value
    } catch (e: IllegalArgumentException) {
        if (e.message.startsWith("skill_preservation_")) { throw e }
        throw IllegalArgumentException("malformed_json")
    }
    catch (_: Exception) { throw IllegalArgumentException("malformed_json") }
}

func teacherSkillPreservationContractFromObject(object: JsonObject): TeacherSkillPreservationContract {
        if (object.getFields().size != 10 || teacherPreservationString(object, "schemaVersion") !=
            "teacher-skill-preservation-contract-v1") { throw IllegalArgumentException("skill_preservation_contract_invalid") }
        let rows = ArrayList<TeacherSkillPreservationObligation>()
        for (item in object.get("obligations").getOrThrow().asArray().getItems()) {
            let row = item.asObject()
            if (row.getFields().size != 4) { throw IllegalArgumentException("skill_preservation_contract_invalid") }
            rows.add(TeacherSkillPreservationObligation(teacherPreservationString(row, "obligationId"),
                teacherPreservationString(row, "kind"), teacherPreservationString(row, "requirement"),
                teacherPreservationStrings(row, "fixtureIds")))
        }
        return TeacherSkillPreservationContract(teacherPreservationString(object, "assetId"),
            teacherPreservationString(object, "baseCompositeHash"), teacherPreservationString(object, "expectedOldHash"),
            teacherPreservationString(object, "baselineProcedureHash"), teacherPreservationString(object, "coverageReviewer"),
            object.get("fullBaselineReviewed").getOrThrow().asBool().getValue(),
            teacherPreservationStrings(object, "legacyObligationIds"), teacherPreservationStrings(object, "fixtureIds"), rows.toArray())
}

public func teacherSkillPreservationContractHash(value: TeacherSkillPreservationContract): String {
    "sha256:${teacherStableHash(renderTeacherSkillPreservationContract(value))}"
}

public func validateTeacherSkillPreservationContract(value: TeacherSkillPreservationContract,
    baseline: TeacherFailureAssetReplaceBaseline, baseCompositeHash: String,
    fixtureIds: Array<String>, requiredLegacyIds!: Array<String> = []): Unit {
    _ = renderTeacherSkillPreservationContract(value)
    if (baseline.lane != "skill" || value.assetId != baseline.assetId ||
        value.expectedOldHash != baseline.expectedOldHash || value.baseCompositeHash != baseCompositeHash ||
        value.baselineProcedureHash != "sha256:${teacherStableHash(baseline.content)}") {
        throw IllegalArgumentException("skill_preservation_baseline_mismatch")
    }
    if (teacherPreservationSortedIds(fixtureIds) != teacherPreservationSortedIds(value.fixtureIds)) {
        throw IllegalArgumentException("skill_preservation_fixture_mismatch")
    }
    if (!requiredLegacyIds.isEmpty() && teacherPreservationSortedIds(requiredLegacyIds) !=
        teacherPreservationSortedIds(value.legacyObligationIds)) {
        throw IllegalArgumentException("skill_preservation_coverage_mismatch")
    }
}

public func parseTeacherSkillPreservationContractBytes(bytes: Array<UInt8>): TeacherSkillPreservationContract {
    if (bytes.size > 131072) { throw IllegalArgumentException("skill_preservation_payload_too_large") }
    let raw = try { String.fromUtf8(bytes) } catch (_: Exception) {
        throw IllegalArgumentException("invalid_response_encoding")
    }
    parseTeacherSkillPreservationContract(raw)
}
