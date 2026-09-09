package cangjie_teacher_test

import cangjie_teacher.*
import std.collection.*
import std.fs.*
import std.time.DateTime
import std.unittest.*
import std.unittest.testmacro.*

private class FailureGeneratorFakeExecutor <: TeacherCommandExecutor {
    let mode: String
    public let specs = ArrayList<TeacherCommandSpec>()
    public init(mode!: String = "ok") { this.mode = mode }
    public func execute(spec: TeacherCommandSpec): TeacherProcessResult {
        specs.add(spec)
        if (mode == "timeout") { return TeacherProcessResult(124, "ignored secret", timedOut: true) }
        if (mode == "nonzero") { return TeacherProcessResult(9, "Authorization: ignored") }
        var output = ""
        for (i in 0..spec.args.size - 1) {
            if (spec.args[i] == "--output-last-message") { output = spec.args[i + 1] }
        }
        if (mode == "missing") { return TeacherProcessResult(0, "") }
        if (mode == "invalid_utf8") {
            File.writeTo(Path(output), [UInt8(0xff), UInt8(0xfe)])
            return TeacherProcessResult(0, "")
        }
        let requestedLane = failureGeneratorTestRequestLane(spec.args[spec.args.size - 1])
        let lane = if (mode == "wrong_lane") { if (requestedLane == "rules") { "skill" } else { "rules" } } else { requestedLane }
        let request = parseTeacherFailureAssetGenerationRequest(
            teacherReadUtf8File(Path(spec.cwd).join("request.json").toString()).trimAscii())
        let valid = if (mode.startsWith("replace_")) {
            failureGeneratorReplaceTestResponse(request, mode)
        } else { failureGeneratorTestResponse(lane) }
        let body = match (mode) {
            case "malformed" => "{"
            case "forbidden" => valid.replace("General 中文🙂", "hidden_test answer")
            case "noncanonical_whitespace" => valid.replace("\"scope\":\"Cangjie engineering\",",
                "\"scope\":\"Cangjie engineering\" ,")
            case "untrusted_hash" => String(valid.toRuneArray()[..valid.toRuneArray().size - 1]) +
                ",\"proposalHash\":\"sha256:${String(Array<Rune>(64, repeat: r'0'))}\"}"
            case _ => valid
        }
        File.writeTo(Path(output), body.toArray())
        TeacherProcessResult(0, "provider console ignored")
    }
}

@Test
public class TeacherFailureAssetProviderGeneratorTest {
    // R10-POS/NEG: provider screening matches the canonical response parser's credential shapes.
    @TestCase public func r10AuthorizationLanguageKeepsCredentialShapesBlocked(): Unit {
        for ((mode, ok, diagnostic) in [("replace_r10_prose", true, "ok"),
            ("replace_r10_authorization_header", false, "forbidden_data"),
            ("replace_r10_authorization_json", false, "forbidden_data"),
            ("replace_r10_authorization_assignment", false, "forbidden_data"),
            ("replace_r10_bearer", false, "forbidden_data"),
            ("replace_r10_header_whitespace", false, "forbidden_data"),
            ("replace_r10_json_whitespace", false, "forbidden_data"),
            ("replace_r10_assignment_whitespace", false, "forbidden_data"),
            ("replace_r10_bearer_tab", false, "forbidden_data")]) {
            let fixture = failureGeneratorReplaceFixture(mode, lane: "skill")
            try {
                let result = executeTeacherFailureAssetProviderGenerator(fixture.args,
                    executor: FailureGeneratorFakeExecutor(mode: mode),
                    codexExecutable: "/fake/codex", timeoutMillis: 1000)
                @Expect(result.ok, ok)
                @Expect(result.diagnostic, diagnostic)
                @Expect(exists(Path(fixture.output)), ok)
            } finally { failureGeneratorRemove(fixture.root) }
        }
    }

