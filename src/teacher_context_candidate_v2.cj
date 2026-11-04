package cangjie_teacher

import std.collection.*
import std.fs.*
import std.sort.*
import stdx.encoding.json.*

public class TeacherArtifactFile {
    public let path: String
    public let content: String
    public init(path: String, content: String) { this.path = path; this.content = content }
}

public class TeacherContextLaneV2 {
    public let eligible: Bool
    public let hash: String
    public let treeHash: String
    public let count: Int64
    public let lineage: String
    public let visibleContent: String
    public let files: Array<TeacherArtifactFile>
    public init(eligible: Bool, hash: String, treeHash: String, count: Int64, lineage: String,
        visibleContent: String, files: Array<TeacherArtifactFile>) {
        this.eligible = eligible; this.hash = hash; this.treeHash = treeHash; this.count = count
        this.lineage = lineage; this.visibleContent = visibleContent; this.files = files
    }
}

public class TeacherContextCandidateSetV2 {
    public let candidateSetId: String
    public let baseCompositeHash: String
    public let validationLevel: String
    public let sourceEvidenceManifestHash: String
    public let classificationManifestHash: String
    public let sourceClosureHash: String
    public let protectedClosureHash: String
    public let rules: TeacherContextLaneV2
    public let skills: TeacherContextLaneV2
    public let knowledge: TeacherContextLaneV2
    public let knowledgeTargetVersion: String
    public let assetInventoryHash: String
    public let combinationAuditHash: String
    public let candidateSetHash: String
    public let skillProjectionPolicy: String
    public let auditFiles: Array<TeacherArtifactFile>
    init(candidateSetId: String, baseCompositeHash: String, validationLevel: String,
        sourceEvidenceManifestHash: String, classificationManifestHash: String,
        sourceClosureHash: String, protectedClosureHash: String, rules: TeacherContextLaneV2,
        skills: TeacherContextLaneV2, knowledge: TeacherContextLaneV2,
        knowledgeTargetVersion: String, assetInventoryHash: String,
        combinationAuditHash: String, candidateSetHash: String,
        auditFiles: Array<TeacherArtifactFile>, skillProjectionPolicy!: String = "full-skill-v1") {
        this.candidateSetId = candidateSetId; this.baseCompositeHash = baseCompositeHash
        this.validationLevel = validationLevel; this.sourceEvidenceManifestHash = sourceEvidenceManifestHash
        this.classificationManifestHash = classificationManifestHash
        this.sourceClosureHash = sourceClosureHash; this.protectedClosureHash = protectedClosureHash
        this.rules = rules; this.skills = skills; this.knowledge = knowledge
        this.knowledgeTargetVersion = knowledgeTargetVersion; this.assetInventoryHash = assetInventoryHash
        this.combinationAuditHash = combinationAuditHash; this.candidateSetHash = candidateSetHash
        this.auditFiles = auditFiles; this.skillProjectionPolicy = skillProjectionPolicy
    }
}

public class TeacherContextCandidateCombineRequestV2 {
    public let allowedRoot: String
    public let sourceExports: Array<String>
    public let baseContextRoot: String
    public let sourceClosure: TeacherContextSourceClosure
    public let fixtures: Array<TeacherAssetFixture>
    public let fixtureExecutor: TeacherAssetFixtureExecutor
    public let candidateSetId: String
    public let outputRoot: String
    public init(allowedRoot: String, sourceExports: Array<String>, baseContextRoot: String,
        sourceClosure: TeacherContextSourceClosure, fixtures: Array<TeacherAssetFixture>,
        fixtureExecutor: TeacherAssetFixtureExecutor, candidateSetId: String, outputRoot: String) {
        this.allowedRoot = allowedRoot; this.sourceExports = sourceExports
        this.baseContextRoot = baseContextRoot; this.sourceClosure = sourceClosure
        this.fixtures = fixtures; this.fixtureExecutor = fixtureExecutor
        this.candidateSetId = candidateSetId; this.outputRoot = outputRoot
    }
}

private func teacherV2Hash(value: String): Bool {
    let runes = value.toRuneArray()
    if (!value.startsWith("sha256:") || runes.size != 71) { return false }
    for (i in 7..runes.size) {
        let rune = runes[i]
        if (!((rune >= r'0' && rune <= r'9') || (rune >= r'a' && rune <= r'f'))) { return false }
    }
    true
}

private func teacherV2RelativePath(value: String): Bool {
    if (value.isEmpty() || value.startsWith("/") || value.endsWith("/") || value.contains("\\")) {
        return false
    }
    for (component in value.split("/")) {
        if (component.isEmpty() || component == "." || component == ".." || component.contains("..")) {
            return false
        }
        for (rune in component.toRuneArray()) {
            if (!((rune >= r'a' && rune <= r'z') || (rune >= r'A' && rune <= r'Z') ||
                (rune >= r'0' && rune <= r'9') ||
                rune == r'-' || rune == r'_' || rune == r'.')) { return false }
        }
    }
    true
}

private func teacherV2SortedFiles(files: Array<TeacherArtifactFile>): Array<TeacherArtifactFile> {
    let paths = files.map({file: TeacherArtifactFile => file.path}); sort(paths)
    let out = ArrayList<TeacherArtifactFile>(); let seen = HashSet<String>()
    for (path in paths) {
        if (!teacherV2RelativePath(path) || seen.contains(path)) {
            throw IllegalArgumentException("candidate_set_schema_invalid")
        }
        seen.add(path)
        for (file in files) { if (file.path == path) { out.add(file); break } }
    }
    out.toArray()
}

private func teacherV2Inventory(files: Array<TeacherArtifactFile>, prefix!: String = ""): String {
    var out = ""
    for (file in teacherV2SortedFiles(files)) {
        let path = if (prefix.isEmpty()) { file.path } else { "${prefix}/${file.path}" }
        out += "${teacherStableHash(file.content)}  ${path}\n"
    }
    out
}

public func teacherContextLaneTreeHashV2(files: Array<TeacherArtifactFile>): String {
    "sha256:${teacherStableHash(teacherV2Inventory(files))}"
}

private func teacherV2AllFiles(rules: Array<TeacherArtifactFile>, skills: Array<TeacherArtifactFile>,
    knowledge: Array<TeacherArtifactFile>, audit: Array<TeacherArtifactFile>): Array<TeacherArtifactFile> {
    let out = ArrayList<TeacherArtifactFile>()
    for (file in rules) { out.add(TeacherArtifactFile("rules/${file.path}", file.content)) }
    for (file in skills) { out.add(TeacherArtifactFile("skills/${file.path}", file.content)) }
    for (file in knowledge) { out.add(TeacherArtifactFile("knowledge/${file.path}", file.content)) }
    for (file in audit) { out.add(TeacherArtifactFile("audit/${file.path}", file.content)) }
    out.toArray()
}

public func teacherContextAssetInventoryHashV2(rules: Array<TeacherArtifactFile>,
    skills: Array<TeacherArtifactFile>, knowledge: Array<TeacherArtifactFile>,
    audit!: Array<TeacherArtifactFile> = []): String {
    "sha256:${teacherStableHash(teacherV2Inventory(teacherV2AllFiles(rules, skills, knowledge, audit)))}"
}

private func teacherV2Escape(value: String): String {
    value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
        .replace("\r", "\\r").replace("\t", "\\t")
}

private func teacherV2SafeVersion(value: String): Bool {
    let runes = value.toRuneArray()
    if (runes.isEmpty() || runes.size > 128) { return false }
    for (rune in runes) {
        if (!((rune >= r'a' && rune <= r'z') || (rune >= r'A' && rune <= r'Z') ||
            (rune >= r'0' && rune <= r'9') || rune == r'.' || rune == r'-' ||
            rune == r'_' || rune == r'+')) { return false }
    }
    true
}

private func teacherV2ManifestEvidence(value: TeacherContextCandidateSetV2): String {
    let schema = if (value.skillProjectionPolicy == "full-skill-v1") {
        "teacher-student-context-candidate-set-v2"
    } else { "teacher-student-context-candidate-set-v3" }
    let policy = if (value.skillProjectionPolicy == "full-skill-v1") { "" }
        else { ",\"skillProjectionPolicy\":\"${value.skillProjectionPolicy}\"" }
    "{\"schemaVersion\":\"${schema}\"," +
        "\"candidateSetId\":\"${value.candidateSetId}\",\"baseCompositeHash\":\"${value.baseCompositeHash}\"," +
        "\"validationLevel\":\"${value.validationLevel}\",\"sourceEvidenceManifestHash\":\"${value.sourceEvidenceManifestHash}\"," +
        "\"classificationManifestHash\":\"${value.classificationManifestHash}\",\"sourceClosureHash\":\"${value.sourceClosureHash}\"," +
        "\"protectedClosureHash\":\"${value.protectedClosureHash}\",\"rulesEligible\":${value.rules.eligible}," +
        "\"rulesHash\":\"${value.rules.hash}\",\"rulesTreeHash\":\"${value.rules.treeHash}\",\"rulesCount\":${value.rules.count}," +
        "\"rulesAssetLineage\":\"${value.rules.lineage}\",\"skillsEligible\":${value.skills.eligible}," +
        "\"skillsHash\":\"${value.skills.hash}\",\"skillsTreeHash\":\"${value.skills.treeHash}\",\"skillsCount\":${value.skills.count}," +
        "\"skillAssetLineage\":\"${value.skills.lineage}\",\"knowledgeEligible\":${value.knowledge.eligible}," +
        "\"knowledgeCandidateHash\":\"${value.knowledge.hash}\",\"knowledgeTreeHash\":\"${value.knowledge.treeHash}\"," +
        "\"knowledgeTargetVersion\":\"${teacherV2Escape(value.knowledgeTargetVersion)}\",\"knowledgeAssetLineage\":\"${value.knowledge.lineage}\"," +
        "\"assetInventoryHash\":\"${value.assetInventoryHash}\",\"combinationAuditHash\":\"${value.combinationAuditHash}\"${policy}}"
}

private func teacherV2CombinationHash(rules: TeacherContextLaneV2, skills: TeacherContextLaneV2,
    knowledge: TeacherContextLaneV2, sourceClosureHash: String, protectedClosureHash: String): String {
    let knowledgeContentHash = if (knowledge.eligible) {
        parseTeacherFrozenKnowledgeReference(knowledge.visibleContent.trimAscii()).knowledgeContentHash
    } else { knowledge.hash }
    let values = [rules.hash, skills.hash, knowledgeContentHash, sourceClosureHash, protectedClosureHash]
    let evidence = teacherJoin(values.map({value: String => "${value.toArray().size}:${value}"}), "")
    "sha256:${teacherStableHash(evidence)}"
}

private func teacherSealContextCandidateSetV2(candidateSetId: String, baseCompositeHash: String,
    validationLevel: String, sourceEvidenceManifestHash: String, classificationManifestHash: String,
    sourceClosureHash: String, protectedClosureHash: String, rules: TeacherContextLaneV2,
    skills: TeacherContextLaneV2, knowledge: TeacherContextLaneV2,
    knowledgeTargetVersion: String, auditFiles: Array<TeacherArtifactFile>,
    skillProjectionPolicy!: String = "full-skill-v1"): TeacherContextCandidateSetV2 {
    if (!teacherSkillProjectionPolicyValid(skillProjectionPolicy) || !teacherArtifactSafeComponent(candidateSetId) ||
        !(baseCompositeHash == "none" || teacherV2Hash(baseCompositeHash)) ||
        !["scaffold_contract", "student_validated"].contains(validationLevel) ||
        !teacherV2Hash(sourceEvidenceManifestHash) || !teacherV2Hash(sourceClosureHash) ||
        !teacherV2Hash(protectedClosureHash) || !teacherV2SafeVersion(knowledgeTargetVersion) ||
        !(classificationManifestHash.isEmpty() || teacherV2Hash(classificationManifestHash))) {
        throw IllegalArgumentException("candidate_set_schema_invalid")
    }
    for (lane in [rules, skills, knowledge]) {
        if (!teacherV2Hash(lane.hash) || !teacherV2Hash(lane.treeHash) || lane.count < 0 ||
            !["independent", "humaneval_164_derived"].contains(lane.lineage) ||
            lane.treeHash != teacherContextLaneTreeHashV2(lane.files)) {
            throw IllegalArgumentException("candidate_lane_hash_mismatch")
        }
    }
    if (skillProjectionPolicy != "full-skill-v1") {
        validateTeacherFailureAssetLaneBudget("skills", [], skills.visibleContent)
        if (skills.count > 16) { throw IllegalArgumentException("candidate_lane_budget_exceeded") }
    }
    let inventoryHash = teacherContextAssetInventoryHashV2(rules.files, skills.files, knowledge.files, audit: auditFiles)
    let combinationHash = teacherV2CombinationHash(rules, skills, knowledge,
        sourceClosureHash, protectedClosureHash)
    let provisional = TeacherContextCandidateSetV2(candidateSetId, baseCompositeHash, validationLevel,
        sourceEvidenceManifestHash, classificationManifestHash, sourceClosureHash, protectedClosureHash,
        rules, skills, knowledge, knowledgeTargetVersion, inventoryHash, combinationHash, "", auditFiles,
        skillProjectionPolicy: skillProjectionPolicy)
    TeacherContextCandidateSetV2(candidateSetId, baseCompositeHash, validationLevel,
        sourceEvidenceManifestHash, classificationManifestHash, sourceClosureHash, protectedClosureHash,
        rules, skills, knowledge, knowledgeTargetVersion, inventoryHash, combinationHash,
        "sha256:${teacherStableHash(teacherV2ManifestEvidence(provisional))}", auditFiles,
        skillProjectionPolicy: skillProjectionPolicy)
}

