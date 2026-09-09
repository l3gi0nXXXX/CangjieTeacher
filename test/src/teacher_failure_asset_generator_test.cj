package cangjie_teacher_test

import std.unittest.testmacro.*
import std.collection.*
import std.fs.*
import std.time.*
import cangjie_teacher.*

private class R6GeneratorProcess <: TeacherCommandExecutor {
    public let response: String
    public var calls: Int64 = 0
    public init(response: String) { this.response = response }
    public func execute(spec: TeacherCommandSpec): TeacherProcessResult {
        calls += 1; _ = teacherAtomicWrite(spec.args[3], response + "\n")
        TeacherProcessResult(0, "ignored generator console output")
    }
}

class S2Generator <: TeacherFailureAssetGenerator {
    public func generate(request: TeacherFailureAssetGenerationRequest): String {
        let content = match (request.lane) {
            case "knowledge" => "g-rune"
            case "skill" => "Inspect byte and Rune types, then verify the boundary before rendering."
            case _ => "Preserve Rune boundaries in every bounded user-visible rendering operation."
        }
        let title = "Reusable ${request.lane} guidance"
        let evidence = "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\"," +
            "\"lane\":\"${request.lane}\",\"title\":\"${title}\",\"content\":\"${content}\"," +
            "\"trigger\":\"When handling Unicode text\",\"scope\":\"Cangjie text rendering\",\"priority\":100}"
        renderTeacherFailureAssetGenerationResponse(TeacherFailureAssetGenerationResponse(request.lane,
            title, content, "When handling Unicode text", "Cangjie text rendering", 100,
            "sha256:${teacherStableHash(evidence)}"))
    }
}

class S2DuplicateGenerator <: TeacherFailureAssetGenerator {
    public func generate(request: TeacherFailureAssetGenerationRequest): String {
        let evidence = "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\"," +
            "\"lane\":\"${request.lane}\",\"title\":\"Shared proposal\",\"content\":\"Duplicate content\"," +
            "\"trigger\":\"Generic trigger\",\"scope\":\"Generic scope\",\"priority\":1}"
        renderTeacherFailureAssetGenerationResponse(TeacherFailureAssetGenerationResponse(request.lane,
            "Shared proposal", "Duplicate content", "Generic trigger", "Generic scope", 1,
            "sha256:${teacherStableHash(evidence)}"))
    }
}

private func trbEscape(value: String): String {
    value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
        .replace("\r", "\\r").replace("\t", "\\t")
}

private func trbResponse(lane: String, title: String, content: String, trigger: String,
    scope: String, priority: Int64): TeacherFailureAssetGenerationResponse {
    let evidence = "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\"," +
        "\"lane\":\"${lane}\",\"title\":\"${trbEscape(title)}\",\"content\":\"${trbEscape(content)}\"," +
        "\"trigger\":\"${trbEscape(trigger)}\",\"scope\":\"${trbEscape(scope)}\"," +
        "\"priority\":${priority}}"
    TeacherFailureAssetGenerationResponse(lane, title, content, trigger, scope, priority,
        "sha256:${teacherStableHash(evidence)}")
}

@Test
public class TeacherFailureAssetGeneratorTest {
    // R10-POS/NEG: prose may discuss authorization, but credential-shaped forms remain blocked.
    @TestCase public func r10AuthorizationLanguageKeepsCredentialShapesBlocked(): Unit {
        let oldHash = "sha256:${String(Array<Rune>(64, repeat: r'e'))}"
        let baseline = buildTeacherFailureAssetReplaceBaseline("skill", "r10-skill", oldHash,
            [TeacherContextBaseAssetIdentity("r10-skill", oldHash, title: "Reusable guidance",
                version: "1.0.0", baselineContent: "Preserve validated behavior.",
                applicability: "Cangjie engineering")])
        let request = TeacherFailureAssetGenerationRequest(String(Array<Rune>(64, repeat: r'a')),
            String(Array<Rune>(64, repeat: r'b')), "skill", "Clarify return conditions",
            operation: "replace", baseline: Some<TeacherFailureAssetReplaceBaseline>(baseline))
        let prefix = baseline.content + "\n\n"
        let prose = "candidate quality alone is never a return authorization."
        let rendered = renderTeacherFailureAssetGenerationResponse(
            trbResponse("skill", baseline.title, prefix + prose, "When reviewing a candidate",
                baseline.applicability, 10))
        @Expect(parseTeacherFailureAssetGenerationResponseForRequest(rendered, request).content,
            prefix + prose)

        for (credential in ["Authorization: Bearer redacted", "{\"authorization\":\"redacted\"}",
            "authorization=redacted", "Bearer redacted-token", "Authorization : Bearer redacted",
            "{\"authorization\" : \"redacted\"}", "authorization = redacted",
            "Bearer\tredacted-token"]) {
            var diagnostic = ""
            try { _ = parseTeacherFailureAssetGenerationResponseForRequest(
                renderTeacherFailureAssetGenerationResponse(trbResponse("skill", baseline.title,
                    prefix + credential, "When reviewing a candidate", baseline.applicability, 10)), request) }
            catch (e: Exception) { diagnostic = e.message }
            @Expect(diagnostic, "candidate_generation_invalid")
        }
    }

