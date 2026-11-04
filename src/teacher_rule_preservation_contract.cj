package cangjie_teacher

import std.collection.*
import stdx.encoding.json.*

// This contract records reviewer-owned coverage. Hashes and fixtures bind that
// review to one baseline; they do not infer equivalence of natural-language text.
public class TeacherRulePreservationObligation {
    public let obligationId: String
    public let kind: String
    public let requirement: String
    public let fixtureIds: Array<String>
    public init(obligationId: String, kind: String, requirement: String, fixtureIds: Array<String>) {
        this.obligationId = obligationId; this.kind = kind
        this.requirement = requirement; this.fixtureIds = fixtureIds
    }
}

public class TeacherRulePreservationContract {
    public let assetId: String
    public let baseCompositeHash: String
    public let expectedOldHash: String
    public let baselineBodyHash: String
    public let coverageReviewer: String
    public let fullBaselineReviewed: Bool
    public let legacyObligationIds: Array<String>
    public let fixtureIds: Array<String>
    public let obligations: Array<TeacherRulePreservationObligation>
    public init(assetId: String, baseCompositeHash: String, expectedOldHash: String,
        baselineBodyHash: String, coverageReviewer: String, fullBaselineReviewed: Bool,
        legacyObligationIds: Array<String>, fixtureIds: Array<String>,
        obligations: Array<TeacherRulePreservationObligation>) {
        this.assetId = assetId; this.baseCompositeHash = baseCompositeHash
        this.expectedOldHash = expectedOldHash; this.baselineBodyHash = baselineBodyHash
        this.coverageReviewer = coverageReviewer; this.fullBaselineReviewed = fullBaselineReviewed
        this.legacyObligationIds = legacyObligationIds; this.fixtureIds = fixtureIds
        this.obligations = obligations
    }
}

// Share the existing generic ID validator without changing Skill diagnostics.
private func teacherRulePreservationSortedIds(values: Array<String>): Array<String> {
    try { teacherPreservationSortedIds(values) }
    catch (_: IllegalArgumentException) {
        throw IllegalArgumentException("rule_preservation_contract_invalid")
    }
}

public func renderTeacherRulePreservationContract(value: TeacherRulePreservationContract): String {
    if (!teacherArtifactSafeComponent(value.assetId) ||
        !teacherPreservationHash(value.baseCompositeHash) ||
        !teacherPreservationHash(value.expectedOldHash) ||
        !teacherPreservationHash(value.baselineBodyHash) ||
        !teacherArtifactSafeComponent(value.coverageReviewer) || !value.fullBaselineReviewed ||
        value.obligations.isEmpty() || value.obligations.size > 64) {
        throw IllegalArgumentException("rule_preservation_contract_invalid")
    }
    let legacy = teacherRulePreservationSortedIds(value.legacyObligationIds)
    let fixtures = teacherRulePreservationSortedIds(value.fixtureIds)
    let ids = teacherRulePreservationSortedIds(value.obligations.map({row => row.obligationId}))
    let rows = ArrayList<String>(); let actualLegacy = ArrayList<String>()
    let usedFixtures = HashSet<String>()
    for (id in ids) { for (row in value.obligations) { if (row.obligationId == id) {
        if (!["legacy", "new"].contains(row.kind) || !teacherPreservationText(row.requirement)) {
            throw IllegalArgumentException("rule_preservation_contract_invalid")
        }
        let rowFixtures = teacherRulePreservationSortedIds(row.fixtureIds)
        for (fixture in rowFixtures) {
            if (!fixtures.contains(fixture)) { throw IllegalArgumentException("rule_preservation_fixture_mismatch") }
            usedFixtures.add(fixture)
        }
        if (row.kind == "legacy") { actualLegacy.add(id) }
        rows.add("{\"obligationId\":${teacherPreservationJson(id)},\"kind\":${teacherPreservationJson(row.kind)}," +
            "\"requirement\":${teacherPreservationJson(row.requirement)},\"fixtureIds\":${teacherPreservationJsonIds(rowFixtures)}}")
    } } }
    if (actualLegacy.toArray() != legacy || usedFixtures.size != fixtures.size) {
        throw IllegalArgumentException("rule_preservation_contract_invalid")
    }
    let canonical = "{\"schemaVersion\":\"teacher-rule-preservation-contract-v1\",\"assetId\":${teacherPreservationJson(value.assetId)}," +
        "\"baseCompositeHash\":${teacherPreservationJson(value.baseCompositeHash)}," +
        "\"expectedOldHash\":${teacherPreservationJson(value.expectedOldHash)}," +
        "\"baselineBodyHash\":${teacherPreservationJson(value.baselineBodyHash)}," +
        "\"coverageReviewer\":${teacherPreservationJson(value.coverageReviewer)},\"fullBaselineReviewed\":true," +
        "\"legacyObligationIds\":${teacherPreservationJsonIds(legacy)}," +
        "\"fixtureIds\":${teacherPreservationJsonIds(fixtures)},\"obligations\":[${teacherJoin(rows.toArray(), ",")}]}"
    if (canonical.toArray().size > 131072) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
    canonical
}