public func sealTeacherContextCandidateSetV2(candidateSetId: String, baseCompositeHash: String,
    validationLevel: String, classificationManifestHash: String,
    sourceClosure: TeacherContextSourceClosure, rules: TeacherContextLaneV2,
    skills: TeacherContextLaneV2, knowledge: TeacherContextLaneV2,
    knowledgeTargetVersion: String, skillProjectionPolicy!: String = "full-skill-v1"): TeacherContextCandidateSetV2 {
    teacherV2ValidateExecutionMode(validationLevel, baseCompositeHash, rules, skills)
    teacherSealContextCandidateSetV2(candidateSetId, baseCompositeHash, validationLevel,
        sourceClosure.manifest.sourceManifestHash, classificationManifestHash,
        sourceClosure.sourceClosureHash, sourceClosure.protectedClosureHash,
        rules, skills, knowledge, knowledgeTargetVersion, sourceClosure.auditFiles,
        skillProjectionPolicy: skillProjectionPolicy)
}

public func renderTeacherContextCandidateSetManifestV2(value: TeacherContextCandidateSetV2): String {
    let resealed = teacherSealContextCandidateSetV2(value.candidateSetId, value.baseCompositeHash,
        value.validationLevel, value.sourceEvidenceManifestHash, value.classificationManifestHash,
        value.sourceClosureHash, value.protectedClosureHash, value.rules, value.skills, value.knowledge,
        value.knowledgeTargetVersion, value.auditFiles, skillProjectionPolicy: value.skillProjectionPolicy)
    if (value.assetInventoryHash != resealed.assetInventoryHash ||
        value.combinationAuditHash != resealed.combinationAuditHash ||
        value.candidateSetHash != resealed.candidateSetHash) {
        throw IllegalArgumentException("candidate_set_hash_mismatch")
    }
    let evidence = teacherV2ManifestEvidence(value); let runes = evidence.toRuneArray()
    String(runes[..runes.size - 1]) + ",\"candidateSetHash\":\"${value.candidateSetHash}\"}"
}

private func teacherV2SkillProjectionPolicy(object: JsonObject): String {
    let schema = teacherV2String(object, "schemaVersion")
    if (schema == "teacher-student-context-candidate-set-v2" && object.getFields().size == 26) {
        return "full-skill-v1"
    }
    if (schema == "teacher-student-context-candidate-set-v3" && object.getFields().size == 27 &&
        teacherV2String(object, "skillProjectionPolicy") == "id-title-applicability-procedure-v1") {
        return "id-title-applicability-procedure-v1"
    }
    throw IllegalArgumentException("candidate_set_schema_invalid")
}

private func teacherV2SkillIdentityFromFiles(files: Array<TeacherArtifactFile>, id: String): TeacherContextBaseAssetIdentity {
    let object = JsonValue.fromStr(teacherV2File(files, "${id}/candidate-manifest.json").trimAscii()).asObject()
    let asset = TeacherContextBaseAssetIdentity(id, teacherV2String(object, "candidateContentHash"),
        content: teacherV2File(files, "${id}/SKILL.md"), title: teacherV2String(object, "title"),
        version: teacherV2String(object, "version"), baselineContent: teacherV2String(object, "procedure"),
        applicability: teacherV2String(object, "applicability"))
    if (!teacherSkillIdentityMatchesContent(asset)) { throw IllegalArgumentException("skill_projection_metadata_invalid") }
    asset
}

private func teacherV2String(object: JsonObject, name: String): String {
    match (object.get(name)) { case Some(value) => value.asString().getValue(); case None => "" }
}

private func teacherV2Bool(object: JsonObject, name: String): Bool {
    match (object.get(name)) { case Some(value) => value.asBool().getValue(); case None => false }
}

private func teacherV2Int(object: JsonObject, name: String): Int64 {
    match (object.get(name)) { case Some(value) => value.asInt().getValue(); case None => Int64(-1) }
}

private func teacherV2HashArray(object: JsonObject, name: String): Array<String> {
    let out = ArrayList<String>()
    match (object.get(name)) {
        case Some(value) => for (item in value.asArray().getItems()) { out.add(item.asString().getValue()) }
        case None => throw IllegalArgumentException("candidate_set_schema_invalid")
    }
    let values = out.toArray(); let sorted = values.clone(); sort(sorted)
    if (values.isEmpty() || values != sorted) { throw IllegalArgumentException("candidate_set_schema_invalid") }
    let seen = HashSet<String>()
    for (hash in values) {
        if (!teacherV2Hash(hash) || seen.contains(hash)) {
            throw IllegalArgumentException("candidate_set_schema_invalid")
        }
        seen.add(hash)
    }
    values
}

private func teacherV2HashArrayJson(values: Array<String>): String {
    teacherJoin(values.map({value: String => "\"${value}\""}), ",")
}

private func teacherV2SourceInventory(object: JsonObject): Array<String> {
    let out = ArrayList<String>()
    match (object.get("sourceInventory")) {
        case Some(value) => for (item in value.asArray().getItems()) {
            out.add(item.asString().getValue())
        }
        case None => throw IllegalArgumentException("candidate_set_schema_invalid")
    }
    let rows = out.toArray()
    if (rows.isEmpty()) { throw IllegalArgumentException("candidate_set_schema_invalid") }
    let paths = ArrayList<String>(); let seen = HashSet<String>()
    for (row in rows) {
        let parts = row.split("  ")
        if (parts.size != 2 || parts[0].toRuneArray().size != 64 ||
            !teacherV2Hash("sha256:${parts[0]}") || !teacherV2RelativePath(parts[1]) ||
            seen.contains(parts[1])) {
            throw IllegalArgumentException("candidate_set_schema_invalid")
        }
        seen.add(parts[1]); paths.add(parts[1])
    }
    let sortedPaths = paths.toArray().clone(); sort(sortedPaths)
    if (paths.toArray() != sortedPaths) { throw IllegalArgumentException("candidate_set_schema_invalid") }
    rows
}

private func teacherV2ValidateAudit(files: Array<TeacherArtifactFile>, sourceManifestHash: String,
    sourceClosureHash: String, protectedClosureHash: String): Unit {
    if (files.size != 2 || files[0].path != "protected-closure.json" ||
        files[1].path != "source-closure.json") {
        throw IllegalArgumentException("candidate_set_schema_invalid")
    }
    try {
        let sourceRaw = files[1].content.trimAscii(); let source = JsonValue.fromStr(sourceRaw).asObject()
        if (source.getFields().size != 4 || teacherV2String(source, "schemaVersion") !=
            "teacher-context-source-closure-v2") { throw IllegalArgumentException("candidate_set_schema_invalid") }
        let sourceInventory = teacherV2SourceInventory(source)
        let sourceEvidence = "{\"schemaVersion\":\"teacher-context-source-closure-v2\"," +
            "\"sourceEvidenceManifestHash\":\"${sourceManifestHash}\",\"sourceInventory\":[${teacherV2HashArrayJson(sourceInventory)}]"
        if (teacherV2String(source, "sourceEvidenceManifestHash") != sourceManifestHash ||
            teacherV2String(source, "sourceClosureHash") != sourceClosureHash ||
            sourceClosureHash != "sha256:${teacherStableHash(sourceEvidence + "}")}" ||
            sourceRaw != sourceEvidence + ",\"sourceClosureHash\":\"${sourceClosureHash}\"}") {
            throw IllegalArgumentException("candidate_set_hash_mismatch")
        }
        let protectedRaw = files[0].content.trimAscii()
        let protected = JsonValue.fromStr(protectedRaw).asObject()
        if (protected.getFields().size != 3 || teacherV2String(protected, "schemaVersion") !=
            "teacher-context-protected-closure-v1") { throw IllegalArgumentException("candidate_set_schema_invalid") }
        let protectedHashes = teacherV2HashArray(protected, "protectedHashes")
        let protectedEvidence = "{\"schemaVersion\":\"teacher-context-protected-closure-v1\"," +
            "\"protectedHashes\":[${teacherV2HashArrayJson(protectedHashes)}]}"
        if (teacherV2String(protected, "protectedClosureHash") != protectedClosureHash ||
            protectedClosureHash != "sha256:${teacherStableHash(protectedEvidence)}" ||
            protectedRaw != String(protectedEvidence.toRuneArray()[..protectedEvidence.toRuneArray().size - 1]) +
                ",\"protectedClosureHash\":\"${protectedClosureHash}\"}") {
            throw IllegalArgumentException("candidate_set_hash_mismatch")
        }
    } catch (e: IllegalArgumentException) { throw e }
    catch (_: Exception) { throw IllegalArgumentException("candidate_set_schema_invalid") }
}

private func teacherV2CollectFiles(current: Path, relative: String,
    files: ArrayList<TeacherArtifactFile>): Unit {
    if (FileInfo(current).isSymbolicLink() || !FileInfo(current).isDirectory()) {
        throw IllegalArgumentException("candidate_set_schema_invalid")
    }
    for (entry in Directory.readFrom(current)) {
        if (entry.isSymbolicLink()) { throw IllegalArgumentException("candidate_set_schema_invalid") }
        let child = if (relative.isEmpty()) { entry.name } else { "${relative}/${entry.name}" }
        if (!teacherV2RelativePath(child)) { throw IllegalArgumentException("candidate_set_schema_invalid") }
        if (entry.isDirectory()) { teacherV2CollectFiles(entry.path, child, files) }
        else if (entry.isRegular()) { files.add(TeacherArtifactFile(child, teacherReadUtf8File(entry.path.toString()))) }
        else { throw IllegalArgumentException("candidate_set_schema_invalid") }
    }
}

private func teacherV2ReadLane(root: Path, name: String): Array<TeacherArtifactFile> {
    let files = ArrayList<TeacherArtifactFile>(); teacherV2CollectFiles(root.join(name), "", files)
    teacherV2SortedFiles(files.toArray())
}

private func teacherV2LaneFromManifest(object: JsonObject, name: String,
    files: Array<TeacherArtifactFile>, visibleContent: String): TeacherContextLaneV2 {
    let prefix = if (name == "skills") { "skill" } else { name }
    TeacherContextLaneV2(teacherV2Bool(object, "${name}Eligible"),
        teacherV2String(object, if (name == "knowledge") { "knowledgeCandidateHash" } else { "${name}Hash" }),
        teacherV2String(object, "${name}TreeHash"),
        if (name == "knowledge") { Int64(1) } else { teacherV2Int(object, "${name}Count") },
        teacherV2String(object, "${prefix}AssetLineage"), visibleContent, files)
}

private func teacherV2File(files: Array<TeacherArtifactFile>, path: String): String {
    for (file in files) { if (file.path == path) { return file.content } }
    throw IllegalArgumentException("candidate_lane_hash_mismatch")
}

private func teacherV2TextArtifact(files: Array<TeacherArtifactFile>, path: String): String {
    let raw = teacherV2File(files, path)
    if (!raw.endsWith("\n") || raw.contains("\r")) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }
    let runes = raw.toRuneArray()
    let semantic = if (runes.size == 1) { "" } else { String(runes[..runes.size - 1]) }
    if (semantic.endsWith("\n")) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }
    semantic
}

private func teacherV2ValidationRequestHash(fixtureHash: String, lane: String,
    candidateHash: String, baseHash: String, identityHash: String): String {
    let fields = [fixtureHash, lane, candidateHash, baseHash, identityHash]
    let canonical = teacherJoin(fields.map(
        {value: String => "${value.toArray().size}:${value}"}), "")
    "sha256:${teacherStableHash(canonical)}"
}