    // TRB-POS/TRB-NEG/TRB-HIST: replace prompt carries a typed baseline and the adapter
    // rejects provider title/content drift; the existing add prompt remains unchanged.
    @TestCase public func trbProviderReplacePromptAndPreservationGate(): Unit {
        for ((mode, lane, ok, diagnostic) in [("replace_ok", "rules", true, "ok"),
            ("replace_title", "rules", false, "candidate_replace_preservation_invalid"),
            ("replace_delete", "rules", false, "candidate_replace_preservation_invalid"),
            ("replace_skill_ok", "skill", true, "ok"),
            ("replace_skill_empty_trigger", "skill", false, "candidate_generation_invalid")]) {
            let fixture = failureGeneratorReplaceFixture(mode, lane: lane)
            try {
                let fake = FailureGeneratorFakeExecutor(mode: mode)
                let result = executeTeacherFailureAssetProviderGenerator(fixture.args,
                    executor: fake, codexExecutable: "/fake/codex", timeoutMillis: 1000)
                @Expect(result.ok, ok); @Expect(result.diagnostic, diagnostic)
                let prompt = fake.specs[0].args[fake.specs[0].args.size - 1]
                @Expect(prompt.contains("complete baseline content byte-for-byte"), true)
                @Expect(prompt.contains("teacher-failure-asset-replace-baseline-v1"), true)
                if (lane == "skill") {
                    @Expect(prompt.contains("trigger to a non-empty reusable trigger condition"), true)
                    @Expect(prompt.contains("priority to an integer from 0 through 1000"), true)
                }
                let schema = teacherReadUtf8File(Path(fixture.root).join(
                    "provider-response.schema.json").toString())
                for (field in ["title", "content", "trigger", "scope"]) {
                    @Expect(schema.contains("\"${field}\":{\"type\":\"string\",\"minLength\":1}"), true)
                }
                @Expect(exists(Path(fixture.output)), ok)
            } finally { failureGeneratorRemove(fixture.root) }
        }
        let add = failureGeneratorFixture("add-prompt-history", "rules")
        try {
            let fake = FailureGeneratorFakeExecutor()
            @Expect(executeTeacherFailureAssetProviderGenerator(add.args, executor: fake,
                codexExecutable: "/fake/codex", timeoutMillis: 1000).ok, true)
            let prompt = fake.specs[0].args[fake.specs[0].args.size - 1]
            @Expect(prompt.contains("This is a replace operation"), false)
            @Expect(prompt.endsWith("Request:\n${teacherReadUtf8File(add.request)}"), true)
        } finally { failureGeneratorRemove(add.root) }
        let invalidUtf8 = failureGeneratorFixture("replace-request-invalid-utf8", "rules")
        try {
            File.writeTo(Path(invalidUtf8.request), [UInt8(0xff), UInt8(0xfe)])
            let result = executeTeacherFailureAssetProviderGenerator(invalidUtf8.args,
                executor: FailureGeneratorFakeExecutor(), codexExecutable: "/fake/codex",
                timeoutMillis: 1000)
            @Expect(result.ok, false)
            @Expect(result.diagnostic, "invalid_response_encoding")
            @Expect(exists(Path(invalidUtf8.output)), false)
        } finally { failureGeneratorRemove(invalidUtf8.root) }
    }

    @TestCase public func providerGeneratorCanonicalizesValidStructuredJsonWhitespace(): Unit {
        let fixture = failureGeneratorFixture("noncanonical-whitespace", "skill")
        try {
            let result = executeTeacherFailureAssetProviderGenerator(fixture.args,
                executor: FailureGeneratorFakeExecutor(mode: "noncanonical_whitespace"),
                codexExecutable: "/fake/codex", timeoutMillis: 1000)
            @Expect(result.ok, true); @Expect(result.diagnostic, "ok")
            let raw = teacherReadUtf8File(fixture.output)
            @Expect(raw.contains("engineering\" ,"), false)
            @Expect(parseTeacherFailureAssetGenerationResponse(raw.trimAscii()).lane, "skill")
        } finally { failureGeneratorRemove(fixture.root) }
    }

    @TestCase public func providerGeneratorPinsCodexAndSealsAllThreeLanes(): Unit {
        for (lane in ["knowledge", "skill", "rules"]) {
            let fixture = failureGeneratorFixture("valid-${lane}", lane)
            try {
                let fake = FailureGeneratorFakeExecutor()
                let result = executeTeacherFailureAssetProviderGenerator(fixture.args, executor: fake,
                    codexExecutable: "/fake/codex", timeoutMillis: 4321)
                @Expect(result.ok, true); @Expect(result.diagnostic, "ok"); @Expect(fake.specs.size, 1)
                let spec = fake.specs[0]
                @Expect(spec.executable, "/fake/codex"); @Expect(spec.cwd, fixture.root)
                @Expect(spec.timeoutMillis, 4321); @Expect(spec.args.contains("gpt-5.6-sol"), true)
                @Expect(spec.args.contains("read-only"), true); @Expect(spec.args.contains("--ephemeral"), true)
                @Expect(spec.args.contains("--ignore-user-config"), true); @Expect(spec.args.contains("--ignore-rules"), true)
                @Expect(spec.args.contains("--output-schema"), true); @Expect(spec.args.contains("--output-last-message"), true)
                let response = parseTeacherFailureAssetGenerationResponse(
                    teacherReadUtf8File(fixture.output).trimAscii())
                @Expect(response.lane, lane); @Expect(response.content.contains("中文🙂"), true)
                @Expect(response.proposalHash.startsWith("sha256:"), true)
                @Expect(spec.args[spec.args.size - 1].contains("trusted adapter computes and seals"), true)
            } finally { failureGeneratorRemove(fixture.root) }
        }
    }