public func parseTeacherRulePreservationContract(raw: String): TeacherRulePreservationContract {
    if (raw.toArray().size > 131072) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
    try {
        let value = teacherRulePreservationContractFromObject(JsonValue.fromStr(raw).asObject())
        if (raw != renderTeacherRulePreservationContract(value)) {
            throw IllegalArgumentException("rule_preservation_contract_invalid")
        }
        value
    } catch (e: IllegalArgumentException) {
        if (e.message.startsWith("rule_preservation_")) { throw e }
        throw IllegalArgumentException("malformed_json")
    }
    catch (_: Exception) { throw IllegalArgumentException("malformed_json") }
}

func teacherRulePreservationContractFromObject(object: JsonObject): TeacherRulePreservationContract {
        if (object.getFields().size != 10 || teacherPreservationString(object, "schemaVersion") !=
            "teacher-rule-preservation-contract-v1") { throw IllegalArgumentException("rule_preservation_contract_invalid") }
        let rows = ArrayList<TeacherRulePreservationObligation>()
        for (item in object.get("obligations").getOrThrow().asArray().getItems()) {
            let row = item.asObject()
            if (row.getFields().size != 4) { throw IllegalArgumentException("rule_preservation_contract_invalid") }
            rows.add(TeacherRulePreservationObligation(teacherPreservationString(row, "obligationId"),
                teacherPreservationString(row, "kind"), teacherPreservationString(row, "requirement"),
                teacherPreservationStrings(row, "fixtureIds")))
        }
        return TeacherRulePreservationContract(teacherPreservationString(object, "assetId"),
            teacherPreservationString(object, "baseCompositeHash"), teacherPreservationString(object, "expectedOldHash"),
            teacherPreservationString(object, "baselineBodyHash"), teacherPreservationString(object, "coverageReviewer"),
            object.get("fullBaselineReviewed").getOrThrow().asBool().getValue(),
            teacherPreservationStrings(object, "legacyObligationIds"), teacherPreservationStrings(object, "fixtureIds"), rows.toArray())
}

public func teacherRulePreservationContractHash(value: TeacherRulePreservationContract): String {
    "sha256:${teacherStableHash(renderTeacherRulePreservationContract(value))}"
}

public func validateTeacherRulePreservationContract(value: TeacherRulePreservationContract,
    baseline: TeacherFailureAssetReplaceBaseline, baseCompositeHash: String,
    fixtureIds: Array<String>, requiredLegacyIds!: Array<String> = []): Unit {
    _ = renderTeacherRulePreservationContract(value)
    if (baseline.lane != "rules" || value.assetId != baseline.assetId ||
        value.expectedOldHash != baseline.expectedOldHash || value.baseCompositeHash != baseCompositeHash ||
        value.baselineBodyHash != "sha256:${teacherStableHash(baseline.content)}") {
        throw IllegalArgumentException("rule_preservation_baseline_mismatch")
    }
    if (teacherRulePreservationSortedIds(fixtureIds) != teacherRulePreservationSortedIds(value.fixtureIds)) {
        throw IllegalArgumentException("rule_preservation_fixture_mismatch")
    }
    if (!requiredLegacyIds.isEmpty() && teacherRulePreservationSortedIds(requiredLegacyIds) !=
        teacherRulePreservationSortedIds(value.legacyObligationIds)) {
        throw IllegalArgumentException("rule_preservation_coverage_mismatch")
    }
}

public func parseTeacherRulePreservationContractBytes(bytes: Array<UInt8>): TeacherRulePreservationContract {
    if (bytes.size > 131072) { throw IllegalArgumentException("rule_preservation_payload_too_large") }
    let raw = try { String.fromUtf8(bytes) } catch (_: Exception) {
        throw IllegalArgumentException("invalid_response_encoding")
    }
    parseTeacherRulePreservationContract(raw)
}