private func teacherV2ValidationResponseHash(actual: String,
    verifierHash: String, exitCode: Int64): String {
    let fields = [actual, verifierHash, exitCode.toString()]
    let canonical = teacherJoin(fields.map(
        {value: String => "${value.toArray().size}:${value}"}), "")
    "sha256:${teacherStableHash(canonical)}"
}

private func teacherV2ValidateExecution(files: Array<TeacherArtifactFile>, prefix: String):
    (String, String, String, String, String, String, String, String, String) {
    let fixtureRaw = teacherV2File(files, "${prefix}/fixture.json").trimAscii()
    let expected = teacherV2TextArtifact(files, "${prefix}/expected.txt")
    let actual = teacherV2TextArtifact(files, "${prefix}/actual.txt")
    let transcript = teacherV2TextArtifact(files, "${prefix}/transcript.txt")
    let executionRaw = teacherV2File(files, "${prefix}/execution.json").trimAscii()
    try {
        let fixture = JsonValue.fromStr(fixtureRaw).asObject()
        if (fixture.getFields().size != 7 || teacherV2String(fixture, "schemaVersion") !=
            "teacher-asset-fixture-v1") { throw IllegalArgumentException("candidate_test_evidence_invalid") }
        let value = TeacherAssetFixture(teacherV2String(fixture, "fixtureId"),
            teacherV2String(fixture, "kind"), teacherV2String(fixture, "sourceClass"),
            teacherV2String(fixture, "content"), teacherV2String(fixture, "expectedEvidence"))
        let fixtureHash = teacherAssetFixtureHash(value)
        if (!teacherArtifactSafeComponent(value.fixtureId) ||
            !["unit", "positive", "negative", "boundary", "generalization"].contains(value.kind) ||
            !["official", "community", "non_humaneval_experiment"].contains(value.sourceClass) ||
            value.content.isEmpty() || value.expectedEvidence.isEmpty() ||
            !teacherSkillCandidateTextSafe(value.content + value.expectedEvidence) ||
            fixtureRaw != renderTeacherAssetFixture(value) || expected != value.expectedEvidence ||
            teacherV2String(fixture, "fixtureHash") != fixtureHash) {
            throw IllegalArgumentException("candidate_test_evidence_invalid")
        }
        let execution = JsonValue.fromStr(executionRaw).asObject()
        let executorKind = teacherV2String(execution, "executorKind")
        let providerHash = teacherV2String(execution, "providerIdentityHash")
        let modelVersion = teacherV2String(execution, "modelVersion")
        let exitCode = teacherV2Int(execution, "exitCode")
        if (execution.getFields().size != 13 || teacherV2String(execution, "schemaVersion") !=
            "teacher-candidate-fixture-execution-v1" ||
            teacherV2String(execution, "fixtureId") != value.fixtureId ||
            teacherV2String(execution, "kind") != value.kind ||
            teacherV2String(execution, "sourceClass") != value.sourceClass ||
            teacherV2String(execution, "fixtureHash") != fixtureHash ||
            teacherV2String(execution, "expectedEvidenceHash") !=
                "sha256:${teacherStableHash(expected)}" ||
            teacherV2String(execution, "actualEvidenceHash") !=
                "sha256:${teacherStableHash(actual)}" ||
            teacherV2String(execution, "transcriptHash") !=
                "sha256:${teacherStableHash(teacherTranscriptSemantic(transcript))}" ||
            exitCode != 0 || !teacherV2Bool(execution, "passed") ||
            expected != actual || !["fake_contract", "student_completion_non_humaneval"].contains(
                executorKind) || !teacherV2Hash(providerHash) || modelVersion.isEmpty()) {
            throw IllegalArgumentException("candidate_test_evidence_invalid")
        }
        if (executorKind == "student_completion_non_humaneval") {
            let binding = parseTeacherStudentValidationTranscript(transcript)
            if (binding.fixtureId != value.fixtureId || binding.validationIdentityHash != providerHash ||
                binding.exitCode != exitCode || binding.requestHash != teacherV2ValidationRequestHash(
                    fixtureHash, binding.lane, binding.candidateVisibleHash,
                    binding.baseCompositeHash, binding.validationIdentityHash) ||
                binding.responseHash != teacherV2ValidationResponseHash(actual,
                    binding.verifierEvidenceHash, exitCode)) {
                throw IllegalArgumentException("candidate_test_evidence_invalid")
            }
            return (value.kind, teacherV2String(execution, "transcriptHash"), value.sourceClass,
                executorKind, providerHash, modelVersion, binding.candidateVisibleHash,
                binding.baseCompositeHash, binding.lane)
        }
        (value.kind, teacherV2String(execution, "transcriptHash"), value.sourceClass,
            executorKind, providerHash, modelVersion, "", "", "")
    } catch (e: IllegalArgumentException) { throw e }
    catch (_: Exception) { throw IllegalArgumentException("candidate_test_evidence_invalid") }
}

private func teacherV2ValidateExecutionMode(validationLevel: String, baseCompositeHash: String,
    rules: TeacherContextLaneV2, skills: TeacherContextLaneV2): Unit {
    let expectedKind = if (validationLevel == "student_validated") {
        "student_completion_non_humaneval"
    } else if (validationLevel == "scaffold_contract") { "fake_contract" }
    else { throw IllegalArgumentException("candidate_test_evidence_invalid") }
    var identity = ""; var model = ""
    for (entry in [("rules", rules), ("skills", skills)]) {
        if (!entry[1].eligible) { continue }
        var count: Int64 = 0
        for (file in entry[1].files) {
            if (!file.path.endsWith("/execution.json")) { continue }
            let suffix = "/execution.json"; let runes = file.path.toRuneArray()
            let prefix = String(runes[..runes.size - suffix.toRuneArray().size])
            let execution = teacherV2ValidateExecution(entry[1].files, prefix); count += 1
            if (execution[3] != expectedKind || (expectedKind == "student_completion_non_humaneval" &&
                (execution[6] != entry[1].hash || execution[7] != baseCompositeHash ||
                execution[8] != entry[0]))) {
                throw IllegalArgumentException("candidate_test_evidence_invalid")
            }
            if (expectedKind == "student_completion_non_humaneval") {
                if (identity.isEmpty()) { identity = execution[4]; model = execution[5] }
                else if (identity != execution[4] || model != execution[5]) {
                    throw IllegalArgumentException("student_validation_identity_mismatch")
                }
            }
        }
        if (count == 0) { throw IllegalArgumentException("candidate_test_evidence_invalid") }
    }
}

private func teacherV2SkillTestBundle(files: Array<TeacherArtifactFile>, candidateId: String,
    candidateVersion: String, lineage: String): (String, String) {
    let rows = HashMap<String, String>(); let fixtureHashes = HashMap<String, String>()
    let fixtureBytesByPath = HashMap<String, String>()
    let fixturePaths = ArrayList<String>()
    var positive: Int64 = 0; var negative: Int64 = 0
    var boundary: Int64 = 0; var generalization: Int64 = 0
    for (file in files) {
        if (!file.path.startsWith("${candidateId}/executions/") ||
            !file.path.endsWith("/execution.json")) { continue }
        let suffix = "/execution.json"; let runes = file.path.toRuneArray()
        let prefix = String(runes[..runes.size - suffix.toRuneArray().size])
        let execution = teacherV2ValidateExecution(files, prefix)
        let fixture = JsonValue.fromStr(teacherV2File(files, "${prefix}/fixture.json").trimAscii()).asObject()
        let fixtureId = teacherV2String(fixture, "fixtureId")
        if (prefix != "${candidateId}/executions/${fixtureId}") {
            throw IllegalArgumentException("candidate_test_evidence_invalid")
        }
        // Unit evidence remains mandatory for rules and valid for skills, but is not a skill bundle row.
        if (execution[0] == "unit") { continue }
        let fixturePath = "tests/${fixtureId}.txt"
        let task = teacherV2String(fixture, "content").replace("\r\n", "\n").replace("\r", "\n")
        let result = teacherV2String(fixture, "expectedEvidence")
        let fixtureBytes = "{\"schemaVersion\":\"cangjie-teacher-skill-fixture-v1\"," +
            "\"task\":\"${teacherV2Escape(task)}\",\"resultEvidence\":\"${teacherV2Escape(result)}\"}\n"
        let fixtureHash = "sha256:${teacherStableHash(fixtureBytes)}"
        let row = "{\"testId\":\"${teacherV2Escape(fixtureId)}\",\"kind\":\"${execution[0]}\"," +
            "\"fixturePath\":\"${teacherV2Escape(fixturePath)}\",\"fixtureHash\":\"${fixtureHash}\"," +
            "\"targetVersion\":\"1.0.0\",\"sourceClass\":\"${execution[2]}\"," +
            "\"benchmarkDerived\":false,\"passed\":true," +
            "\"resultHash\":\"sha256:${teacherStableHash(result)}\"}"
        if (rows.contains(fixturePath) || fixtureId.isEmpty()) {
            throw IllegalArgumentException("candidate_test_evidence_invalid")
        }
        rows.add(fixturePath, row); fixtureHashes.add(fixturePath, fixtureHash)
        fixtureBytesByPath.add(fixturePath, fixtureBytes)
        fixturePaths.add(fixturePath)
        if (execution[0] == "positive") { positive += 1 }
        else if (execution[0] == "negative") { negative += 1 }
        else if (execution[0] == "boundary") { boundary += 1 }
        else if (execution[0] == "generalization") { generalization += 1 }
    }
    if (positive < 1 || negative < 1 || boundary < 1 || generalization < 3) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }
    let paths = fixturePaths.toArray(); sort(paths)
    let sortedRows = ArrayList<String>(); let treeParts = ArrayList<String>()
    for (path in paths) {
        sortedRows.add(rows.get(path).getOrThrow())
        let hash = fixtureHashes.get(path).getOrThrow()
        treeParts.add("${path.toArray().size}:${path}${hash.toArray().size}:${hash}")
    }
    let actualFixturePaths = ArrayList<String>()
    for (file in files) {
        let prefix = "${candidateId}/tests/"
        if (file.path.startsWith(prefix)) {
            let relative = String(file.path.toRuneArray()[candidateId.toRuneArray().size + 1..])
            if (!fixtureBytesByPath.contains(relative) ||
                fixtureBytesByPath.get(relative).getOrThrow() != file.content) {
                throw IllegalArgumentException("candidate_test_evidence_invalid")
            }
            actualFixturePaths.add(relative)
        }
    }
    let actual = actualFixturePaths.toArray(); sort(actual)
    if (actual != paths) { throw IllegalArgumentException("candidate_test_evidence_invalid") }
    let treeHash = "sha256:${teacherStableHash(teacherJoin(treeParts.toArray(), ""))}"
    let evidence = "{\"schemaVersion\":\"cangjie-teacher-skill-test-bundle-v1\"," +
        "\"candidateId\":\"${teacherV2Escape(candidateId)}\"," +
        "\"candidateVersion\":\"${teacherV2Escape(candidateVersion)}\",\"lineage\":\"${lineage}\"," +
        "\"testsRoot\":\"tests\",\"testsTreeHash\":\"${treeHash}\"," +
        "\"positiveCount\":${positive},\"negativeCount\":${negative}," +
        "\"boundaryCount\":${boundary},\"generalizationCount\":${generalization}," +
        "\"tests\":[" + teacherJoin(sortedRows.toArray(), ",") + "]}"
    let evidenceHash = "sha256:${teacherStableHash(evidence)}"
    (String(evidence.toRuneArray()[..evidence.toRuneArray().size - 1]) +
        ",\"evidenceHash\":\"${evidenceHash}\"}", evidenceHash)
}

// Evidence selection is rule-local: another rule cannot supply a missing category or its hash.
private func teacherContextRuleEvidenceHashesV2(files: Array<TeacherArtifactFile>,
    ruleId: String): (String, String, String, String) {
    let entries = ArrayList<(String, String, String)>(); let categories = HashSet<String>()
    var generalizationCount: Int64 = 0
    for (file in files) {
        if (!file.path.startsWith("${ruleId}/tests/") || !file.path.endsWith("/execution.json")) {
            continue
        }
        let suffix = "/execution.json"; let runes = file.path.toRuneArray()
        let prefix = String(runes[..runes.size - suffix.toRuneArray().size])
        let parts = prefix.split("/")
        let executed = teacherV2ValidateExecution(files, prefix)
        let fixture = JsonValue.fromStr(teacherV2File(files,
            "${prefix}/fixture.json").trimAscii()).asObject()
        if (parts.size != 3 || parts[0] != ruleId || parts[1] != "tests" ||
            parts[2] != teacherV2String(fixture, "fixtureId")) {
            throw IllegalArgumentException("candidate_test_evidence_invalid")
        }
        categories.add(executed[0])
        entries.add((teacherV2String(fixture, "fixtureId"), executed[0], executed[1]))
        if (executed[0] == "generalization" && executed[2] == "non_humaneval_experiment") {
            generalizationCount += 1
        }
    }
    if (!categories.contains("unit") || !categories.contains("positive") ||
        !categories.contains("negative") || !categories.contains("boundary") ||
        !categories.contains("generalization") || generalizationCount < 3) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }
    (teacherFirstEvidenceHashByFixtureId(entries.toArray(), "positive"),
        teacherFirstEvidenceHashByFixtureId(entries.toArray(), "negative"),
        teacherFirstEvidenceHashByFixtureId(entries.toArray(), "boundary"),
        teacherFirstEvidenceHashByFixtureId(entries.toArray(), "generalization"))
}