    @TestCase public func providerGeneratorRejectsProcessAndMalformedOutputs(): Unit {
        for ((mode, diagnostic) in [("timeout", "provider_timeout"),
            ("nonzero", "provider_process_failed"), ("missing", "provider_output_missing"),
            ("malformed", "malformed_json"), ("invalid_utf8", "invalid_response_encoding"),
            ("wrong_lane", "lane_mismatch"), ("forbidden", "forbidden_data")]) {
            let fixture = failureGeneratorFixture("reject-${mode}", "rules")
            try {
                let result = executeTeacherFailureAssetProviderGenerator(fixture.args,
                    executor: FailureGeneratorFakeExecutor(mode: mode),
                    codexExecutable: "/fake/codex", timeoutMillis: 1000)
                @Expect(result.ok, false); @Expect(result.diagnostic, diagnostic)
                @Expect(exists(Path(fixture.output)), false)
            } finally { failureGeneratorRemove(fixture.root) }
        }
    }

    @TestCase public func providerGeneratorRejectsBadHashUnsafePathsAndStrictArguments(): Unit {
        let badHash = failureGeneratorFixture("bad-hash", "rules", failureHash: "bad")
        try {
            let result = executeTeacherFailureAssetProviderGenerator(badHash.args,
                executor: FailureGeneratorFakeExecutor(), codexExecutable: "/fake/codex", timeoutMillis: 1000)
            @Expect(result.diagnostic, "request_contract_invalid"); @Expect(exists(Path(badHash.output)), false)
        } finally { failureGeneratorRemove(badHash.root) }

        let badProposalHash = failureGeneratorFixture("untrusted-proposal-hash", "rules")
        try {
            let result = executeTeacherFailureAssetProviderGenerator(badProposalHash.args,
                executor: FailureGeneratorFakeExecutor(mode: "untrusted_hash"),
                codexExecutable: "/fake/codex", timeoutMillis: 1000)
            @Expect(result.diagnostic, "response_contract_invalid")
            @Expect(exists(Path(badProposalHash.output)), false)
        } finally { failureGeneratorRemove(badProposalHash.root) }

        let duplicate = failureGeneratorFixture("duplicate", "rules")
        try {
            let args = ["--request", duplicate.request, "--request", duplicate.request]
            @Expect(executeTeacherFailureAssetProviderGenerator(args, executor: FailureGeneratorFakeExecutor(),
                codexExecutable: "/fake/codex", timeoutMillis: 1000).diagnostic, "invalid_arguments")
        } finally { failureGeneratorRemove(duplicate.root) }

        let differentParent = failureGeneratorFixture("different-parent", "rules")
        try {
            let other = Path(differentParent.root).join("other")
            Directory.create(other, recursive: true)
            let args = ["--request", differentParent.request, "--output", other.join("response.json").toString()]
            @Expect(executeTeacherFailureAssetProviderGenerator(args, executor: FailureGeneratorFakeExecutor(),
                codexExecutable: "/fake/codex", timeoutMillis: 1000).diagnostic, "adapter_contract_invalid")
        } finally { failureGeneratorRemove(differentParent.root) }
    }
}

private class FailureGeneratorFixture {
    public let root: String
    public let request: String
    public let output: String
    public let args: Array<String>
    public init(root: String, request: String, output: String, args: Array<String>) {
        this.root = root; this.request = request; this.output = output; this.args = args
    }
}

private func failureGeneratorFixture(name: String, lane: String,
    failureHash!: String = String(Array<Rune>(64, repeat: r'a'))): FailureGeneratorFixture {
    let rawRoot = "/tmp/teacher-failure-provider-${name}-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
    Directory.create(Path(rawRoot), recursive: true)
    let root = canonicalize(Path(rawRoot)).toString()
    let request = Path(root).join("request.json").toString()
    let output = Path(root).join("response.json").toString()
    let value = if (failureHash == "bad") {
        "{\"schemaVersion\":\"teacher-failure-asset-generation-request-v1\",\"failureEvidenceHash\":\"bad\",\"classificationEvidenceHash\":\"${String(Array<Rune>(64, repeat: r'b'))}\",\"lane\":\"${lane}\",\"gapDescription\":\"Reusable Unicode边界🙂 gap\"}"
    } else {
        renderTeacherFailureAssetGenerationRequest(TeacherFailureAssetGenerationRequest(failureHash,
            String(Array<Rune>(64, repeat: r'b')), lane, "Reusable Unicode边界🙂 gap"))
    }
    File.writeTo(Path(request), (value + "\n").toArray())
    FailureGeneratorFixture(root, request, output, ["--request", request, "--output", output])
}

