package cangjie_teacher

import std.collection.*

public class LeakageAuditResult {
    public let passed: Bool
    public let violations: Array<String>
    public init(passed: Bool, violations: Array<String>) { this.passed = passed; this.violations = violations }
}

private func normalizedTokens(value: String): Array<String> {
    let out = ArrayList<String>()
    let seen = HashSet<String>()
    let raw = teacherLeakageNormalize(value).split(" ")
    for (token in raw) {
        if (token.toRuneArray().size >= 3 && !seen.contains(token)) { seen.add(token); out.add(token) }
    }
    return out.toArray()
}

private func teacherLeakageNormalize(value: String): String {
    let parts = ArrayList<String>()
    for (part in value.toAsciiLower().replace("\n", " ").replace("\t", " ").replace("\r", " ")
        .replace("(", " ").replace(")", " ").replace("{", " ").replace("}", " ")
        .replace("[", " ").replace("]", " ").replace(",", " ").replace(";", " ")
        .replace(":", " ").replace(".", " ").split(" ")) {
        if (!part.isEmpty()) { parts.add(part) }
    }
    teacherJoin(parts.toArray(), " ")
}

private func teacherLeakageWindowSimilar(material: String, artifactWindow: Array<Rune>,
    ignoredPrefixRunes: Int64): Bool {
    let gramSize: Int64 = if (artifactWindow.size < 24) { 3 } else { 4 }
    if (artifactWindow.size < gramSize) { return false }
    let allTotal = artifactWindow.size - gramSize + 1
    var firstGram: Int64 = 0
    if (ignoredPrefixRunes >= gramSize) {
        firstGram = ignoredPrefixRunes - gramSize + 1
    }
    if (firstGram >= allTotal) { return false }
    let total = allTotal - firstGram
    var shared: Int64 = 0
    for (start in firstGram..allTotal) {
        if (material.contains(String(artifactWindow[start..start + gramSize]))) { shared += 1 }
    }
    shared * 100 >= total * 70
}

private func teacherLeakageLocalWindowSimilar(material: String, artifactWindow: Array<Rune>,
    ignoredPrefixRunes: Int64, inheritedMaterial: String): Bool {
    let gramSize: Int64 = if (artifactWindow.size < 24) { 3 } else { 4 }
    if (artifactWindow.size < gramSize) { return false }
    let allTotal = artifactWindow.size - gramSize + 1
    var firstGram: Int64 = 0
    if (ignoredPrefixRunes >= gramSize) {
        firstGram = ignoredPrefixRunes - gramSize + 1
    }
    if (firstGram >= allTotal) { return false }
    let total = allTotal - firstGram

    // Similar grams must occur in one local span. Counting them across the
    // whole rules/skills/knowledge projection lets unrelated lanes combine
    // scattered fragments into a false positive.
    let materialRunes = material.toRuneArray()
    if (materialRunes.size < gramSize) { return false }
    // Seven extra runes preserve near-copy detection when renderers insert a
    // small heading or separator inside an otherwise local protected span.
    let localLimit = artifactWindow.size + 7
    let materialWindowSize = if (materialRunes.size < localLimit) {
        materialRunes.size
    } else { localLimit }
    let materialLast = materialRunes.size - materialWindowSize
    var materialStart: Int64 = 0
    while (materialStart <= materialLast) {
        let local = String(materialRunes[materialStart..materialStart + materialWindowSize])
        var shared: Int64 = 0
        for (start in firstGram..allTotal) {
            if (local.contains(String(artifactWindow[start..start + gramSize]))) { shared += 1 }
        }
        if (shared * 100 >= total * 70) {
            if (inheritedMaterial.isEmpty()) { return true }
            var inheritedShared: Int64 = 0
            if (inheritedMaterial.contains(local)) { inheritedShared = shared }
            else {
                // Subtract only matching evidence explained by one contiguous public span.
                // Unmatched margins and repeated occurrences of an already public gram add no secret.
                let localRunes = local.toRuneArray()
                for (left in 0..=localRunes.size - gramSize) {
                    var right = localRunes.size
                    while (right >= left + gramSize) {
                        let witness = String(localRunes[left..right])
                        if (inheritedMaterial.contains(witness)) {
                            var accounted: Int64 = 0
                            for (start in firstGram..allTotal) {
                                if (witness.contains(String(artifactWindow[start..start + gramSize]))) {
                                    accounted += 1
                                }
                            }
                            if (accounted > inheritedShared) { inheritedShared = accounted }
                            break // A shorter span cannot account for more grams.
                        }
                        right -= 1
                    }
                    if (inheritedShared == shared) { break }
                }
            }
            if ((shared - inheritedShared) * 100 >= total * 70) { return true }
        }
        materialStart += 1
    }
    false
}