private func teacherV2DeriveLane(name: String, files: Array<TeacherArtifactFile>,
    manifest: JsonObject, baseCompositeHash: String, classificationHash: String,
    base: ?TeacherContextBaseStateV2): TeacherContextLaneV2 {
    let eligible = !files.isEmpty()
    if (eligible != teacherV2Bool(manifest, "${name}Eligible")) {
        throw IllegalArgumentException("candidate_lane_hash_mismatch")
    }
    if (!eligible) {
        if (baseCompositeHash == "none") { throw IllegalArgumentException("candidate_base_composite_mismatch") }
        let inherited = match (base) {
            case Some(value) => if (name == "rules") {
                TeacherContextLaneV2(false, value.rulesHash, teacherContextLaneTreeHashV2([]),
                    value.rulesCount, value.rulesLineage, value.rulesVisible, [])
            } else {
                TeacherContextLaneV2(false, value.skillsHash, teacherContextLaneTreeHashV2([]),
                    value.skillsCount, value.skillsLineage, value.skillsVisible, [])
            }
            case None => throw IllegalArgumentException("candidate_base_composite_mismatch")
        }
        let declared = teacherV2LaneFromManifest(manifest, name, files, inherited.visibleContent)
        if (declared.hash != inherited.hash || declared.count != inherited.count ||
            declared.lineage != inherited.lineage) {
            throw IllegalArgumentException("candidate_base_composite_mismatch")
        }
        return inherited
    }
    let lineage = if (baseCompositeHash == "none") { "independent" } else {
        if (classificationHash.isEmpty()) { throw IllegalArgumentException("candidate_lane_lineage_invalid") }
        "humaneval_164_derived"
    }
    let visibleName = if (name == "rules") { "/AGENTS.md" } else { "/SKILL.md" }
    let ids = HashSet<String>(); var visible = ""
    var projectionAssets = match (base) {
        case Some(value) => if (name == "rules") { value.rulesAssets } else { value.skillsAssets }
        case None => Array<TeacherContextBaseAssetIdentity>()
    }
    for (file in files) {
        let parts = file.path.split("/")
        if (parts.size < 2 || !teacherArtifactSafeComponent(parts[0])) {
            throw IllegalArgumentException("candidate_lane_hash_mismatch")
        }
        ids.add(parts[0])
        if (file.path.endsWith(visibleName)) { visible += file.content }
    }
    if (ids.isEmpty() || (name == "skills" && ids.size > 16) || visible.isEmpty()) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }
    let expectedPaths = HashSet<String>()
    for (id in ids) {
        expectedPaths.add("${id}/candidate-manifest.json")
        expectedPaths.add("${id}/operation.json")
        expectedPaths.add(if (name == "rules") { "${id}/AGENTS.md" } else { "${id}/SKILL.md" })
        if (name == "skills") { expectedPaths.add("${id}/test-bundle.json") }
        let op = parseTeacherContextAssetOperation(teacherV2File(files, "${id}/operation.json").trimAscii())
        if (!op.preservationPolicy.isEmpty()) {
            if (baseCompositeHash == "none" ||
                (name == "skills" && op.preservationPolicy != "reviewed-semantic-v1") ||
                (name == "rules" && op.preservationPolicy != "reviewed-rule-semantic-v1")) {
                throw IllegalArgumentException("candidate_operation_invalid")
            }
            expectedPaths.add("${id}/preservation-contract.json")
            expectedPaths.add("${id}/preservation-review.json")
        }
    }
    for (file in files) {
        if (!file.path.endsWith("/execution.json")) { continue }
        let suffix = "/execution.json"; let runes = file.path.toRuneArray()
        let prefix = String(runes[..runes.size - suffix.toRuneArray().size])
        let parts = prefix.split("/")
        if (parts.size != 3 ||
            (name == "rules" && parts[1] != "tests") ||
            (name == "skills" && parts[1] != "executions")) {
            throw IllegalArgumentException("candidate_set_schema_invalid")
        }
        for (leaf in ["fixture.json", "expected.txt", "actual.txt", "transcript.txt", "execution.json"]) {
            expectedPaths.add("${prefix}/${leaf}")
        }
        let executed = teacherV2ValidateExecution(files, prefix)
        if (name == "skills" && executed[0] != "unit") {
            expectedPaths.add("${parts[0]}/tests/${parts[2]}.txt")
        }
    }
    for (file in files) {
        if (!expectedPaths.contains(file.path)) {
            throw IllegalArgumentException("candidate_set_schema_invalid")
        }
        expectedPaths.remove(file.path)
    }
    if (!expectedPaths.isEmpty()) { throw IllegalArgumentException("candidate_set_schema_invalid") }
    for (id in ids) {
        let operation = JsonValue.fromStr(teacherV2File(files, "${id}/operation.json").trimAscii()).asObject()
        let typedOperation = parseTeacherContextAssetOperation(teacherV2File(files, "${id}/operation.json").trimAscii())
        if (typedOperation.assetRole != name || typedOperation.assetId != id ||
            (baseCompositeHash == "none" && typedOperation.operation != "add")) {
            throw IllegalArgumentException("candidate_operation_invalid")
        }
        let baseAssets = match (base) {
            case Some(value) => if (name == "rules") { value.rulesAssets } else { value.skillsAssets }
            case None => Array<TeacherContextBaseAssetIdentity>()
        }
        _ = buildTeacherContextAssetOperation(name, id, teacherV2String(operation, "operation"),
            teacherV2String(operation, "expectedOldHash"), teacherV2String(operation, "newHash"),
            baseAssets)
        var assetContent = ""
        if (name == "rules") {
            let ruleEvidence = teacherContextRuleEvidenceHashesV2(files, id)
            let candidateRaw = teacherV2File(files, "${id}/candidate-manifest.json").trimAscii()
            let candidate = JsonValue.fromStr(candidateRaw).asObject()
            if (candidate.getFields().size != 17 || teacherV2String(candidate, "schemaVersion") !=
                "teacher-rule-candidate-v1" || teacherV2String(candidate, "ruleId") != id ||
                teacherV2String(candidate, "assetRole") != "rules" ||
                teacherV2String(candidate, "assetLineage") != lineage ||
                teacherV2String(candidate, "positiveEvidenceHash") != ruleEvidence[0] ||
                teacherV2String(candidate, "negativeEvidenceHash") != ruleEvidence[1] ||
                teacherV2String(candidate, "boundaryEvidenceHash") != ruleEvidence[2] ||
                teacherV2String(candidate, "generalizationEvidenceHash") != ruleEvidence[3]) {
                throw IllegalArgumentException("candidate_lane_hash_mismatch")
            }
            let fields = [teacherV2String(candidate, "ruleId"), teacherV2String(candidate, "conceptId"),
                teacherV2String(candidate, "title"), teacherV2String(candidate, "body"),
                teacherV2String(candidate, "trigger"), teacherV2String(candidate, "scope"),
                teacherV2Int(candidate, "priority").toString(), teacherV2String(candidate, "sourceEvidenceKind"),
                teacherV2String(candidate, "sourceEvidenceHash"), "rules",
                teacherV2String(candidate, "assetLineage"), teacherV2String(candidate, "positiveEvidenceHash"),
                teacherV2String(candidate, "negativeEvidenceHash"), teacherV2String(candidate, "boundaryEvidenceHash"),
                teacherV2String(candidate, "generalizationEvidenceHash")]
            let canonical = teacherJoin(fields.map({field: String => "${field.toArray().size}:${field}"}), "")
            let canonicalHash = "sha256:${teacherStableHash(canonical)}"
            if (teacherV2String(candidate, "canonicalHash") != canonicalHash ||
                teacherV2String(operation, "newHash") != canonicalHash) {
                throw IllegalArgumentException("candidate_lane_hash_mismatch")
            }
            let candidateProjection = "# Student Rules\n\n## ${teacherV2String(candidate, "title")}\n\n" +
                "${teacherV2String(candidate, "body")}\n\nTrigger: ${teacherV2String(candidate, "trigger")}\n" +
                "Scope: ${teacherV2String(candidate, "scope")}\n"
            if (teacherV2File(files, "${id}/AGENTS.md") != candidateProjection) {
                throw IllegalArgumentException("candidate_lane_hash_mismatch")
            }
            assetContent = String(candidateProjection.toRuneArray()["# Student Rules\n".toRuneArray().size..])
        } else {
            assetContent = teacherV2File(files, "${id}/SKILL.md")
            let candidateRaw = teacherV2File(files, "${id}/candidate-manifest.json").trimAscii()
            let candidate = JsonValue.fromStr(candidateRaw).asObject()
            let bundle = teacherV2File(files, "${id}/test-bundle.json").trimAscii()
            let expectedBundle = teacherV2SkillTestBundle(files, id,
                teacherV2String(candidate, "version"), lineage)
            let candidateCanonical = teacherJoin([
                id, teacherV2String(candidate, "version"), teacherV2String(candidate, "title"),
                teacherV2String(candidate, "procedure"), teacherV2String(candidate, "sourceCategory"),
                teacherV2String(candidate, "applicability"), teacherV2String(candidate, "lineage"),
                teacherV2String(candidate, "testEvidenceHash")
            ].map({field: String => "${field.toArray().size}:${field}"}), "")
            let candidateContentHash = "sha256:${teacherStableHash(candidateCanonical)}"
            let expectedSkill = "---\nname: ${id}\nversion: ${teacherV2String(candidate, "version")}\n" +
                "source: ${teacherV2String(candidate, "sourceCategory")}\n" +
                "lineage: ${teacherSkillVisibleLineage(teacherV2String(candidate, "lineage"))}\n" +
                "content-hash: ${candidateContentHash}\n---\n\n" +
                "# ${teacherV2String(candidate, "title")}\n\n" +
                "Applicability: ${teacherV2String(candidate, "applicability")}\n\n" +
                "${teacherV2String(candidate, "procedure")}\n"
            if (candidate.getFields().size != 15 || teacherV2String(candidate, "schemaVersion") !=
                "cangjie-teacher-skill-candidate-v1" || teacherV2String(candidate, "id") != id ||
                teacherV2String(candidate, "version") != "1.0.0" ||
                teacherV2String(candidate, "skillPath") != "SKILL.md" ||
                teacherV2String(candidate, "testBundlePath") != "test-bundle.json" ||
                teacherV2String(candidate, "lineage") != lineage ||
                !((teacherV2String(candidate, "sourceCategory") == "general_engineering" &&
                    lineage == "independent") ||
                    (teacherV2String(candidate, "sourceCategory") == "teacher_derived" &&
                    lineage == "humaneval_164_derived")) ||
                assetContent != expectedSkill ||
                teacherV2String(candidate, "skillContentHash") !=
                    "sha256:${teacherStableHash(assetContent)}" ||
                bundle != expectedBundle[0] ||
                teacherV2String(candidate, "testBundleHash") != "sha256:${teacherStableHash(bundle)}" ||
                teacherV2String(candidate, "testEvidenceHash") != expectedBundle[1] ||
                teacherV2String(candidate, "candidateContentHash") != candidateContentHash ||
                candidateContentHash !=
                    teacherV2String(operation, "newHash")) {
                throw IllegalArgumentException("candidate_lane_hash_mismatch")
            }
            let evidence = "{\"schemaVersion\":\"cangjie-teacher-skill-candidate-v1\"," +
                "\"id\":\"${teacherV2Escape(id)}\",\"version\":\"${teacherV2Escape(teacherV2String(candidate, "version"))}\"," +
                "\"title\":\"${teacherV2Escape(teacherV2String(candidate, "title"))}\"," +
                "\"procedure\":\"${teacherV2Escape(teacherV2String(candidate, "procedure"))}\"," +
                "\"sourceCategory\":\"${teacherV2String(candidate, "sourceCategory")}\"," +
                "\"applicability\":\"${teacherV2Escape(teacherV2String(candidate, "applicability"))}\"," +
                "\"lineage\":\"${teacherV2String(candidate, "lineage")}\",\"skillPath\":\"SKILL.md\"," +
                "\"skillContentHash\":\"${teacherV2String(candidate, "skillContentHash")}\"," +
                "\"testBundlePath\":\"test-bundle.json\",\"testBundleHash\":\"${teacherV2String(candidate, "testBundleHash")}\"," +
                "\"testEvidenceHash\":\"${teacherV2String(candidate, "testEvidenceHash")}\"," +
                "\"candidateContentHash\":\"${teacherV2String(candidate, "candidateContentHash")}\"}"
            let artifactHash = "sha256:${teacherStableHash(evidence)}"
            if (teacherV2String(candidate, "artifactHash") != artifactHash ||
                candidateRaw != String(evidence.toRuneArray()[..evidence.toRuneArray().size - 1]) +
                    ",\"artifactHash\":\"${artifactHash}\"}") {
                throw IllegalArgumentException("candidate_lane_hash_mismatch")
            }
        }
        projectionAssets = applyTeacherContextAssetOperation(projectionAssets,
            TeacherContextAssetOperation(name, id, teacherV2String(operation, "operation"),
                teacherV2String(operation, "expectedOldHash"), teacherV2String(operation, "newHash")),
            assetContent, priority: if (name == "rules") {
                let candidate = JsonValue.fromStr(teacherV2File(files, "${id}/candidate-manifest.json").trimAscii()).asObject()
                teacherV2Int(candidate, "priority")
            } else { 0 }, replacement: if (name == "skills") {
                Some<TeacherContextBaseAssetIdentity>(teacherV2SkillIdentityFromFiles(files, id))
            } else { None<TeacherContextBaseAssetIdentity> })
    }
    visible = teacherContextAssetProjection(name, projectionAssets,
        skillProjectionPolicy: teacherV2SkillProjectionPolicy(manifest))
    let hash = "sha256:${teacherStableHash(visible)}"
    if (name == "rules") { for (id in ids) {
        let operation = parseTeacherContextAssetOperation(teacherV2File(files, "${id}/operation.json").trimAscii())
        if (!operation.preservationPolicy.isEmpty()) {
            teacherValidateRulePreservationFiles(files, id, operation,
                JsonValue.fromStr(teacherV2File(files, "${id}/candidate-manifest.json").trimAscii()).asObject(), base.getOrThrow(), hash)
        }
    } }
    if (name == "skills") { for (id in ids) {
        let operation = parseTeacherContextAssetOperation(teacherV2File(files, "${id}/operation.json").trimAscii())
        if (!operation.preservationPolicy.isEmpty()) {
            teacherValidateSkillPreservationFiles(files, id, operation,
                JsonValue.fromStr(teacherV2File(files, "${id}/candidate-manifest.json").trimAscii()).asObject(), base.getOrThrow(), hash)
        }
    } }
    if (teacherV2String(manifest, "${name}Hash") != hash ||
        teacherV2Int(manifest, "${name}Count") != projectionAssets.size ||
        teacherV2String(manifest, if (name == "skills") { "skillAssetLineage" } else {
            "rulesAssetLineage" }) != lineage) {
        throw IllegalArgumentException("candidate_lane_hash_mismatch")
    }
    TeacherContextLaneV2(true, hash, teacherContextLaneTreeHashV2(files), projectionAssets.size,
        lineage, visible, files)
}