private func failureGeneratorReplaceFixture(name: String,
    lane!: String = "rules"): FailureGeneratorFixture {
    let fixture = failureGeneratorFixture(name, lane)
    let oldHash = "sha256:${String(Array<Rune>(64, repeat: r'c'))}"
    let assetId = if (lane == "rules") { "existing-rule" } else { "existing-skill" }
    let identities = if (lane == "rules") {
        [TeacherContextBaseAssetIdentity(assetId, oldHash, priority: 77,
            title: "固定标题🙂", conceptId: "fixed-concept", baselineContent: "完整历史条款 中文",
            trigger: "固定触发", scope: "固定范围")]
    } else {
        [TeacherContextBaseAssetIdentity(assetId, oldHash, title: "固定技能🙂", version: "1.0.0",
            baselineContent: "完整历史步骤 中文", applicability: "仓颉通用问题")]
    }
    let baseline = buildTeacherFailureAssetReplaceBaseline(lane, assetId, oldHash, identities)
    let request = TeacherFailureAssetGenerationRequest(String(Array<Rune>(64, repeat: r'a')),
        String(Array<Rune>(64, repeat: r'b')), lane, "追加可复用约束",
        operation: "replace", baseline: Some<TeacherFailureAssetReplaceBaseline>(baseline))
    File.writeTo(Path(fixture.request),
        (renderTeacherFailureAssetGenerationRequest(request) + "\n").toArray())
    fixture
}

private func failureGeneratorTestRequestLane(prompt: String): String {
    for (lane in ["knowledge", "skill", "rules"]) {
        if (prompt.contains("Keep lane exactly ${lane}.")) { return lane }
    }
    ""
}

private func failureGeneratorTestResponse(lane: String): String {
    failureGeneratorTestResponseWithContent(lane, "General 中文🙂 ${lane} guidance")
}

private func failureGeneratorTestResponseWithContent(lane: String, content: String): String {
    let title = "Reusable ${lane} guidance"
    let trigger = "When the reusable gap is observed"
    let scope = "Cangjie engineering"
    "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\",\"lane\":\"${lane}\",\"title\":\"${title}\",\"content\":\"${failureGeneratorTestEscape(content)}\",\"trigger\":\"${trigger}\",\"scope\":\"${scope}\",\"priority\":100}"
}

private func failureGeneratorReplaceTestResponse(request: TeacherFailureAssetGenerationRequest,
    mode: String): String {
    let baseline = match (request.baseline) {
        case Some(value) => value
        case None => throw IllegalArgumentException("test_fixture_invalid")
    }
    let title = if (mode == "replace_title") { "漂移标题" } else { baseline.title }
    let appended = match (mode) {
        case "replace_r10_prose" => "candidate quality alone is never a return authorization."
        case "replace_r10_authorization_header" => "Authorization: Bearer redacted"
        case "replace_r10_authorization_json" => "{\"authorization\":\"redacted\"}"
        case "replace_r10_authorization_assignment" => "authorization=redacted"
        case "replace_r10_bearer" => "Bearer redacted-token"
        case "replace_r10_header_whitespace" => "Authorization : Bearer redacted"
        case "replace_r10_json_whitespace" => "{\"authorization\" : \"redacted\"}"
        case "replace_r10_assignment_whitespace" => "authorization = redacted"
        case "replace_r10_bearer_tab" => "Bearer\tredacted-token"
        case _ => "追加的新约束。"
    }
    let content = if (mode == "replace_delete") { "删除历史后的新内容" }
        else { baseline.content + "\n\n" + appended }
    let trigger = if (mode == "replace_skill_empty_trigger") { "" }
        else if (request.lane == "skill") { "遇到可复用的仓颉实现缺口时" }
        else { baseline.trigger }
    let scope = if (request.lane == "skill") { baseline.applicability } else { baseline.scope }
    let priority = if (request.lane == "skill") { Int64(100) } else { baseline.priority }
    "{\"schemaVersion\":\"teacher-failure-asset-generation-response-v1\"," +
        "\"lane\":\"${request.lane}\",\"title\":\"${failureGeneratorTestEscape(title)}\"," +
        "\"content\":\"${failureGeneratorTestEscape(content)}\"," +
        "\"trigger\":\"${failureGeneratorTestEscape(trigger)}\"," +
        "\"scope\":\"${failureGeneratorTestEscape(scope)}\"," +
        "\"priority\":${priority}}"
}

private func failureGeneratorTestEscape(value: String): String {
    value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
        .replace("\r", "\\r").replace("\t", "\\t")
}

private func failureGeneratorRemove(root: String): Unit {
    try { remove(Path(root), recursive: true) } catch (_: Exception) {}
}