    // TRB-UT/TRB-POS/TRB-NEG: replace requests bind typed base fields and reject drift.
    @TestCase public func trbTypedReplaceBaselineIsCanonicalAndPreserved(): Unit {
        let oldHash = "sha256:${String(Array<Rune>(64, repeat: r'c'))}"
        let ruleBase = buildTeacherFailureAssetReplaceBaseline("rules", "existing-rule", oldHash,
            [TeacherContextBaseAssetIdentity("existing-rule", oldHash, content: "rendered",
                priority: 91, title: "稳定标题🙂", conceptId: "stable-concept",
                baselineContent: "历史规则正文 中文",
                trigger: "原触发条件", scope: "原作用域")])
        let request = TeacherFailureAssetGenerationRequest(String(Array<Rune>(64, repeat: r'a')),
            String(Array<Rune>(64, repeat: r'b')), "rules", "新增语义缺口🙂",
            operation: "replace", baseline: Some<TeacherFailureAssetReplaceBaseline>(ruleBase))
        let raw = renderTeacherFailureAssetGenerationRequest(request)
        @Expect(raw.contains("teacher-failure-asset-generation-request-v2"), true)
        @Expect(raw.contains(ruleBase.baselineHash), true)
        let parsed = parseTeacherFailureAssetGenerationRequest(raw)
        @Expect(renderTeacherFailureAssetGenerationRequest(parsed), raw)
        let good = TeacherFailureAssetGenerationResponse("rules", ruleBase.title,
            ruleBase.content + "\n\n追加的新规则。", ruleBase.trigger, ruleBase.scope,
            ruleBase.priority, "")
        validateTeacherFailureAssetReplacement(request, good)

        let skillBase = buildTeacherFailureAssetReplaceBaseline("skill", "existing-skill", oldHash,
            [TeacherContextBaseAssetIdentity("existing-skill", oldHash, content: "rendered",
                title: "稳定技能标题", version: "1.0.0", baselineContent: "历史步骤🙂",
                applicability: "原适用范围")])
        let skillRequest = TeacherFailureAssetGenerationRequest(request.failureEvidenceHash,
            request.classificationEvidenceHash, "skill", request.gapDescription,
            operation: "replace", baseline: Some<TeacherFailureAssetReplaceBaseline>(skillBase))
        validateTeacherFailureAssetReplacement(skillRequest,
            TeacherFailureAssetGenerationResponse("skill", skillBase.title,
                skillBase.content + "\n\n追加步骤。", "new proposal trigger",
                skillBase.applicability, 17, ""))

        let diagnostics = ArrayList<String>()
        try { _ = renderTeacherFailureAssetGenerationRequest(TeacherFailureAssetGenerationRequest(
            request.failureEvidenceHash, request.classificationEvidenceHash, "rules", "safe gap",
            operation: "replace")) } catch (e: Exception) { diagnostics.add(e.message) }
        try { _ = buildTeacherFailureAssetReplaceBaseline("rules", "wrong-id", oldHash,
            [TeacherContextBaseAssetIdentity("existing-rule", oldHash)]) }
        catch (e: Exception) { diagnostics.add(e.message) }
        try { _ = buildTeacherFailureAssetReplaceBaseline("rules", "existing-rule",
            "sha256:${String(Array<Rune>(64, repeat: r'd'))}",
            [TeacherContextBaseAssetIdentity("existing-rule", oldHash)]) }
        catch (e: Exception) { diagnostics.add(e.message) }
        try { _ = parseTeacherFailureAssetGenerationRequest(raw.replace(ruleBase.baselineHash,
            "sha256:${String(Array<Rune>(64, repeat: r'0'))}")) }
        catch (e: Exception) { diagnostics.add(e.message) }
        try { validateTeacherFailureAssetReplacement(request,
            TeacherFailureAssetGenerationResponse("rules", "漂移标题", good.content,
                ruleBase.trigger, ruleBase.scope, ruleBase.priority, "")) }
        catch (e: Exception) { diagnostics.add(e.message) }
        try { validateTeacherFailureAssetReplacement(request,
            TeacherFailureAssetGenerationResponse("rules", ruleBase.title, "仅保留新内容",
                ruleBase.trigger, ruleBase.scope, ruleBase.priority, "")) }
        catch (e: Exception) { diagnostics.add(e.message) }
        try { validateTeacherFailureAssetReplacement(request,
            TeacherFailureAssetGenerationResponse("rules", ruleBase.title, good.content,
                ruleBase.trigger, "漂移范围", ruleBase.priority, "")) }
        catch (e: Exception) { diagnostics.add(e.message) }
        @Expect(diagnostics.toArray(), ["candidate_replace_baseline_invalid",
            "candidate_replace_hash_mismatch", "candidate_replace_hash_mismatch",
            "candidate_replace_baseline_invalid",
            "candidate_replace_preservation_invalid", "candidate_replace_preservation_invalid",
            "candidate_replace_preservation_invalid"])
    }