private func teacherV2DeriveKnowledge(files: Array<TeacherArtifactFile>, manifest: JsonObject,
    baseCompositeHash: String, classificationHash: String,
    base: ?TeacherContextBaseStateV2): TeacherContextLaneV2 {
    let eligible = !files.isEmpty()
    if (eligible != teacherV2Bool(manifest, "knowledgeEligible")) {
        throw IllegalArgumentException("candidate_lane_hash_mismatch")
    }
    if (!eligible) {
        if (baseCompositeHash == "none") { throw IllegalArgumentException("candidate_base_composite_mismatch") }
        let inherited = match (base) {
            case Some(value) => TeacherContextLaneV2(false, value.knowledgeHash,
                teacherContextLaneTreeHashV2([]), 1, value.knowledgeLineage,
                value.knowledgeVisible, [])
            case None => throw IllegalArgumentException("candidate_base_composite_mismatch")
        }
        let declared = teacherV2LaneFromManifest(manifest, "knowledge", files,
            inherited.visibleContent)
        if (declared.hash != inherited.hash || declared.lineage != inherited.lineage ||
            teacherV2String(manifest, "knowledgeTargetVersion") != match (base) {
                case Some(value) => value.knowledgeVersion
                case None => ""
            }) {
            throw IllegalArgumentException("candidate_base_composite_mismatch")
        }
        return inherited
    }
    if (files.size != 1 || files[0].path != "knowledge-candidate-reference.json") {
        throw IllegalArgumentException("candidate_lane_hash_mismatch")
    }
    let reference = parseTeacherFrozenKnowledgeReference(files[0].content.trimAscii())
    let lineage = if (baseCompositeHash == "none") { "independent" } else {
        if (classificationHash.isEmpty()) { throw IllegalArgumentException("candidate_lane_lineage_invalid") }
        "humaneval_164_derived"
    }
    if (reference.assetLineage != lineage || teacherV2String(manifest, "knowledgeCandidateHash") !=
        reference.knowledgeCandidateHash || teacherV2String(manifest, "knowledgeTargetVersion") !=
        reference.knowledgeVersion || teacherV2String(manifest, "knowledgeAssetLineage") != lineage) {
        throw IllegalArgumentException("candidate_lane_hash_mismatch")
    }
    TeacherContextLaneV2(true, reference.knowledgeCandidateHash,
        teacherContextLaneTreeHashV2(files), 1, lineage, files[0].content, files)
}

public func parseTeacherContextCandidateSetDirectoryV2(allowedRoot: String,
    path: String, baseContextRoot!: String = "none"): TeacherContextCandidateSetV2 {
    let root = Path(teacherResolveArtifactInput(allowedRoot, path, directory: true))
    try {
        if (!exists(root) || FileInfo(root).isSymbolicLink() || !FileInfo(root).isDirectory()) {
            throw IllegalArgumentException("candidate_set_schema_invalid")
        }
        let expected = HashSet<String>(["candidate-set-manifest.json", "rules", "skills", "knowledge", "audit"])
        for (entry in Directory.readFrom(root)) {
            if (!expected.contains(entry.name) || entry.isSymbolicLink()) {
                throw IllegalArgumentException("candidate_set_schema_invalid")
            }
            expected.remove(entry.name)
        }
        if (!expected.isEmpty()) { throw IllegalArgumentException("candidate_set_schema_invalid") }
        let rawDisk = teacherReadUtf8File(root.join("candidate-set-manifest.json").toString())
        let raw = rawDisk.trimAscii()
        let object = JsonValue.fromStr(raw).asObject()
        let policy = teacherV2SkillProjectionPolicy(object)
        if (policy != "full-skill-v1" && rawDisk != raw + "\n") {
            throw IllegalArgumentException("candidate_set_schema_invalid")
        }
        let rulesFiles = teacherV2ReadLane(root, "rules")
        let skillsFiles = teacherV2ReadLane(root, "skills")
        let knowledgeFiles = teacherV2ReadLane(root, "knowledge")
        let auditFiles = teacherV2ReadLane(root, "audit")
        var rulesVisible = ""; for (file in rulesFiles) { if (file.path.endsWith("/AGENTS.md")) { rulesVisible += file.content } }
        var skillsVisible = ""; for (file in skillsFiles) { if (file.path.endsWith("/SKILL.md")) { skillsVisible += file.content } }
        var knowledgeVisible = ""; for (file in knowledgeFiles) {
            if (file.path == "knowledge-candidate-reference.json") { knowledgeVisible = file.content }
        }
        let baseHash = teacherV2String(object, "baseCompositeHash")
        let base: ?TeacherContextBaseStateV2 = if (baseHash == "none") {
            if (baseContextRoot != "none") { throw IllegalArgumentException("candidate_base_composite_mismatch") }
            None<TeacherContextBaseStateV2>
        } else {
            if (baseContextRoot == "none") { throw IllegalArgumentException("candidate_base_composite_mismatch") }
            let loaded = loadTeacherContextBaseStateV2(allowedRoot, baseContextRoot)
            if (loaded.compositeHash != baseHash) { throw IllegalArgumentException("candidate_base_composite_mismatch") }
            if (policy != loaded.skillProjectionPolicy &&
                (loaded.skillProjectionPolicy != "full-skill-v1" || !teacherV2Bool(object, "skillsEligible"))) {
                throw IllegalArgumentException("skill_projection_policy_change_requires_skill_operation")
            }
            Some<TeacherContextBaseStateV2>(loaded)
        }
        teacherParseContextCandidateFilesV2(raw, rulesFiles, skillsFiles, knowledgeFiles, auditFiles, base)
    } catch (e: IllegalArgumentException) { throw e }
    catch (_: Exception) { throw IllegalArgumentException("candidate_set_schema_invalid") }
}

private func teacherV2WriteFiles(root: String, prefix: String, files: Array<TeacherArtifactFile>): Unit {
    for (file in teacherV2SortedFiles(files)) {
        _ = teacherAtomicWrite("${root}/${prefix}/${file.path}", file.content)
    }
}

public func exportTeacherContextCandidateSetV2(value: TeacherContextCandidateSetV2,
    allowedRoot: String, outputRoot: String, baseContextRoot!: String = "none"): String {
    let canonicalAllowed = teacherCanonicalArtifactRoot(allowedRoot)
    let output = teacherResolveArtifactInput(allowedRoot, outputRoot, directory: true)
    // Revalidate the preserved caller path through the original lexical gate, then use
    // canonical path pairs for internal stage parsing.
    let canonicalBase = if (baseContextRoot == "none") { "none" } else {
        teacherResolveArtifactInput(allowedRoot, baseContextRoot, directory: true)
    }
    if (!teacherArtifactSafeComponent(value.candidateSetId)) {
        throw IllegalArgumentException("candidate_set_id_invalid")
    }
    let manifest = renderTeacherContextCandidateSetManifestV2(value)
    let target = "${output}/${value.candidateSetId}"
    if (exists(Path(target))) {
        let parsed = parseTeacherContextCandidateSetDirectoryV2(canonicalAllowed, target,
            baseContextRoot: canonicalBase)
        if (parsed.candidateSetHash != value.candidateSetHash) {
            throw IllegalArgumentException("candidate_set_hash_mismatch")
        }
        return manifest
    }
    let nonce = teacherStableHash(manifest)
    let stage = teacherArtifactStagePath(output, value.candidateSetId, nonce)
    if (exists(Path(stage))) { throw IllegalArgumentException("artifact_stage_invalid") }
    var created = false
    try {
        Directory.create(Path("${stage}/rules"), recursive: true); created = true
        Directory.create(Path("${stage}/skills"), recursive: true)
        Directory.create(Path("${stage}/knowledge"), recursive: true)
        Directory.create(Path("${stage}/audit"), recursive: true)
        teacherV2WriteFiles(stage, "rules", value.rules.files)
        teacherV2WriteFiles(stage, "skills", value.skills.files)
        teacherV2WriteFiles(stage, "knowledge", value.knowledge.files)
        teacherV2WriteFiles(stage, "audit", value.auditFiles)
        _ = teacherAtomicWrite("${stage}/candidate-set-manifest.json", manifest + "\n")
        _ = parseTeacherContextCandidateSetDirectoryV2(canonicalAllowed, stage,
            baseContextRoot: canonicalBase)
        rename(Path(stage), to: Path(target), overwrite: false); created = false
    } catch (e: Exception) {
        if (created) { try { teacherRemoveCreatedArtifactStage(output, stage) } catch (_: Exception) {} }
        throw e
    }
    manifest
}

private func teacherV2CombineClassificationHash(values: Array<String>): String {
    let sorted = values.clone(); sort(sorted); let seen = HashSet<String>(); var inventory = ""
    for (value in sorted) {
        if (!teacherV2Hash(value)) {
            throw IllegalArgumentException("candidate_classification_conflict")
        }
        if (seen.contains(value)) { continue }
        seen.add(value); inventory += "${String(value.toRuneArray()[7..])}  classification-${seen.size}.json\n"
    }
    "sha256:${teacherStableHash(inventory)}"
}