private func teacherProtectedArtifactSimilarWithWindowMode(material: String,
    protectedArtifact: String, localWindow: Bool, inheritedMaterial!: String = ""): Bool {
    let normalizedMaterial = teacherLeakageNormalize(material)
    let normalizedArtifact = teacherLeakageNormalize(protectedArtifact)
    // Only a verified, pre-existing context may supply inherited material. Default callers stay strict.
    let normalizedInherited = teacherLeakageNormalize(inheritedMaterial)
    let artifactRunes = normalizedArtifact.toRuneArray()
    let artifactTokens = normalizedTokens(normalizedArtifact)
    if (artifactRunes.size < 16) {
        // A protected identifier or visible literal can be a single short
        // token. Exact reuse is still authority leakage; public vocabulary
        // such as "Rune" remains below this distinctive-token threshold.
        return artifactRunes.size >= 8 && normalizedMaterial.contains(normalizedArtifact) &&
            (normalizedInherited.isEmpty() || !normalizedInherited.contains(normalizedArtifact))
    }
    if (normalizedMaterial.contains(normalizedArtifact)) {
        return normalizedInherited.isEmpty() || !normalizedInherited.contains(normalizedArtifact)
    }

    // A newly copied distinctive identifier cannot hide inside a much larger public artifact.
    if (!normalizedInherited.isEmpty()) {
        for (token in artifactTokens) {
            let runes = token.toRuneArray()
            var identifier = runes.size >= 8; var structured = false
            for (rune in runes) {
                let letter = rune >= r'a' && rune <= r'z'
                let digit = rune >= r'0' && rune <= r'9'
                if (!(letter || digit || rune == r'_')) { identifier = false }
                if (digit || rune == r'_') { structured = true }
            }
            // Ordinary observation words are not distinctive private identifiers.
            if (identifier && structured && normalizedMaterial.contains(token) &&
                !normalizedInherited.contains(token)) { return true }
        }
    }

    if (artifactTokens.size == 1 && normalizedArtifact.split(" ").size > 1) { return false }
    // Three complete distinctive tokens can bridge separate assets even when
    // their character grams are not adjacent. Preserve that combination
    // protection while keeping the legacy single-text audit unchanged.
    let minimumTokens: Int64 = if (localWindow) { 3 } else { 4 }
    if (artifactTokens.size >= minimumTokens) {
        var shared: Int64 = 0; var inheritedShared: Int64 = 0
        for (token in artifactTokens) {
            if (normalizedMaterial.contains(token)) { shared += 1 }
            if (normalizedInherited.contains(token)) { inheritedShared += 1 }
        }
        if (shared * 100 >= artifactTokens.size * 80 &&
            (normalizedInherited.isEmpty() || shared > inheritedShared)) { return true }
    }

    let windowSize: Int64 = if (artifactRunes.size < 24) { artifactRunes.size } else { 24 }
    let last = artifactRunes.size - windowSize
    // JSON artifacts commonly share only the schema envelope. Starting the
    // fuzzy window at that generic key can make unrelated schemas look alike;
    // later windows still protect every distinctive payload field and value.
    let schemaEnvelope = "\"schemaversion\" \"".toRuneArray()
    let hasSchemaEnvelope = normalizedArtifact.startsWith(String(schemaEnvelope))
    var start: Int64 = 0
    while (start <= last) {
        let similar = if (localWindow) {
            teacherLeakageLocalWindowSimilar(normalizedMaterial,
                artifactRunes[start..start + windowSize],
                if (start == 0 && hasSchemaEnvelope) { schemaEnvelope.size } else { 0 }, normalizedInherited)
        } else { teacherLeakageWindowSimilar(normalizedMaterial,
            artifactRunes[start..start + windowSize],
            if (start == 0 && hasSchemaEnvelope) { schemaEnvelope.size } else { 0 }) }
        if (similar) { return true }
        start += 8
    }
    let lastSimilar = if (localWindow) {
        teacherLeakageLocalWindowSimilar(normalizedMaterial,
            artifactRunes[last..last + windowSize], 0, normalizedInherited)
    } else { teacherLeakageWindowSimilar(normalizedMaterial,
        artifactRunes[last..last + windowSize], 0) }
    if (last > 0 && (last % 8) != 0 && lastSimilar) {
        return true
    }
    false
}