    // TRB-BND/TRB-HIST: gap keeps its old 8192-byte gate independently of a bounded UTF-8 baseline;
    // add remains the exact v1 wire contract, including its historical length-only hash check.
    @TestCase public func trbReplaceBoundaryAndAddV1History(): Unit {
        let nonHex = String(Array<Rune>(64, repeat: r'z'))
        let add = TeacherFailureAssetGenerationRequest(nonHex, nonHex, "rules", "Unicode边界🙂 reusable gap")
        let expected = "{\"schemaVersion\":\"teacher-failure-asset-generation-request-v1\"," +
            "\"failureEvidenceHash\":\"${nonHex}\",\"classificationEvidenceHash\":\"${nonHex}\"," +
            "\"lane\":\"rules\",\"gapDescription\":\"Unicode边界🙂 reusable gap\"}"
        @Expect(renderTeacherFailureAssetGenerationRequest(add), expected)
        let add8192 = renderTeacherFailureAssetGenerationResponse(trbResponse("rules", "title",
            String(Array<Rune>(8192, repeat: r'x')), "trigger", "scope", 1))
        @Expect(parseTeacherFailureAssetGenerationResponse(add8192).content.toArray().size,
            Int64(8192))
        let add8193 = renderTeacherFailureAssetGenerationResponse(trbResponse("rules", "title",
            String(Array<Rune>(8193, repeat: r'x')), "trigger", "scope", 1))
        var addResponseBoundary = ""
        try { _ = parseTeacherFailureAssetGenerationResponse(add8193) }
        catch (e: Exception) { addResponseBoundary = e.message }
        @Expect(addResponseBoundary, "candidate_generation_invalid")

        let oldHash = "sha256:${String(Array<Rune>(64, repeat: r'e'))}"
        let base = buildTeacherFailureAssetReplaceBaseline("skill", "utf8-skill", oldHash,
            [TeacherContextBaseAssetIdentity("utf8-skill", oldHash, title: "标题🙂",
                version: "1.0.0", baselineContent: String(Array<Rune>(6000, repeat: r'界')),
                applicability: "中文与 emoji🙂")])
        let gap = String(Array<Rune>(8192, repeat: r'x'))
        let request = TeacherFailureAssetGenerationRequest(String(Array<Rune>(64, repeat: r'a')),
            String(Array<Rune>(64, repeat: r'b')), "skill", gap, operation: "replace",
            baseline: Some<TeacherFailureAssetReplaceBaseline>(base))
        let rendered = renderTeacherFailureAssetGenerationRequest(request)
        @Expect(rendered.toArray().size > 8192, true)
        @Expect(rendered.toArray().size <= 32768, true)
        @Expect(parseTeacherFailureAssetGenerationRequest(rendered).gapDescription.toArray().size,
            Int64(8192))
        let extendedResponse = renderTeacherFailureAssetGenerationResponse(trbResponse("skill",
            base.title, base.content + "\n\n追加步骤🙂", "proposal trigger",
            base.applicability, 2))
        @Expect(parseTeacherFailureAssetGenerationResponseForRequest(extendedResponse, request)
            .content.toArray().size > 8192, true)
        var genericExtended = ""
        try { _ = parseTeacherFailureAssetGenerationResponse(extendedResponse) }
        catch (e: Exception) { genericExtended = e.message }
        @Expect(genericExtended, "candidate_generation_invalid")
        var longGap = ""
        try { _ = renderTeacherFailureAssetGenerationRequest(TeacherFailureAssetGenerationRequest(
            request.failureEvidenceHash, request.classificationEvidenceHash, "skill", gap + "x",
            operation: "replace", baseline: request.baseline)) }
        catch (e: Exception) { longGap = e.message }
        @Expect(longGap, "candidate_generation_invalid")

        let oversized = buildTeacherFailureAssetReplaceBaseline("rules", "wide-rule", oldHash,
            [TeacherContextBaseAssetIdentity("wide-rule", oldHash, priority: 1,
                title: String(Array<Rune>(8192, repeat: r't')),
                conceptId: "wide-concept",
                baselineContent: String(Array<Rune>(8192, repeat: r'c')),
                trigger: String(Array<Rune>(8192, repeat: r'g')),
                scope: String(Array<Rune>(8192, repeat: r's')))])
        var total = ""
        try { _ = renderTeacherFailureAssetGenerationRequest(TeacherFailureAssetGenerationRequest(
            request.failureEvidenceHash, request.classificationEvidenceHash, "rules", "safe gap",
            operation: "replace", baseline: Some<TeacherFailureAssetReplaceBaseline>(oversized))) }
        catch (e: Exception) { total = e.message }
        @Expect(total, "candidate_generation_invalid")
    }