private func teacherV2CombineRuleFromFiles(files: Array<TeacherArtifactFile>, id: String,
    executions: Array<TeacherAssetFixtureExecution>): (TeacherRuleCandidate, TeacherContextAssetOperation) {
    try {
        let raw = teacherV2File(files, "${id}/candidate-manifest.json").trimAscii()
        let object = JsonValue.fromStr(raw).asObject()
        let operationRaw = teacherV2File(files, "${id}/operation.json").trimAscii()
        let operationObject = JsonValue.fromStr(operationRaw).asObject()
        let sourceHash = teacherV2String(object, "sourceEvidenceHash")
        let evidence = if (sourceHash.startsWith("sha256:")) {
            String(sourceHash.toRuneArray()[7..])
        } else { sourceHash }
        let classification = sealTeacherFailureAssetClassification(TeacherFailureAssetClassification(
            "ckb-completion-failure-classification-v2", evidence, "rules_gap", false, false, true,
            "missing_global_invariant", ""))
        let candidate = buildTeacherRuleCandidate(classification, id,
            teacherV2String(object, "conceptId"), teacherV2String(object, "title"),
            teacherV2String(object, "body"), teacherV2String(object, "trigger"),
            teacherV2String(object, "scope"), teacherV2Int(object, "priority"),
            teacherV2String(object, "sourceEvidenceKind"), sourceHash,
            TeacherRuleTestBundle(executions))
        let original = parseTeacherContextAssetOperation(operationRaw)
        let operation = if (!original.preservationPolicy.isEmpty()) { original } else { TeacherContextAssetOperation("rules", id,
            teacherV2String(operationObject, "operation"),
            teacherV2String(operationObject, "expectedOldHash"), candidate.canonicalHash) }
        (candidate, operation)
    } catch (e: IllegalArgumentException) { throw e }
    catch (_: Exception) { throw IllegalArgumentException("candidate_lane_hash_mismatch") }
}

private func teacherV2CombineSkillFromFiles(files: Array<TeacherArtifactFile>, id: String,
    executions: Array<TeacherAssetFixtureExecution>): (TeacherSkillCandidate, TeacherContextAssetOperation) {
    try {
        let object = JsonValue.fromStr(
            teacherV2File(files, "${id}/candidate-manifest.json").trimAscii()).asObject()
        let operationObject = JsonValue.fromStr(
            teacherV2File(files, "${id}/operation.json").trimAscii()).asObject()
        let fixtures = ArrayList<TeacherSkillFixture>()
        for (execution in executions) {
            if (!execution.passed || execution.fixtureHash != teacherAssetFixtureHash(execution.fixture) ||
                execution.actualEvidence != execution.fixture.expectedEvidence ||
                execution.transcriptHash !=
                    "sha256:${teacherStableHash(teacherTranscriptSemantic(execution.transcript))}") {
                throw IllegalArgumentException("candidate_test_evidence_invalid")
            }
            if (execution.fixture.kind == "unit") { continue }
            fixtures.add(TeacherSkillFixture(execution.fixture.fixtureId, execution.fixture.content,
                execution.actualEvidence, sourceClass: execution.fixture.sourceClass,
                kind: execution.fixture.kind, fixturePath: "tests/${execution.fixture.fixtureId}.txt",
                targetVersion: "1.0.0", benchmarkDerived: false, passed: true))
        }
        let evidence = "sha256:${teacherStableHash("candidate-revalidation")}"
        let input = TeacherCompletionFailureInput("candidate-revalidation", "none", "none",
            "completion-only-v1", evidence, "fail", "fail", "wrong_answer",
            "candidate revalidation", "humaneval_164_derived", evidence)
        let classification = TeacherFailureClassification(evidence, "mixed_gap", true, true, evidence)
        let candidate = buildTeacherSkillCandidate(input, classification, id,
            teacherV2String(object, "version"), teacherV2String(object, "title"),
            teacherV2String(object, "procedure"), teacherV2String(object, "sourceCategory"),
            teacherV2String(object, "applicability"), buildTeacherSkillTestBundle(fixtures.toArray()),
            candidateOrigin: "p6_failure_derived")
        let original = parseTeacherContextAssetOperation(teacherV2File(files, "${id}/operation.json").trimAscii())
        let operation = TeacherContextAssetOperation("skills", id,
            original.operation, original.expectedOldHash, candidate.contentHash,
            preservationPolicy: original.preservationPolicy, preservationContractHash: original.preservationContractHash,
            preservationReviewHash: original.preservationReviewHash)
        (candidate, operation)
    } catch (e: IllegalArgumentException) { throw e }
    catch (_: Exception) { throw IllegalArgumentException("candidate_lane_hash_mismatch") }
}

private func teacherV2CombineExecutionsPassed(values: Array<TeacherAssetFixtureExecution>): Bool {
    if (values.isEmpty()) { return false }
    for (value in values) {
        if (!value.passed || value.exitCode != 0 || value.actualEvidence != value.fixture.expectedEvidence) {
            return false
        }
    }
    true
}

private func teacherV2RevalidationFixturesMatch(files: Array<TeacherArtifactFile>,
    assetIds: Array<String>, fixtures: Array<TeacherAssetFixture>, lane!: String = "rules"): Bool {
    let expected = HashMap<String, String>()
    for (fixture in fixtures) {
        if (expected.contains(fixture.fixtureId)) { return false }
        expected.add(fixture.fixtureId, renderTeacherAssetFixture(fixture))
    }
    if (expected.isEmpty()) { return false }
    for (assetId in assetIds) {
        var count: Int64 = 0
        for (file in files) {
            let fixturePrefix = if (lane == "rules") { "${assetId}/tests/" }
                else { "${assetId}/executions/" }
            if (!file.path.startsWith(fixturePrefix) ||
                !file.path.endsWith("/fixture.json")) { continue }
            let object = try { JsonValue.fromStr(file.content.trimAscii()).asObject() }
                catch (_: Exception) { return false }
            let fixtureId = teacherV2String(object, "fixtureId")
            match (expected.get(fixtureId)) {
                case Some(value) => if (file.content != value + "\n") { return false }
                case None => return false
            }
            count += 1
        }
        if (count != fixtures.size) { return false }
    }
    true
}

// Re-runs one sealed candidate's execution-bound lanes against a new validation identity.
// Every semantic projection is reconstructed from its operations and must remain byte-for-byte unchanged.
public func revalidateTeacherContextCandidateSetV2(
    request: TeacherContextCandidateCombineRequestV2): TeacherContextCandidateSetV2 {
    if (request.sourceExports.size != 1 ||
        request.fixtureExecutor.executorKind() != "student_completion_non_humaneval" ||
        !teacherArtifactSafeComponent(request.candidateSetId)) {
        throw IllegalArgumentException("candidate_revalidate_invalid")
    }
    let output = teacherResolveArtifactInput(request.allowedRoot, request.outputRoot, directory: true)
    if (exists(Path("${output}/${request.candidateSetId}"))) {
        throw IllegalArgumentException("candidate_output_exists")
    }
    let base = loadTeacherContextBaseStateV2(request.allowedRoot, request.baseContextRoot)
    let closure = bindTeacherContextSourceClosureToBase(request.sourceClosure, base.closureBindings)
    if (closure.manifest.sourceKind != "completion_failures") {
        throw IllegalArgumentException("candidate_lane_lineage_invalid")
    }
    let identity = request.fixtureExecutor.validationIdentity()
    if (identity.identityHash != request.fixtureExecutor.providerIdentityHash() ||
        identity.modelVersion != request.fixtureExecutor.modelVersion()) {
        throw IllegalArgumentException("student_validation_identity_mismatch")
    }
    let candidate = parseTeacherContextCandidateSetDirectoryV2(request.allowedRoot,
        request.sourceExports[0],
        baseContextRoot: request.baseContextRoot)
    if (candidate.validationLevel != "student_validated" ||
        candidate.baseCompositeHash != base.compositeHash ||
        (!candidate.rules.eligible && !candidate.skills.eligible) ||
        (!candidate.rules.eligible && candidate.rules.hash != base.rulesHash) ||
        (!candidate.skills.eligible && candidate.skills.hash != base.skillsHash) ||
        (!candidate.knowledge.eligible && (candidate.knowledge.hash != base.knowledgeHash ||
            candidate.knowledgeTargetVersion != base.knowledgeVersion)) ||
        candidate.sourceEvidenceManifestHash != closure.manifest.sourceManifestHash ||
        candidate.sourceClosureHash != closure.sourceClosureHash ||
        candidate.protectedClosureHash != closure.protectedClosureHash) {
        throw IllegalArgumentException("candidate_base_composite_mismatch")
    }
    let ids = HashSet<String>()
    for (file in candidate.rules.files) {
        let parts = file.path.split("/")
        if (!parts.isEmpty()) { ids.add(parts[0]) }
    }
    if (candidate.rules.eligible && ids.isEmpty()) {
        throw IllegalArgumentException("candidate_revalidate_invalid")
    }
    let sortedIds = ids.toArray(); sort(sortedIds)
    if (candidate.rules.eligible &&
        !teacherV2RevalidationFixturesMatch(candidate.rules.files, sortedIds, request.fixtures)) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }
    var projectedAssets = base.rulesAssets
    let changedRules = ArrayList<String>()
    for (id in sortedIds) {
        let operationObject = JsonValue.fromStr(
            teacherV2File(candidate.rules.files, "${id}/operation.json").trimAscii()).asObject()
        let manifestObject = JsonValue.fromStr(
            teacherV2File(candidate.rules.files, "${id}/candidate-manifest.json").trimAscii()).asObject()
        let sourceHash = teacherV2String(manifestObject, "sourceEvidenceHash")
        if (!closure.manifest.sourceHashes.contains(sourceHash)) {
            throw IllegalArgumentException("candidate_source_closure_mismatch")
        }
        let operation = buildTeacherContextAssetOperation("rules", id,
            teacherV2String(operationObject, "operation"),
            teacherV2String(operationObject, "expectedOldHash"),
            teacherV2String(operationObject, "newHash"), base.rulesAssets)
        let single = teacherV2File(candidate.rules.files, "${id}/AGENTS.md")
        let fragment = String(single.toRuneArray()["# Student Rules\n".toRuneArray().size..])
        changedRules.add(fragment)
        projectedAssets = applyTeacherContextAssetOperation(projectedAssets, operation, fragment,
            priority: teacherV2Int(manifestObject, "priority"))
    }
    let projectedVisible = if (candidate.rules.eligible) {
        teacherContextAssetProjection("rules", projectedAssets)
    } else { base.rulesVisible }
    if (projectedVisible != candidate.rules.visibleContent ||
        "sha256:${teacherStableHash(projectedVisible)}" != candidate.rules.hash) {
        throw IllegalArgumentException("candidate_lane_hash_mismatch")
    }
    let executions = if (candidate.rules.eligible) {
        executeTeacherAssetFixtureBundle(request.fixtures, request.fixtureExecutor,
            buildTeacherAssetValidationTarget("rules", projectedVisible, base.compositeHash, identity))
    } else { Array<TeacherAssetFixtureExecution>() }
    if (candidate.rules.eligible && !teacherV2CombineExecutionsPassed(executions)) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }
    let files = ArrayList<TeacherArtifactFile>(); var finalAssets = base.rulesAssets
    for (id in sortedIds) {
        let rebuilt = teacherV2CombineRuleFromFiles(candidate.rules.files, id, executions)
        let checked = buildTeacherContextAssetOperation("rules", id, rebuilt[1].operation,
            rebuilt[1].expectedOldHash, rebuilt[0].canonicalHash, base.rulesAssets)
        let operation = if (!rebuilt[1].preservationPolicy.isEmpty()) {
            if (rebuilt[1].newHash != checked.newHash) { throw IllegalArgumentException("candidate_test_evidence_invalid") }
            rebuilt[1]
        } else { checked }
        for (file in teacherRuleCandidateArtifactFiles(rebuilt[0], operation)) { files.add(file) }
        if (!operation.preservationPolicy.isEmpty()) {
            for (leaf in ["preservation-contract.json", "preservation-review.json"]) {
                files.add(TeacherArtifactFile("${id}/${leaf}", teacherV2File(candidate.rules.files, "${id}/${leaf}")))
            }
        }
        let single = renderTeacherAgentsMarkdown([rebuilt[0]])
        let fragment = String(single.toRuneArray()["# Student Rules\n".toRuneArray().size..])
        finalAssets = applyTeacherContextAssetOperation(finalAssets, operation, fragment,
            priority: rebuilt[0].priority)
    }
    let visible = teacherContextAssetProjection("rules", finalAssets)
    if (visible != projectedVisible) { throw IllegalArgumentException("candidate_test_evidence_invalid") }
    let rules = if (candidate.rules.eligible) {
        TeacherContextLaneV2(true, "sha256:${teacherStableHash(visible)}",
            teacherContextLaneTreeHashV2(files.toArray()), finalAssets.size,
            candidate.rules.lineage, visible, files.toArray())
    } else { candidate.rules }

    let skillIds = HashSet<String>()
    for (file in candidate.skills.files) {
        let parts = file.path.split("/")
        if (!parts.isEmpty()) { skillIds.add(parts[0]) }
    }
    if (candidate.skills.eligible && skillIds.isEmpty()) {
        throw IllegalArgumentException("candidate_revalidate_invalid")
    }
    let sortedSkillIds = skillIds.toArray(); sort(sortedSkillIds)
    if (candidate.skills.eligible && !teacherV2RevalidationFixturesMatch(candidate.skills.files,
        sortedSkillIds, request.fixtures, lane: "skills")) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }
    var projectedSkillAssets = base.skillsAssets
    let changedSkills = ArrayList<String>()
    for (id in sortedSkillIds) {
        let operationObject = JsonValue.fromStr(
            teacherV2File(candidate.skills.files, "${id}/operation.json").trimAscii()).asObject()
        let manifestObject = JsonValue.fromStr(
            teacherV2File(candidate.skills.files, "${id}/candidate-manifest.json").trimAscii()).asObject()
        let operation = buildTeacherContextAssetOperation("skills", id,
            teacherV2String(operationObject, "operation"),
            teacherV2String(operationObject, "expectedOldHash"),
            teacherV2String(operationObject, "newHash"), base.skillsAssets)
        let changedSkill = teacherV2File(candidate.skills.files, "${id}/SKILL.md")
        changedSkills.add(changedSkill)
        projectedSkillAssets = applyTeacherContextAssetOperation(projectedSkillAssets, operation,
            changedSkill, replacement: Some<TeacherContextBaseAssetIdentity>(
                teacherV2SkillIdentityFromFiles(candidate.skills.files, id)))
        if (teacherV2String(manifestObject, "id") != id) {
            throw IllegalArgumentException("candidate_lane_hash_mismatch")
        }
    }
    let projectedSkillVisible = if (candidate.skills.eligible) {
        teacherContextAssetProjection("skills", projectedSkillAssets,
            skillProjectionPolicy: candidate.skillProjectionPolicy)
    } else { base.skillsVisible }
    if (projectedSkillVisible != candidate.skills.visibleContent ||
        "sha256:${teacherStableHash(projectedSkillVisible)}" != candidate.skills.hash) {
        throw IllegalArgumentException("candidate_lane_hash_mismatch")
    }
    let skillExecutions = if (candidate.skills.eligible) {
        executeTeacherAssetFixtureBundle(request.fixtures, request.fixtureExecutor,
            buildTeacherAssetValidationTarget("skills", projectedSkillVisible,
                base.compositeHash, identity))
    } else { Array<TeacherAssetFixtureExecution>() }
    if (candidate.skills.eligible && !teacherV2CombineExecutionsPassed(skillExecutions)) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }
    let skillFiles = ArrayList<TeacherArtifactFile>(); var finalSkillAssets = base.skillsAssets
    for (id in sortedSkillIds) {
        let rebuilt = teacherV2CombineSkillFromFiles(candidate.skills.files, id, skillExecutions)
        let oldManifest = JsonValue.fromStr(teacherV2File(candidate.skills.files,
            "${id}/candidate-manifest.json").trimAscii()).asObject()
        if (rebuilt[0].contentHash != teacherV2String(oldManifest, "candidateContentHash")) {
            throw IllegalArgumentException("candidate_test_evidence_invalid")
        }
        _ = buildTeacherContextAssetOperation("skills", id, rebuilt[1].operation,
            rebuilt[1].expectedOldHash, rebuilt[0].contentHash, base.skillsAssets)
        let operation = rebuilt[1]
        for (file in teacherSkillCandidateArtifactFiles(rebuilt[0], operation,
            executions: skillExecutions)) { skillFiles.add(file) }
        if (!operation.preservationPolicy.isEmpty()) {
            for (leaf in ["preservation-contract.json", "preservation-review.json"]) {
                skillFiles.add(TeacherArtifactFile("${id}/${leaf}", teacherV2File(candidate.skills.files, "${id}/${leaf}")))
            }
        }
        finalSkillAssets = applyTeacherContextAssetOperation(finalSkillAssets, operation,
            renderCandidateSkillExport(rebuilt[0]), replacement: Some<TeacherContextBaseAssetIdentity>(
                teacherContextSkillIdentity(rebuilt[0])))
    }
    let skillVisible = if (candidate.skills.eligible) {
        teacherContextAssetProjection("skills", finalSkillAssets,
            skillProjectionPolicy: candidate.skillProjectionPolicy)
    } else { base.skillsVisible }
    if (skillVisible != projectedSkillVisible) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }
    let skills = if (candidate.skills.eligible) {
        TeacherContextLaneV2(true, "sha256:${teacherStableHash(skillVisible)}",
            teacherContextLaneTreeHashV2(skillFiles.toArray()), finalSkillAssets.size,
            candidate.skills.lineage, skillVisible, skillFiles.toArray())
    } else { candidate.skills }
    let knowledge = candidate.knowledge
    let protected = ArrayList<String>()
    for (value in closure.protectedArtifacts) { protected.add(value) }
    for (value in base.protectedArtifacts) { protected.add(value) }
    let changedKnowledge = if (candidate.knowledge.eligible) { knowledge.visibleContent } else { "" }
    if (!auditTeacherIncrementalAssetCombinationLeakage(
        teacherJoin(changedRules.toArray(), "\n"), teacherJoin(changedSkills.toArray(), "\n"),
        changedKnowledge, visible, skillVisible, changedKnowledge,
        protected.toArray()).passed) { throw IllegalArgumentException("protected_asset_combination") }
    let revalidated = sealTeacherContextCandidateSetV2(request.candidateSetId, base.compositeHash,
        "student_validated", candidate.classificationManifestHash, closure, rules, skills,
        knowledge, candidate.knowledgeTargetVersion, skillProjectionPolicy: candidate.skillProjectionPolicy)
    _ = exportTeacherContextCandidateSetV2(revalidated, request.allowedRoot, request.outputRoot,
        baseContextRoot: request.baseContextRoot)
    revalidated
}