public func teacherProtectedArtifactSimilar(material: String, protectedArtifact: String): Bool {
    teacherProtectedArtifactSimilarWithWindowMode(material, protectedArtifact, false)
}

public func auditCombinedTextAgainstProtectedArtifacts(lanes: Array<String>,
    protectedArtifacts: Array<String>, inheritedMaterial!: String = ""): LeakageAuditResult {
    let violations = ArrayList<String>()
    // A lane may contain many unrelated assets. The joined local-span check
    // covers each lane and its boundaries without pooling scattered grams.
    let combined = teacherJoin(lanes, "\n")
    for (artifact in protectedArtifacts) {
        if (teacherProtectedArtifactSimilarWithWindowMode(combined, artifact, true, inheritedMaterial: inheritedMaterial)) {
            violations.add("protected_artifact_similarity")
        }
    }
    LeakageAuditResult(violations.isEmpty(), violations.toArray())
}

public func auditTextAgainstProtectedArtifacts(body: String,
    protectedArtifacts: Array<String>): LeakageAuditResult {
    let violations = ArrayList<String>()
    for (artifact in protectedArtifacts) {
        if (teacherProtectedArtifactSimilar(body, artifact)) { violations.add("protected_artifact_similarity") }
    }
    LeakageAuditResult(violations.isEmpty(), violations.toArray())
}

public func auditCandidateAgainstSolutions(candidate: TeacherCandidateExport, protectedArtifacts: Array<String>): LeakageAuditResult {
    let body = "${candidate.explanation}\n${candidate.example}\n${candidate.tests.positive}\n${candidate.tests.negative}\n${candidate.tests.boundary}".toAsciiLower()
    auditTextAgainstProtectedArtifacts(body, protectedArtifacts)
}

public func auditCaseSpecificity(candidate: TeacherCandidateExport, signatures: Array<String>): LeakageAuditResult {
    let body = "${candidate.concept}\n${candidate.explanation}\n${candidate.example}\n${candidate.tests.positive}\n${candidate.tests.negative}\n${candidate.tests.boundary}".toAsciiLower()
    let violations = ArrayList<String>()
    if (body.contains("cj-humaneval-") || body.contains("expectedoutput") || body.contains("hidden_test") ||
        body.contains("reference solution") || body.contains("assertion line") ||
        body.contains("rerun the test") || body.contains("compiler repair")) { violations.add("case_marker") }
    for (signature in signatures) { if (!signature.isEmpty() && body.contains(signature.toAsciiLower())) { violations.add("case_signature") } }
    return LeakageAuditResult(violations.isEmpty(), violations.toArray())
}

public func validateStudentVisibleMaterialAgainstAuthority(material: String, caseValue: TeacherCaseManifest,
    protectedArtifacts: Array<String>): Bool {
    let authority = ArrayList<String>()
    for (value in [caseValue.caseId, caseValue.prompt, caseValue.signature]) { authority.add(value) }
    for (value in protectedArtifacts) { authority.add(value) }
    auditTextAgainstProtectedArtifacts(material, authority.toArray()).passed
}

public func validateTeacherCandidateAgainstAuthority(candidate: TeacherCandidateExport, bundle: String,
    caseValue: TeacherCaseManifest, protectedArtifacts: Array<String>): Bool {
    let material = teacherJoin([candidate.identity, candidate.knowledgeFamily, candidate.concept,
        candidate.targetVersion, candidate.explanation, candidate.example, candidate.citation,
        candidate.sourceClass, candidate.provenanceHash, candidate.tests.positive,
        candidate.tests.negative, candidate.tests.boundary, bundle], "\n")
    validateStudentVisibleMaterialAgainstAuthority(material, caseValue, protectedArtifacts)
}