    // R6-T2-UT/POS/NEG: generator process response is lane-bound and canonical.
    @TestCase public func r6T2StrictGeneratorProcessContract(): Unit {
        let root = "/tmp/teacher-r6-generator-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            Directory.create(Path("${root}/workspace"), recursive: true)
            _ = teacherAtomicWrite("${root}/generator", "deterministic generator adapter\n")
            let canonical = canonicalize(Path(root)).toString()
            let executable = "${canonical}/generator"
            let request = TeacherFailureAssetGenerationRequest(
                String(Array<Rune>(64, repeat: r'a')), String(Array<Rune>(64, repeat: r'b')),
                "rules", "Unicode边界🙂 reusable gap")
            let response = S2Generator().generate(request)
            let process = R6GeneratorProcess(response)
            let adapter = StrictProcessTeacherFailureAssetGenerator(executable,
                teacherValidationExecutableHash(executable), canonical, "${canonical}/workspace",
                executor: process)
            @Expect(adapter.generate(request), response); @Expect(process.calls, 1)

            Directory.create(Path("${root}/workspace-wrong"), recursive: true)
            let wrong = S2Generator().generate(TeacherFailureAssetGenerationRequest(
                request.failureEvidenceHash, request.classificationEvidenceHash,
                "skill", request.gapDescription))
            var diagnostic = ""
            try { _ = StrictProcessTeacherFailureAssetGenerator(executable,
                teacherValidationExecutableHash(executable), canonical,
                "${canonical}/workspace-wrong", executor: R6GeneratorProcess(wrong)).generate(request) }
            catch (e: Exception) { diagnostic = e.message }
            @Expect(diagnostic, "candidate_generation_invalid")
        } finally { try { remove(Path(root), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func failureAssetGeneratorProducesOnlyEligibleDistinctProposals(): Unit {
        let internal = s2InternalClassification("all_assets_gap", true, true, true, "multiple_reusable_gaps")
        let shared = reconcileTeacherFailureAssetClassifications(internal, internal)
        let proposals = generateTeacherFailureAssetProposals(shared, "Unicode边界🙂 reusable gap", S2Generator())
        @Expect(proposals.size, 3)
        @Expect(proposals[0].lane, "knowledge")
        @Expect(proposals[1].lane, "skill")
        @Expect(proposals[2].lane, "rules")
        var duplicateRejected = ""
        try { _ = generateTeacherFailureAssetProposals(shared, "generic safe gap", S2DuplicateGenerator()) }
        catch (e: Exception) { duplicateRejected = e.message }
        @Expect(duplicateRejected, "candidate_generation_invalid")
    }
}