// Combines only sibling rule deltas. Skills and knowledge must remain inherited; this keeps
// the operation merge unambiguous while still producing one freshly validated projection.
public func combineTeacherContextCandidateSetsV2(
    request: TeacherContextCandidateCombineRequestV2): TeacherContextCandidateSetV2 {
    if (request.sourceExports.size < 2 || request.sourceExports.size > 16 ||
        request.fixtureExecutor.executorKind() != "student_completion_non_humaneval" ||
        !teacherArtifactSafeComponent(request.candidateSetId)) {
        throw IllegalArgumentException("candidate_combine_invalid")
    }
    // The exported reader requires complete rule-local category evidence. Reject an
    // incomplete shared bundle before invoking the Student provider for every fixture.
    validateTeacherPipelineFixtureCoverage("rules", request.fixtures)
    let base = loadTeacherContextBaseStateV2(request.allowedRoot, request.baseContextRoot)
    let closure = bindTeacherContextSourceClosureToBase(request.sourceClosure, base.closureBindings)
    if (closure.manifest.sourceKind != "completion_failures") {
        throw IllegalArgumentException("candidate_lane_lineage_invalid")
    }
    let identity = request.fixtureExecutor.validationIdentity()
    if (identity.identityHash != request.fixtureExecutor.providerIdentityHash() ||
        identity.modelVersion != request.fixtureExecutor.modelVersion()) {
        throw IllegalArgumentException("student_validation_identity_mismatch")
    }
    let sourceSeen = HashSet<String>(); let ids = HashSet<String>()
    let sourceRules = ArrayList<(Array<TeacherArtifactFile>, String)>()
    let classifications = ArrayList<String>()
    for (source in request.sourceExports) {
        let canonical = teacherResolveArtifactInput(request.allowedRoot, source, directory: true)
        if (sourceSeen.contains(canonical)) { throw IllegalArgumentException("candidate_combine_invalid") }
        sourceSeen.add(canonical)
        try {
            let sourceManifest = JsonValue.fromStr(teacherReadUtf8File(
                "${canonical}/candidate-set-manifest.json").trimAscii()).asObject()
            if (teacherV2String(sourceManifest, "baseCompositeHash") != base.compositeHash) {
                throw IllegalArgumentException("candidate_base_composite_mismatch")
            }
        } catch (e: IllegalArgumentException) { throw e }
        catch (_: Exception) { throw IllegalArgumentException("candidate_set_schema_invalid") }
        let candidate = parseTeacherContextCandidateSetDirectoryV2(request.allowedRoot, source,
            baseContextRoot: request.baseContextRoot)
        if (candidate.validationLevel != "student_validated" ||
            candidate.baseCompositeHash != base.compositeHash || !candidate.rules.eligible ||
            candidate.skills.eligible || candidate.knowledge.eligible ||
            candidate.skills.hash != base.skillsHash || candidate.knowledge.hash != base.knowledgeHash ||
            candidate.knowledgeTargetVersion != base.knowledgeVersion) {
            throw IllegalArgumentException("candidate_base_composite_mismatch")
        }
        classifications.add(candidate.classificationManifestHash)
        let localIds = HashSet<String>()
        for (file in candidate.rules.files) {
            let parts = file.path.split("/")
            if (!parts.isEmpty()) { localIds.add(parts[0]) }
            if (file.path.endsWith("/execution.json")) {
                let execution = JsonValue.fromStr(file.content.trimAscii()).asObject()
                if (teacherV2String(execution, "providerIdentityHash") != identity.identityHash ||
                    teacherV2String(execution, "modelVersion") != identity.modelVersion) {
                    throw IllegalArgumentException("student_validation_identity_mismatch")
                }
            }
        }
        for (id in localIds) {
            if (ids.contains(id)) { throw IllegalArgumentException("candidate_operation_conflict") }
            let ruleManifest = JsonValue.fromStr(teacherV2File(candidate.rules.files,
                "${id}/candidate-manifest.json").trimAscii()).asObject()
            if (!closure.manifest.sourceHashes.contains(
                teacherV2String(ruleManifest, "sourceEvidenceHash"))) {
                throw IllegalArgumentException("candidate_source_closure_mismatch")
            }
            ids.add(id); sourceRules.add((candidate.rules.files, id))
        }
    }
    if (ids.isEmpty()) { throw IllegalArgumentException("candidate_combine_invalid") }

    // Build the exact final projection from sibling semantic content before any new execution.
    var projectedAssets = base.rulesAssets
    let changedRules = ArrayList<String>()
    for (entry in sourceRules) {
        let oldOperation = JsonValue.fromStr(
            teacherV2File(entry[0], "${entry[1]}/operation.json").trimAscii()).asObject()
        let oldManifest = JsonValue.fromStr(
            teacherV2File(entry[0], "${entry[1]}/candidate-manifest.json").trimAscii()).asObject()
        let operation = buildTeacherContextAssetOperation("rules", entry[1],
            teacherV2String(oldOperation, "operation"), teacherV2String(oldOperation, "expectedOldHash"),
            teacherV2String(oldOperation, "newHash"), base.rulesAssets)
        let single = teacherV2File(entry[0], "${entry[1]}/AGENTS.md")
        let fragment = String(single.toRuneArray()["# Student Rules\n".toRuneArray().size..])
        changedRules.add(fragment)
        projectedAssets = applyTeacherContextAssetOperation(projectedAssets, operation, fragment,
            priority: teacherV2Int(oldManifest, "priority"))
    }
    let projectedVisible = teacherContextAssetProjection("rules", projectedAssets)
    // A sibling merge changes the reviewed model view. Reject a stale review
    // before executing any new fixture instead of carrying it to a new view.
    for (entry in sourceRules) {
        let operation = parseTeacherContextAssetOperation(teacherV2File(entry[0], "${entry[1]}/operation.json").trimAscii())
        if (!operation.preservationPolicy.isEmpty()) {
            let review = parseTeacherRulePreservationReview(teacherV2File(entry[0], "${entry[1]}/preservation-review.json").trimAscii())
            if (review.modelViewHash != "sha256:${teacherStableHash(projectedVisible)}") {
                throw IllegalArgumentException("rule_preservation_review_mismatch")
            }
        }
    }
    let executions = executeTeacherAssetFixtureBundle(request.fixtures, request.fixtureExecutor,
        buildTeacherAssetValidationTarget("rules", projectedVisible, base.compositeHash, identity))
    if (!teacherV2CombineExecutionsPassed(executions)) {
        throw IllegalArgumentException("candidate_test_evidence_invalid")
    }

    let files = ArrayList<TeacherArtifactFile>(); var finalAssets = base.rulesAssets
    for (entry in sourceRules) {
        let rebuilt = teacherV2CombineRuleFromFiles(entry[0], entry[1], executions)
        let checked = buildTeacherContextAssetOperation("rules", entry[1], rebuilt[1].operation,
            rebuilt[1].expectedOldHash, rebuilt[0].canonicalHash, base.rulesAssets)
        let operation = if (!rebuilt[1].preservationPolicy.isEmpty()) {
            if (rebuilt[1].newHash != checked.newHash) { throw IllegalArgumentException("candidate_test_evidence_invalid") }
            rebuilt[1]
        } else { checked }
        for (file in teacherRuleCandidateArtifactFiles(rebuilt[0], operation)) { files.add(file) }
        if (!operation.preservationPolicy.isEmpty()) {
            for (leaf in ["preservation-contract.json", "preservation-review.json"]) {
                files.add(TeacherArtifactFile("${entry[1]}/${leaf}", teacherV2File(entry[0], "${entry[1]}/${leaf}")))
            }
        }
        let single = renderTeacherAgentsMarkdown([rebuilt[0]])
        let fragment = String(single.toRuneArray()["# Student Rules\n".toRuneArray().size..])
        finalAssets = applyTeacherContextAssetOperation(finalAssets, operation, fragment,
            priority: rebuilt[0].priority)
    }
    let visible = teacherContextAssetProjection("rules", finalAssets)
    if (visible != projectedVisible) { throw IllegalArgumentException("candidate_test_evidence_invalid") }
    let rules = TeacherContextLaneV2(true, "sha256:${teacherStableHash(visible)}",
        teacherContextLaneTreeHashV2(files.toArray()), finalAssets.size,
        "humaneval_164_derived", visible, files.toArray())
    let skills = TeacherContextLaneV2(false, base.skillsHash, teacherContextLaneTreeHashV2([]),
        base.skillsCount, base.skillsLineage, base.skillsVisible, [])
    let knowledge = TeacherContextLaneV2(false, base.knowledgeHash, teacherContextLaneTreeHashV2([]),
        1, base.knowledgeLineage, base.knowledgeVisible, [])
    let protected = ArrayList<String>()
    for (value in closure.protectedArtifacts) { protected.add(value) }
    for (value in base.protectedArtifacts) { protected.add(value) }
    if (!auditTeacherIncrementalAssetCombinationLeakage(
        teacherJoin(changedRules.toArray(), "\n"), "", "", visible, base.skillsVisible,
        "", protected.toArray()).passed) {
        throw IllegalArgumentException("protected_asset_combination")
    }
    let candidate = sealTeacherContextCandidateSetV2(request.candidateSetId, base.compositeHash,
        "student_validated", teacherV2CombineClassificationHash(classifications.toArray()),
        closure, rules, skills, knowledge, base.knowledgeVersion, skillProjectionPolicy: base.skillProjectionPolicy)
    _ = exportTeacherContextCandidateSetV2(candidate, request.allowedRoot, request.outputRoot,
        baseContextRoot: request.baseContextRoot)
    candidate
}

private func teacherV2ApprovalEscape(value: String): String {
    value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
        .replace("\r", "\\r").replace("\t", "\\t")
}

private func teacherRenderContextApprovalV2(candidate: TeacherContextCandidateSetV2,
    decision: String, reviewer: String, reason: String, approvedAtUtc: String): String {
    if (!["approve", "reject"].contains(decision) || reviewer.isEmpty() || reason.isEmpty() ||
        approvedAtUtc.isEmpty()) { throw IllegalArgumentException("candidate_approval_rejected") }
    "{\"schemaVersion\":\"teacher-student-context-approval-v2\"," +
        "\"candidateSetHash\":\"${candidate.candidateSetHash}\",\"assetInventoryHash\":\"${candidate.assetInventoryHash}\"," +
        "\"rulesHash\":\"${candidate.rules.hash}\",\"rulesTreeHash\":\"${candidate.rules.treeHash}\"," +
        "\"skillsHash\":\"${candidate.skills.hash}\",\"skillsTreeHash\":\"${candidate.skills.treeHash}\"," +
        "\"knowledgeCandidateHash\":\"${candidate.knowledge.hash}\",\"knowledgeTreeHash\":\"${candidate.knowledge.treeHash}\"," +
        "\"sourceClosureHash\":\"${candidate.sourceClosureHash}\",\"protectedClosureHash\":\"${candidate.protectedClosureHash}\"," +
        "\"combinationAuditHash\":\"${candidate.combinationAuditHash}\",\"decision\":\"${decision}\"," +
        "\"reviewer\":\"${teacherV2ApprovalEscape(reviewer)}\",\"reason\":\"${teacherV2ApprovalEscape(reason)}\"," +
        "\"approvedAtUtc\":\"${teacherV2ApprovalEscape(approvedAtUtc)}\"}"
}

public func approveTeacherContextCandidateSetV2(allowedRoot: String, candidatePath: String,
    sourceRoot: String, protectedRoot: String, baseContextRoot: String,
    decision: String, reviewer: String,
    reason: String, approvedAtUtc: String): String {
    let candidate = parseTeacherContextCandidateSetDirectoryV2(allowedRoot, candidatePath,
        baseContextRoot: baseContextRoot)
    let loadedClosure = loadTeacherContextSourceClosure(allowedRoot, sourceRoot, protectedRoot)
    let closure = if (baseContextRoot == "none") { loadedClosure } else {
        bindTeacherContextSourceClosureToBase(loadedClosure,
            loadTeacherContextBaseStateV2(allowedRoot, baseContextRoot).closureBindings)
    }
    if (closure.manifest.sourceManifestHash != candidate.sourceEvidenceManifestHash ||
        closure.sourceClosureHash != candidate.sourceClosureHash ||
        closure.protectedClosureHash != candidate.protectedClosureHash) {
        throw IllegalArgumentException("candidate_approval_hash_mismatch")
    }
    teacherRenderContextApprovalV2(candidate, decision, reviewer, reason, approvedAtUtc)
}

public func validateTeacherContextApprovalV2(raw: String,
    candidate: TeacherContextCandidateSetV2): String {
    try {
        let object = JsonValue.fromStr(raw).asObject()
        if (object.getFields().size != 16 ||
            teacherV2String(object, "schemaVersion") != "teacher-student-context-approval-v2") {
            throw IllegalArgumentException("candidate_approval_hash_mismatch")
        }
        let decision = teacherV2String(object, "decision")
        let expected = teacherRenderContextApprovalV2(candidate, decision,
            teacherV2String(object, "reviewer"), teacherV2String(object, "reason"),
            teacherV2String(object, "approvedAtUtc"))
        if (raw != expected || teacherV2String(object, "candidateSetHash") != candidate.candidateSetHash ||
            teacherV2String(object, "assetInventoryHash") != candidate.assetInventoryHash ||
            teacherV2String(object, "rulesHash") != candidate.rules.hash ||
            teacherV2String(object, "rulesTreeHash") != candidate.rules.treeHash ||
            teacherV2String(object, "skillsHash") != candidate.skills.hash ||
            teacherV2String(object, "skillsTreeHash") != candidate.skills.treeHash ||
            teacherV2String(object, "knowledgeCandidateHash") != candidate.knowledge.hash ||
            teacherV2String(object, "knowledgeTreeHash") != candidate.knowledge.treeHash ||
            teacherV2String(object, "sourceClosureHash") != candidate.sourceClosureHash ||
            teacherV2String(object, "protectedClosureHash") != candidate.protectedClosureHash ||
            teacherV2String(object, "combinationAuditHash") != candidate.combinationAuditHash) {
            throw IllegalArgumentException("candidate_approval_hash_mismatch")
        }
        decision
    } catch (e: IllegalArgumentException) { throw e }
    catch (_: Exception) { throw IllegalArgumentException("candidate_approval_hash_mismatch") }
}

func teacherParseContextCandidateFilesV2(raw: String, rulesFiles: Array<TeacherArtifactFile>,
    skillsFiles: Array<TeacherArtifactFile>, knowledgeFiles: Array<TeacherArtifactFile>,
    auditFiles: Array<TeacherArtifactFile>, base: ?TeacherContextBaseStateV2): TeacherContextCandidateSetV2 {
    let object = JsonValue.fromStr(raw).asObject()
    let policy = teacherV2SkillProjectionPolicy(object)
    let baseHash = teacherV2String(object, "baseCompositeHash")
    match (base) {
        case Some(value) =>
            if (baseHash != value.compositeHash || (policy != value.skillProjectionPolicy &&
                (value.skillProjectionPolicy != "full-skill-v1" || !teacherV2Bool(object, "skillsEligible")))) {
                throw IllegalArgumentException("candidate_base_composite_mismatch")
            }
        case None => if (baseHash != "none") { throw IllegalArgumentException("candidate_base_composite_mismatch") }
    }
        let classificationHash = teacherV2String(object, "classificationManifestHash")
        let rules = teacherV2DeriveLane("rules", rulesFiles, object, baseHash, classificationHash, base)
        let skills = teacherV2DeriveLane("skills", skillsFiles, object, baseHash, classificationHash, base)
        let knowledge = teacherV2DeriveKnowledge(knowledgeFiles, object, baseHash, classificationHash, base)
        teacherV2ValidateExecutionMode(teacherV2String(object, "validationLevel"),
            baseHash, rules, skills)
        let sealed = teacherSealContextCandidateSetV2(teacherV2String(object, "candidateSetId"),
            teacherV2String(object, "baseCompositeHash"), teacherV2String(object, "validationLevel"),
            teacherV2String(object, "sourceEvidenceManifestHash"),
            teacherV2String(object, "classificationManifestHash"),
            teacherV2String(object, "sourceClosureHash"), teacherV2String(object, "protectedClosureHash"),
            rules, skills, knowledge, teacherV2String(object, "knowledgeTargetVersion"), auditFiles,
            skillProjectionPolicy: policy)
        teacherV2ValidateAudit(auditFiles, sealed.sourceEvidenceManifestHash,
            sealed.sourceClosureHash, sealed.protectedClosureHash)
        if (teacherV2String(object, "assetInventoryHash") != sealed.assetInventoryHash ||
            teacherV2String(object, "combinationAuditHash") != sealed.combinationAuditHash ||
            teacherV2String(object, "candidateSetHash") != sealed.candidateSetHash ||
            raw != renderTeacherContextCandidateSetManifestV2(sealed)) {
            throw IllegalArgumentException("candidate_set_hash_mismatch")
        }
        sealed
}

func teacherRebindSkillCandidateFilesV2(candidate: TeacherContextCandidateSetV2,
    files: Array<TeacherArtifactFile>, base: TeacherContextBaseStateV2): TeacherContextCandidateSetV2 {
    let skills = TeacherContextLaneV2(true, candidate.skills.hash, teacherContextLaneTreeHashV2(files),
        candidate.skills.count, candidate.skills.lineage, candidate.skills.visibleContent, files)
    let sealed = teacherSealContextCandidateSetV2(candidate.candidateSetId, candidate.baseCompositeHash,
        candidate.validationLevel, candidate.sourceEvidenceManifestHash, candidate.classificationManifestHash,
        candidate.sourceClosureHash, candidate.protectedClosureHash, candidate.rules, skills, candidate.knowledge,
        candidate.knowledgeTargetVersion, candidate.auditFiles, skillProjectionPolicy: candidate.skillProjectionPolicy)
    teacherParseContextCandidateFilesV2(renderTeacherContextCandidateSetManifestV2(sealed),
        sealed.rules.files, files, sealed.knowledge.files, sealed.auditFiles, Some(base))
}

func teacherRebindRuleCandidateFilesV2(candidate: TeacherContextCandidateSetV2,
    files: Array<TeacherArtifactFile>, base: TeacherContextBaseStateV2): TeacherContextCandidateSetV2 {
    let rules = TeacherContextLaneV2(true, candidate.rules.hash, teacherContextLaneTreeHashV2(files),
        candidate.rules.count, candidate.rules.lineage, candidate.rules.visibleContent, files)
    let sealed = teacherSealContextCandidateSetV2(candidate.candidateSetId, candidate.baseCompositeHash,
        candidate.validationLevel, candidate.sourceEvidenceManifestHash, candidate.classificationManifestHash,
        candidate.sourceClosureHash, candidate.protectedClosureHash, rules, candidate.skills, candidate.knowledge,
        candidate.knowledgeTargetVersion, candidate.auditFiles, skillProjectionPolicy: candidate.skillProjectionPolicy)
    teacherParseContextCandidateFilesV2(renderTeacherContextCandidateSetManifestV2(sealed),
        files, sealed.skills.files, sealed.knowledge.files, sealed.auditFiles, Some(base))
}
