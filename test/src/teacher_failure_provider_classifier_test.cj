package cangjie_teacher_test

import std.fs.*
import std.collection.*
import stdx.encoding.json.*
import std.env.{getVariable,setVariable}
import std.process.launch
import std.time.*
import std.unittest.testmacro.*
import cangjie_teacher.*

private class FailureProviderFake <: TeacherCommandExecutor {
    let mode: String
    let classification: String
    public var observedArgs: Array<String> = Array<String>()
    public var observedExecutable = ""
    public var observedEnv: Array<(String, String)> = Array<(String, String)>()
    public var calls: Int64 = 0
    public init(mode!: String = "ok", classification!: String = failureRulesJson()) {
        this.mode = mode; this.classification = classification
    }
    public func execute(spec: TeacherCommandSpec): TeacherProcessResult {
        calls += 1
        observedArgs = spec.args
        observedExecutable = spec.executable
        observedEnv = spec.env
        if (mode == "timeout") { return TeacherProcessResult(124, "", timedOut: true) }
        if (mode == "nonzero") { return TeacherProcessResult(9, "provider secret must not propagate") }
        if (mode == "large_output") {
            let builder = StringBuilder()
            for (_ in 0..1048577) { builder.append(r'x') }
            return TeacherProcessResult(0, builder.toString())
        }
        if (spec.executable.contains("codex")) {
            var path = ""
            for (i in 0..spec.args.size) {
                if (spec.args[i] == "--output-last-message" && i + 1 < spec.args.size) { path = spec.args[i + 1] }
            }
            if (mode == "invalid_utf8") { File.writeTo(Path(path), [UInt8(0xff), UInt8(0xfe)]) }
            else { _ = teacherAtomicWrite(path, if (mode == "malformed") { "{" } else { classification }) }
            return TeacherProcessResult(0, "ignored")
        }
        let invalidContract = "{\"gapKind\":\"procedure_rules_gap\",\"knowledgeEligible\":true," +
            "\"skillEligible\":true,\"rulesEligible\":true," +
            "\"classificationReasonCode\":\"multiple_reusable_gaps\"}"
        let structured = if (mode == "malformed") { "{" }
            else if (mode == "contract_then_ok" && calls == 1 || mode == "contract_twice") { invalidContract }
            else { classification }
        if (mode == "invalid_utf8") { return TeacherProcessResult(0, "invalid_response_encoding") }
        let terminal = "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false," +
            "\"modelUsage\":{\"GLM-5.2\":{}},\"structured_output\":${structured}}"
        if (mode == "terminal_text") {
            let escaped = structured.replace("\\", "\\\\").replace("\"", "\\\"")
            return TeacherProcessResult(0,
                "{\"type\":\"system\",\"subtype\":\"init\",\"model\":\"GLM-5.2\"}\n" +
                "{\"type\":\"assistant\",\"message\":{\"model\":\"glm-5.2\",\"content\":[{\"type\":\"text\",\"text\":\"${escaped}\"}]}}\n" +
                "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"modelUsage\":{\"GLM-5.2\":{}},\"result\":\"${escaped}\"}\n")
        }
        if (mode.startsWith("verbose")) {
            let initModel = if (mode == "verbose_wrong_model") { "wrong-model" } else { "GLM-5.2" }
            let initEvent = "{\"type\":\"system\",\"subtype\":\"init\",\"model\":\"${initModel}\"}"
            if (mode == "verbose_missing_init") {
                return TeacherProcessResult(0, "[{\"type\":\"assistant\"},${terminal}]")
            }
            if (mode == "verbose_duplicate_result") {
                return TeacherProcessResult(0, "[${initEvent},${terminal},${terminal}]")
            }
            return TeacherProcessResult(0,
                "[${initEvent},{\"type\":\"assistant\"},${terminal}]")
        }
        TeacherProcessResult(0, terminal)
    }
}

private func failureRulesJson(): String {
    "{\"gapKind\":\"rules_gap\",\"knowledgeEligible\":false,\"skillEligible\":false," +
        "\"rulesEligible\":true,\"classificationReasonCode\":\"missing_global_invariant\"}"
}
private func failureInfrastructureJson(): String {
    "{\"gapKind\":\"infrastructure_failure\",\"knowledgeEligible\":false,\"skillEligible\":false," +
        "\"rulesEligible\":false,\"classificationReasonCode\":\"infrastructure_only\"}"
}
private func failureProviderEnv(entries: Array<(String, String)>, key: String): String {
    for (entry in entries) { if (entry[0] == key) { return entry[1] } }
    ""
}
private func failureLargeRequest(): String {
    let builder = StringBuilder()
    for (_ in 0..262145) { builder.append(r'x') }
    builder.toString()
}
private func failureRequest(): String {
    renderTeacherFailureAssetClassifierRequest(TeacherFailureAssetClassifierRequest(
        "f08453591302a46c4acc04c43d9bdf456679fae27b354bbca7ebecb194c1e773",
        "provider timeout with public trace 中文🙂", "generation did not produce a completion",
        "Cangjie 1.0 public documentation"))
}
private func failureRoot(tag: String): String {
    "/tmp/teacher-failure-provider-${tag}-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
}
private func prepareFailureRoot(tag: String): (String, String, String) {
    let root = failureRoot(tag); Directory.create(Path(root), recursive: true)
    let canonical = canonicalize(Path(root)).toString()
    let request = "${canonical}/request.json"; let output = "${canonical}/response.json"
    _ = teacherAtomicWrite(request, failureRequest() + "\n")
    (canonical, request, output)
}

@Test
public class TeacherFailureProviderClassifierTest {

    @TestCase public func r5CodexReason01CompleteTuplePromptAndCanonicalCompatibility(): Unit {
        for ((gap, knowledge, skill, rules, reason) in [
                ("knowledge_gap", true, false, false, "missing_versioned_fact"),
                ("procedure_gap", false, true, false, "missing_reusable_procedure"),
                ("rules_gap", false, false, true, "missing_global_invariant"),
                ("knowledge_procedure_gap", true, true, false, "multiple_reusable_gaps"),
                ("knowledge_rules_gap", true, false, true, "multiple_reusable_gaps"),
                ("procedure_rules_gap", false, true, true, "multiple_reusable_gaps"),
                ("all_assets_gap", true, true, true, "multiple_reusable_gaps"),
                ("none", false, false, false, "no_reusable_gap"),
                ("reasoning_error", false, false, false, "reasoning_only"),
                ("translation_defect", false, false, false, "translation_defect_only"),
                ("infrastructure_failure", false, false, false, "infrastructure_only")]) {
            let fixture = prepareFailureRoot("r5-codex-reason-tuple")
            try {
                let classification = "{\"gapKind\":\"${gap}\",\"knowledgeEligible\":${knowledge}," +
                    "\"skillEligible\":${skill},\"rulesEligible\":${rules}," +
                    "\"classificationReasonCode\":\"${reason}\"}"
                let provider = FailureProviderFake(classification: classification)
                let result = executeTeacherFailureCodexClassifier(
                    ["--request", fixture[1], "--output", fixture[2]], executor: provider,
                    codexExecutable: "/fake/codex", timeoutMillis: 1000)
                @Expect(result.ok, true); @Expect(provider.calls, 1)
                let prompt = provider.observedArgs[provider.observedArgs.size - 1]
                @Expect(prompt.contains("${gap} => (${knowledge},${skill},${rules}) / ${reason}"), true)
                @Expect(provider.observedArgs.contains("gpt-5.6-sol"), true)
                @Expect(provider.observedArgs.contains("read-only"), true)
                let response = parseTeacherFailureAssetClassifierResponse(teacherReadUtf8File(fixture[2]).trimAscii())
                @Expect(response.gapKind, gap); @Expect(response.classificationReasonCode, reason)
                @Expect(response.knowledgeEligible, knowledge)
                @Expect(response.skillEligible, skill); @Expect(response.rulesEligible, rules)
            } finally { remove(Path(fixture[0]), recursive: true) }
        }
    }

    @TestCase public func r5CodexReason02SchemaUsesExactClosedConsumerReasonSet(): Unit {
        let fixture = prepareFailureRoot("r5-codex-reason-schema")
        try {
            let provider = FailureProviderFake()
            @Expect(executeTeacherFailureCodexClassifier(
                ["--request", fixture[1], "--output", fixture[2]], executor: provider,
                codexExecutable: "/fake/codex", timeoutMillis: 1000).ok, true)
            let schema = JsonValue.fromStr(teacherReadUtf8File("${fixture[0]}/failure-classification.schema.json")).asObject()
            @Expect(schema.get("additionalProperties").getOrThrow().asBool().getValue(), false)
            @Expect(schema.get("required").getOrThrow().asArray().getItems().size, 5)
            let reason = schema.get("properties").getOrThrow().asObject()
                .get("classificationReasonCode").getOrThrow().asObject()
            @Expect(reason.get("type").getOrThrow().asString().getValue(), "string")
            match (reason.get("enum")) {
                case Some(value) =>
                    let items = value.asArray().getItems()
                    let actual = HashSet<String>()
                    for (item in items) { actual.add(item.asString().getValue()) }
                    @Expect(items.size, 8); @Expect(actual.size, 8)
                    for (label in ["missing_versioned_fact", "missing_reusable_procedure", "missing_global_invariant",
                            "multiple_reusable_gaps", "reasoning_only", "translation_defect_only",
                            "infrastructure_only", "no_reusable_gap"]) { @Expect(actual.contains(label), true) }
                case None => @Expect(false, true)
            }
        } finally { remove(Path(fixture[0]), recursive: true) }
    }

    @TestCase public func r5CodexReason03InvalidReasonsAndMismatchedPairsStayRejected(): Unit {
        for ((gap, reason) in [("reasoning_error", "reasoning_error"),
                ("reasoning_error", "supplied_reusable_procedure_not_applied"),
                ("rules_gap", "reasoning_only")]) {
            let fixture = prepareFailureRoot("r5-codex-reason-rejection")
            try {
                let rules = gap == "rules_gap"
                let classification = "{\"gapKind\":\"${gap}\",\"knowledgeEligible\":false," +
                    "\"skillEligible\":false,\"rulesEligible\":${rules}," +
                    "\"classificationReasonCode\":\"${reason}\"}"
                let provider = FailureProviderFake(classification: classification)
                let result = executeTeacherFailureCodexClassifier(
                    ["--request", fixture[1], "--output", fixture[2]], executor: provider,
                    codexExecutable: "/fake/codex", timeoutMillis: 1000)
                @Expect(result.ok, false); @Expect(result.diagnostic, "classification_eligibility_invalid")
                @Expect(provider.calls, 1); @Expect(exists(Path(fixture[2])), false)
            } finally { remove(Path(fixture[0]), recursive: true) }
        }
    }

    @TestCase public func r5CodexReason04LongUnicodeAuthorityIsPreserved(): Unit {
        let fixture = prepareFailureRoot("r5-codex-reason-中文🙂")
        try {
            let builder = StringBuilder()
            for (_ in 0..700) { builder.append("中文🙂") }
            let authority = builder.toString()
            @Expect(authority.toArray().size, 7000)
            let raw = renderTeacherFailureAssetClassifierRequest(TeacherFailureAssetClassifierRequest(
                "f08453591302a46c4acc04c43d9bdf456679fae27b354bbca7ebecb194c1e773",
                "public diagnostic 中文🙂", "public summary", authority))
            _ = teacherAtomicWrite(fixture[1], raw + "\n")
            let provider = FailureProviderFake()
            @Expect(executeTeacherFailureCodexClassifier(
                ["--request", fixture[1], "--output", fixture[2]], executor: provider,
                codexExecutable: "/fake/codex", timeoutMillis: 1000).ok, true)
            let prompt = provider.observedArgs[provider.observedArgs.size - 1]
            @Expect(prompt.endsWith(raw), true); @Expect(prompt.contains(authority), true)
            @Expect(provider.calls, 1)
        } finally { remove(Path(fixture[0]), recursive: true) }
    }

    @TestCase public func r5CodexReason05MalformedBinaryAndOversizeOutputsStayDistinct(): Unit {
        let oversized = String(Array<Rune>(90000, repeat: r'中'))
        for ((mode, classification, diagnostic) in [
                ("malformed", failureRulesJson(), "malformed_json"),
                ("invalid_utf8", failureRulesJson(), "invalid_response_encoding"),
                ("ok", oversized, "classifier_output_too_large")]) {
            let fixture = prepareFailureRoot("r5-codex-reason-output-boundary")
            try {
                let provider = FailureProviderFake(mode: mode, classification: classification)
                let result = executeTeacherFailureCodexClassifier(
                    ["--request", fixture[1], "--output", fixture[2]], executor: provider,
                    codexExecutable: "/fake/codex", timeoutMillis: 1000)
                @Expect(result.ok, false); @Expect(result.diagnostic, diagnostic)
                @Expect(provider.calls, 1); @Expect(exists(Path(fixture[2])), false)
            } finally { remove(Path(fixture[0]), recursive: true) }
        }
    }
    // SCHEMA-01/02: send the complete contract and continue rejecting invented aliases.
    @TestCase public func r7Schema01PromptListsEverySealedClassificationTuple(): Unit {
        for ((gap, knowledge, skill, rules, reason) in [
                ("knowledge_gap", true, false, false, "missing_versioned_fact"),
                ("procedure_gap", false, true, false, "missing_reusable_procedure"),
                ("rules_gap", false, false, true, "missing_global_invariant"),
                ("knowledge_procedure_gap", true, true, false, "multiple_reusable_gaps"),
                ("knowledge_rules_gap", true, false, true, "multiple_reusable_gaps"),
                ("procedure_rules_gap", false, true, true, "multiple_reusable_gaps"),
                ("all_assets_gap", true, true, true, "multiple_reusable_gaps"),
                ("none", false, false, false, "no_reusable_gap"),
                ("reasoning_error", false, false, false, "reasoning_only"),
                ("translation_defect", false, false, false, "translation_defect_only"),
                ("infrastructure_failure", false, false, false, "infrastructure_only")]) {
            let fixture = prepareFailureRoot("r7-schema-tuple")
            try {
                let classification = "{\"gapKind\":\"${gap}\",\"knowledgeEligible\":${knowledge}," +
                    "\"skillEligible\":${skill},\"rulesEligible\":${rules}," +
                    "\"classificationReasonCode\":\"${reason}\"}"
                let provider = FailureProviderFake(classification: classification)
                let result = executeTeacherFailureClaudeClassifier(
                    ["--request", fixture[1], "--output", fixture[2]], executor: provider,
                    claudeExecutable: "/fake/claude", timeoutMillis: 1000)
                @Expect(result.ok, true); @Expect(provider.calls, 1)
                let prompt = provider.observedArgs[1]
                @Expect(prompt.contains("\"additionalProperties\":false"), true)
                for (field in ["gapKind", "knowledgeEligible", "skillEligible", "rulesEligible", "classificationReasonCode"]) {
                    @Expect(prompt.contains("\"${field}\""), true)
                }
                @Expect(prompt.contains("\"${gap}\""), true)
                @Expect(prompt.contains("${gap} => (${knowledge},${skill},${rules}) / ${reason}"), true)
            } finally { remove(Path(fixture[0]), recursive: true) }
        }
        let invalid = prepareFailureRoot("r7-schema-invalid-alias")
        try {
            let provider = FailureProviderFake(classification:
                "{\"gapKind\":\"procedure_and_rules_gap\",\"knowledgeEligible\":false," +
                "\"skillEligible\":true,\"rulesEligible\":true,\"classificationReasonCode\":\"multiple_reusable_gaps\"}")
            let result = executeTeacherFailureClaudeClassifier(
                ["--request", invalid[1], "--output", invalid[2]], executor: provider,
                claudeExecutable: "/fake/claude", timeoutMillis: 1000)
            @Expect(result.ok, false); @Expect(result.diagnostic, "response_contract_invalid")
            @Expect(provider.calls, 2); @Expect(exists(Path(invalid[2])), false)
        } finally { remove(Path(invalid[0]), recursive: true) }
    }

    // MCASE-01: the frozen runtime uses the same upper-case name in every frame.
    @TestCase public func r7Model01CanonicalAssistantSpellingsKeepExactIdentity(): Unit {
        for (model in ["GLM-5.2", "glm-5.2", "gLm-5.2"]) {
            let fixture = prepareFailureRoot("r7-model-positive")
            try {
                let provider = R7FailureTextStreamFake(r7FailureTextStream(model))
                let result = executeTeacherFailureClaudeClassifier(
                    ["--request", fixture[1], "--output", fixture[2]], executor: provider,
                    claudeExecutable: "/fake/claude", timeoutMillis: 1000)
                @Expect(result.ok, true); @Expect(result.diagnostic, "ok")
                @Expect(provider.calls, 1)
                if (result.ok) {
                    let parsed = parseTeacherFailureAssetClassifierResponse(
                        teacherReadUtf8File(fixture[2]).trimAscii())
                    @Expect(parsed.gapKind, "rules_gap")
                    @Expect(parsed.failureEvidenceHash,
                        "f08453591302a46c4acc04c43d9bdf456679fae27b354bbca7ebecb194c1e773")
                }
            } finally { remove(Path(fixture[0]), recursive: true) }
        }
    }

    // MCASE-02: ASCII case is the only normalization, not an alias or prefix match.
    @TestCase public func r7Model02OtherNamesWhitespaceAndUnicodeFailClosed(): Unit {
        let longName = StringBuilder()
        for (_ in 0..4096) { longName.append("中文🙂") }
        for (model in ["", "GLM-5.1", " GLM-5.2", "GLM-5.2 ", "GLM-5.2\n",
                "GLM-5.2-extra", "GLM-5.2中文🙂", "GŁM-5.2", longName.toString()]) {
            let fixture = prepareFailureRoot("r7-model-negative")
            try {
                let provider = R7FailureTextStreamFake(r7FailureTextStream(model))
                let result = executeTeacherFailureClaudeClassifier(
                    ["--request", fixture[1], "--output", fixture[2]], executor: provider,
                    claudeExecutable: "/fake/claude", timeoutMillis: 1000)
                @Expect(result.ok, false)
                @Expect(result.diagnostic, "provider_identity_mismatch")
                @Expect(provider.calls, 1); @Expect(exists(Path(fixture[2])), false)
            } finally { remove(Path(fixture[0]), recursive: true) }
        }
    }

    // MCASE-03/04: canonical text names cannot bypass other protocol gates.
    @TestCase public func r7Model03OtherIdentityAndProtocolGatesRemainClosed(): Unit {
        for ((mode, diagnostic) in [("wrong_init", "observed_model_mismatch"),
                ("wrong_usage", "observed_model_mismatch"), ("tool", "provider_identity_mismatch"),
                ("duplicate_text", "provider_identity_mismatch"), ("missing_init", "missing_init"),
                ("malformed_json", "malformed_terminal_json"),
                ("invalid_encoding", "invalid_response_encoding")]) {
            let fixture = prepareFailureRoot("r7-model-protocol")
            try {
                let provider = R7FailureTextStreamFake(r7FailureTextStream("GLM-5.2", mode: mode))
                let result = executeTeacherFailureClaudeClassifier(
                    ["--request", fixture[1], "--output", fixture[2]], executor: provider,
                    claudeExecutable: "/fake/claude", timeoutMillis: 1000)
                @Expect(result.ok, false); @Expect(result.diagnostic, diagnostic)
                @Expect(provider.calls, 1); @Expect(exists(Path(fixture[2])), false)
            } finally { remove(Path(fixture[0]), recursive: true) }
        }
    }

    // CSR-UT-01 / CSR-POS-01 / CSR-NEG-01: retry only a structurally valid JSON
    // object whose eligibility/reason tuple violates the sealed classification contract.
    @TestCase public func claudeAdapterBoundsStructuredContractRetry(): Unit {
        let direct = prepareFailureRoot("structured-retry-direct")
        let positive = prepareFailureRoot("structured-retry-positive")
        let negative = prepareFailureRoot("structured-retry-negative")
        let boundary = prepareFailureRoot("structured-retry-boundary")
        try {
            let oneCall = FailureProviderFake()
            @Expect(executeTeacherFailureClaudeClassifier(
                ["--request", direct[1], "--output", direct[2]], executor: oneCall,
                claudeExecutable: "/fake/claude", timeoutMillis: 1000).ok, true)
            @Expect(oneCall.calls, 1)

            let recovered = FailureProviderFake(mode: "contract_then_ok")
            let result = executeTeacherFailureClaudeClassifier(
                ["--request", positive[1], "--output", positive[2]], executor: recovered,
                claudeExecutable: "/fake/claude", timeoutMillis: 1000)
            @Expect(result.ok, true); @Expect(result.diagnostic, "ok"); @Expect(recovered.calls, 2)
            @Expect(parseTeacherFailureAssetClassifierResponse(
                teacherReadUtf8File(positive[2]).trimAscii()).gapKind, "rules_gap")

            let rejected = FailureProviderFake(mode: "contract_twice")
            let failed = executeTeacherFailureClaudeClassifier(
                ["--request", negative[1], "--output", negative[2]], executor: rejected,
                claudeExecutable: "/fake/claude", timeoutMillis: 1000)
            @Expect(failed.ok, false); @Expect(failed.diagnostic, "response_contract_invalid")
            @Expect(rejected.calls, 2); @Expect(exists(Path(negative[2])), false)

            let processFailure = FailureProviderFake(mode: "nonzero")
            let failClosed = executeTeacherFailureClaudeClassifier(
                ["--request", boundary[1], "--output", boundary[2]], executor: processFailure,
                claudeExecutable: "/fake/claude", timeoutMillis: 1000)
            @Expect(failClosed.diagnostic, "classifier_process_failed")
            @Expect(processFailure.calls, 1); @Expect(exists(Path(boundary[2])), false)
        } finally {
            try { remove(Path(direct[0]), recursive: true) } catch (_: Exception) {}
            try { remove(Path(positive[0]), recursive: true) } catch (_: Exception) {}
            try { remove(Path(negative[0]), recursive: true) } catch (_: Exception) {}
            try { remove(Path(boundary[0]), recursive: true) } catch (_: Exception) {}
        }
    }

    // CPE-UT-01 / CPE-POS-01 / CPE-NEG-01 / CPE-BND-01 / CPE-HIST-01:
    // classifier-B receives the configured GLM endpoint through Claude's supported
    // process environment without exposing either value in argv or diagnostics.
    @TestCase public func claudeAdapterMapsGlmEnvironmentToAnthropicChildOnly(): Unit {
        let oldKey = getVariable("GLM_API_KEY"); let oldBase = getVariable("GLM_BASE_URL")
        let fixture = prepareFailureRoot("glm-environment-alias")
        try {
            setVariable("GLM_API_KEY", "test-secret-中文🙂")
            setVariable("GLM_BASE_URL", "http://127.0.0.1:18992")
            let provider = FailureProviderFake()
            let result = executeTeacherFailureClaudeClassifier(
                ["--request", fixture[1], "--output", fixture[2]], executor: provider,
                claudeExecutable: "/fake/claude", timeoutMillis: 1000)
            @Expect(result.ok, true)
            @Expect(failureProviderEnv(provider.observedEnv, "ANTHROPIC_AUTH_TOKEN"), "test-secret-中文🙂")
            @Expect(failureProviderEnv(provider.observedEnv, "ANTHROPIC_BASE_URL"), "http://127.0.0.1:18992")
            @Expect(failureProviderEnv(provider.observedEnv, "ANTHROPIC_MODEL"), "GLM-5.2")
            @Expect(failureProviderEnv(provider.observedEnv, "ANTHROPIC_MAX_RETRIES"), "0")
            @Expect(failureProviderEnv(provider.observedEnv, "CLAUDE_CODE_MAX_RETRIES"), "0")
            @Expect(failureProviderEnv(provider.observedEnv, "CLAUDE_CODE_DISABLE_THINKING"), "1")
            @Expect(failureProviderEnv(provider.observedEnv, "CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING"), "1")
            @Expect(failureProviderEnv(provider.observedEnv, "DISABLE_INTERLEAVED_THINKING"), "1")
            @Expect(failureProviderEnv(provider.observedEnv, "CLAUDE_CODE_EFFORT_LEVEL"), "low")
            @Expect(failureProviderEnv(provider.observedEnv, "CLAUDE_CODE_EXTRA_BODY"),
                "{\"metadata\":{},\"thinking\":{\"type\":\"disabled\"}}")
            for (arg in provider.observedArgs) {
                @Expect(arg.contains("test-secret-中文🙂"), false)
                @Expect(arg.contains("127.0.0.1:18992"), false)
            }
            remove(Path(fixture[2]))
            setVariable("GLM_API_KEY", ""); setVariable("GLM_BASE_URL", "")
            let empty = FailureProviderFake()
            @Expect(executeTeacherFailureClaudeClassifier(
                ["--request", fixture[1], "--output", fixture[2]], executor: empty,
                claudeExecutable: "/fake/claude", timeoutMillis: 1000).ok, true)
            @Expect(failureProviderEnv(empty.observedEnv, "ANTHROPIC_AUTH_TOKEN"), "")
            @Expect(failureProviderEnv(empty.observedEnv, "ANTHROPIC_BASE_URL"), "")
        } finally {
            match (oldKey) { case Some(value) => setVariable("GLM_API_KEY", value); case None => setVariable("GLM_API_KEY", "") }
            match (oldBase) { case Some(value) => setVariable("GLM_BASE_URL", value); case None => setVariable("GLM_BASE_URL", "") }
            try { remove(Path(fixture[0]), recursive: true) } catch (_: Exception) {}
        }
    }

    // T-CJ032-PR-UNIT-01 / T-CJ032-PR-NEG-01: the production adapter entrypoint
    // resolves only the frozen canonical runtime and never falls back to PATH.
    @TestCase public func claudeAdapterUsesOnlyCanonicalRuntimeEnvironment(): Unit {
        let runtimeKey = TEACHER_FAILURE_PROVIDER_RUNTIME_ENV
        let hashKey = TEACHER_FAILURE_PROVIDER_RUNTIME_HASH_ENV
        let oldRuntime = getVariable(runtimeKey); let oldHash = getVariable(hashKey)
        let root = failureRoot("canonical-runtime")
        try {
            Directory.create(Path(root), recursive: true)
            let runtime = "${canonicalize(Path(root)).toString()}/claude"
            _ = teacherAtomicWrite(runtime, "deterministic provider runtime\n")
            @Expect(launch("/bin/chmod", ["700", runtime]).wait(), Int64(0))
            setVariable(runtimeKey, runtime)
            setVariable(hashKey, teacherValidationExecutableHash(runtime))
            let positive = prepareFailureRoot("canonical-runtime-positive")
            let provider = FailureProviderFake()
            try {
                @Expect(runTeacherFailureClaudeClassifier(
                    ["--request", positive[1], "--output", positive[2]],
                    executor: provider, timeoutMillis: 1000), Int64(0))
                @Expect(provider.observedExecutable, runtime)
            } finally { try { remove(Path(positive[0]), recursive: true) } catch (_: Exception) {} }

            for ((tag, configuredRuntime, configuredHash) in [
                ("missing", "", ""),
                ("relative", "claude", teacherValidationExecutableHash(runtime)),
                ("hash-drift", runtime, "sha256:${teacherStableHash("drift")}")
            ]) {
                setVariable(runtimeKey, configuredRuntime); setVariable(hashKey, configuredHash)
                let negative = prepareFailureRoot("canonical-runtime-${tag}")
                let blocked = FailureProviderFake()
                try {
                    @Expect(runTeacherFailureClaudeClassifier(
                        ["--request", negative[1], "--output", negative[2]],
                        executor: blocked, timeoutMillis: 1000), Int64(1))
                    @Expect(blocked.observedExecutable, "")
                    @Expect(teacherReadUtf8File("${negative[0]}/classifier-diagnostic.json").contains(
                        "\"diagnostic\":\"adapter_identity_invalid\""), true)
                    @Expect(exists(Path(negative[2])), false)
                } finally { try { remove(Path(negative[0]), recursive: true) } catch (_: Exception) {} }
            }
        } finally {
            match (oldRuntime) { case Some(value) => setVariable(runtimeKey, value); case None => setVariable(runtimeKey, "") }
            match (oldHash) { case Some(value) => setVariable(hashKey, value); case None => setVariable(hashKey, "") }
            try { remove(Path(root), recursive: true) } catch (_: Exception) {}
        }
    }

    @TestCase public func claudeAdapterUsesTenMinuteBudgetAndPersistsTimeoutDiagnostic(): Unit {
        @Expect(FAILURE_CLAUDE_CLASSIFIER_TIMEOUT_MILLIS, 600000)
        let fixture = prepareFailureRoot("claude-timeout-sidecar")
        try {
            @Expect(runTeacherFailureClaudeClassifier(
                ["--request", fixture[1], "--output", fixture[2]],
                executor: FailureProviderFake(mode: "timeout"),
                claudeExecutable: "/fake/claude"), 1)
            @Expect(teacherReadUtf8File("${fixture[0]}/classifier-diagnostic.json"),
                "{\"schemaVersion\":\"cangjie-teacher-classifier-diagnostic-v1\",\"diagnostic\":\"classifier_timeout\"}\n")
            @Expect(exists(Path(fixture[2])), false)
        } finally { try { remove(Path(fixture[0]), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func claudeAdapterUsesFrozenSingleTurnTerminalJsonProfile(): Unit {
        let fixture = prepareFailureRoot("claude-profile")
        let provider = FailureProviderFake()
        try {
            @Expect(executeTeacherFailureClaudeClassifier(
                ["--request", fixture[1], "--output", fixture[2]],
                executor: provider, claudeExecutable: "/fake/claude",
                timeoutMillis: 1000).ok, true)
            for (value in ["--bare", "--tools", "--disable-slash-commands",
                "--setting-sources", "--max-turns", "1", "--verbose",
                "--no-session-persistence", "--output-format", "stream-json",
                "--strict-mcp-config",
                "--dangerously-skip-permissions"]) {
                @Expect(provider.observedArgs.contains(value), true)
            }
            @Expect(provider.observedArgs.contains("--effort"), false)
            @Expect(provider.observedArgs.contains("--json-schema"), false)
            let prompt = provider.observedArgs[1]
            for (mapping in ["knowledge_gap/missing_versioned_fact",
                "procedure_gap/missing_reusable_procedure", "rules_gap/missing_global_invariant",
                "combined gap and multiple_reusable_gaps", "infrastructure_failure/infrastructure_only"]) {
                @Expect(prompt.contains(mapping), true)
            }
            @Expect(prompt.contains("Classify the root cause, not a surfaced compiler symptom."), true)
            @Expect(prompt.contains("A fact already supplied by the authority is not missing knowledge."), true)
            @Expect(prompt.contains("evaluator-owned completion-only boundary"), true)
        } finally { try { remove(Path(fixture[0]), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func claudeAdapterAcceptsStrictTerminalTextJson(): Unit {
        let fixture = prepareFailureRoot("claude-terminal-text")
        try {
            let result = executeTeacherFailureClaudeClassifier(
                ["--request", fixture[1], "--output", fixture[2]],
                executor: FailureProviderFake(mode: "terminal_text"), claudeExecutable: "/fake/claude",
                timeoutMillis: 1000)
            @Expect(result.ok, true); @Expect(result.diagnostic, "ok")
            @Expect(parseTeacherFailureAssetClassifierResponse(
                teacherReadUtf8File(fixture[2]).trimAscii()).gapKind, "rules_gap")
        } finally { try { remove(Path(fixture[0]), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func codexAndClaudeShareRootCauseClassificationPolicy(): Unit {
        let codexFixture = prepareFailureRoot("codex-root-cause-policy")
        let claudeFixture = prepareFailureRoot("claude-root-cause-policy")
        let codex = FailureProviderFake()
        let claude = FailureProviderFake()
        try {
            @Expect(executeTeacherFailureCodexClassifier(
                ["--request", codexFixture[1], "--output", codexFixture[2]],
                executor: codex, codexExecutable: "/fake/codex", timeoutMillis: 1000).ok, true)
            @Expect(executeTeacherFailureClaudeClassifier(
                ["--request", claudeFixture[1], "--output", claudeFixture[2]],
                executor: claude, claudeExecutable: "/fake/claude", timeoutMillis: 1000).ok, true)
            let codexPrompt = codex.observedArgs[codex.observedArgs.size - 1]
            let claudePrompt = claude.observedArgs[1]
            for (policy in ["Classify the root cause, not a surfaced compiler symptom.",
                "A fact already supplied by the authority is not missing knowledge.",
                "evaluator-owned completion-only boundary", "rules_gap/missing_global_invariant only"]) {
                @Expect(codexPrompt.contains(policy), true)
                @Expect(claudePrompt.contains(policy), true)
            }
        } finally {
            try { remove(Path(codexFixture[0]), recursive: true) } catch (_: Exception) {}
            try { remove(Path(claudeFixture[0]), recursive: true) } catch (_: Exception) {}
        }
    }

    @TestCase public func claudeAdapterAcceptsVerboseJsonArrayWithBoundInitAndTerminal(): Unit {
        let fixture = prepareFailureRoot("claude-verbose-array")
        try {
            let result = executeTeacherFailureClaudeClassifier(
                ["--request", fixture[1], "--output", fixture[2]],
                executor: FailureProviderFake(mode: "verbose"), claudeExecutable: "/fake/claude",
                timeoutMillis: 1000)
            @Expect(result.ok, true)
            @Expect(result.diagnostic, "ok")
            @Expect(parseTeacherFailureAssetClassifierResponse(
                teacherReadUtf8File(fixture[2]).trimAscii()).gapKind, "rules_gap")
        } finally { try { remove(Path(fixture[0]), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func claudeVerboseJsonArrayFailsClosedWithoutUniqueBoundEvidence(): Unit {
        for ((mode, expected) in [
            ("verbose_wrong_model", "observed_model_mismatch"),
            ("verbose_missing_init", "missing_init"),
            ("verbose_duplicate_result", "missing_or_duplicate_terminal_result")
        ]) {
            let fixture = prepareFailureRoot("claude-${mode}")
            try {
                let result = executeTeacherFailureClaudeClassifier(
                    ["--request", fixture[1], "--output", fixture[2]],
                    executor: FailureProviderFake(mode: mode), claudeExecutable: "/fake/claude",
                    timeoutMillis: 1000)
                @Expect(result.ok, false)
                @Expect(result.diagnostic, expected)
                @Expect(exists(Path(fixture[2])), false)
            } finally { try { remove(Path(fixture[0]), recursive: true) } catch (_: Exception) {} }
        }
    }

    @TestCase public func codexAndClaudeSealCanonicalRulesAndInfrastructure(): Unit {
        let a = prepareFailureRoot("valid-codex")
        let b = prepareFailureRoot("valid-claude")
        try {
            let codex = executeTeacherFailureCodexClassifier(["--request", a[1], "--output", a[2]],
                executor: FailureProviderFake(), codexExecutable: "/fake/codex", timeoutMillis: 1000)
            @Expect(codex.ok, true); @Expect(codex.diagnostic, "ok")
            let codexRaw = teacherReadUtf8File(a[2]).trimAscii()
            let codexParsed = parseTeacherFailureAssetClassifierResponse(codexRaw)
            @Expect(codexParsed.gapKind, "rules_gap")
            @Expect(codexRaw, renderTeacherFailureAssetClassifierResponse(codexParsed))

            let claude = executeTeacherFailureClaudeClassifier(["--output", b[2], "--request", b[1]],
                executor: FailureProviderFake(classification: failureInfrastructureJson()),
                claudeExecutable: "/fake/claude", timeoutMillis: 1000)
            @Expect(claude.ok, true); @Expect(claude.diagnostic, "ok")
            let claudeRaw = teacherReadUtf8File(b[2]).trimAscii()
            let claudeParsed = parseTeacherFailureAssetClassifierResponse(claudeRaw)
            @Expect(claudeParsed.gapKind, "infrastructure_failure")
            @Expect(claudeRaw, renderTeacherFailureAssetClassifierResponse(claudeParsed))
        } finally {
            try { remove(Path(a[0]), recursive: true) } catch (_: Exception) {}
            try { remove(Path(b[0]), recursive: true) } catch (_: Exception) {}
        }
    }

    @TestCase public func argumentsRejectMissingDuplicateUnknownAndRelativePaths(): Unit {
        let fixture = prepareFailureRoot("arguments")
        try {
            for (args in [
                ["--request", fixture[1]],
                ["--request", fixture[1], "--request", fixture[1]],
                ["--request", fixture[1], "--unknown", fixture[2]],
                ["--request", "request.json", "--output", "response.json"]
            ]) {
                @Expect(executeTeacherFailureCodexClassifier(args, executor: FailureProviderFake(),
                    codexExecutable: "/fake/codex", timeoutMillis: 1000).ok, false)
                @Expect(executeTeacherFailureClaudeClassifier(args, executor: FailureProviderFake(),
                    claudeExecutable: "/fake/claude", timeoutMillis: 1000).ok, false)
            }
            let outside = "${fixture[0]}-outside.json"
            @Expect(executeTeacherFailureCodexClassifier(["--request", fixture[1], "--output", outside],
                executor: FailureProviderFake(), codexExecutable: "/fake/codex", timeoutMillis: 1000).diagnostic,
                "adapter_path_invalid")
            @Expect(executeTeacherFailureClaudeClassifier(["--request", fixture[1], "--output", outside],
                executor: FailureProviderFake(), claudeExecutable: "/fake/claude", timeoutMillis: 1000).diagnostic,
                "adapter_path_invalid")
        } finally { try { remove(Path(fixture[0]), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func providersFailClosedForTransportAndEncodingErrors(): Unit {
        for (provider in ["codex", "claude"]) {
            for (mode in ["timeout", "nonzero", "malformed", "invalid_utf8"]) {
                let fixture = prepareFailureRoot("${provider}-${mode}")
                try {
                    let result = if (provider == "codex") {
                        executeTeacherFailureCodexClassifier(["--request", fixture[1], "--output", fixture[2]],
                            executor: FailureProviderFake(mode: mode), codexExecutable: "/fake/codex", timeoutMillis: 1000)
                    } else {
                        executeTeacherFailureClaudeClassifier(["--request", fixture[1], "--output", fixture[2]],
                            executor: FailureProviderFake(mode: mode), claudeExecutable: "/fake/claude", timeoutMillis: 1000)
                    }
                    @Expect(result.ok, false)
                    @Expect(exists(Path(fixture[2])), false)
                } finally { try { remove(Path(fixture[0]), recursive: true) } catch (_: Exception) {} }
            }
        }
    }

    @TestCase public func claudeVerboseOutputRetainsControlledOneMegabyteLimit(): Unit {
        let fixture = prepareFailureRoot("claude-large-output")
        try {
            let result = executeTeacherFailureClaudeClassifier(
                ["--request", fixture[1], "--output", fixture[2]],
                executor: FailureProviderFake(mode: "large_output"), claudeExecutable: "/fake/claude",
                timeoutMillis: 1000)
            @Expect(result.ok, false)
            @Expect(result.diagnostic, "classifier_output_too_large")
            @Expect(exists(Path(fixture[2])), false)
        } finally { try { remove(Path(fixture[0]), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func requestEncodingSizeSecretAndCaseLeakageFailClosed(): Unit {
        for ((tag, body, expected) in [
            ("secret", failureRequest().replace("provider timeout", "token=secret"), "request_contract_invalid"),
            ("case", failureRequest().replace("provider timeout", "CJ-HUMANEVAL-077"), "request_contract_invalid"),
            ("large", failureLargeRequest(), "request_too_large")
        ]) {
            let fixture = prepareFailureRoot("request-${tag}")
            try {
                _ = teacherAtomicWrite(fixture[1], body)
                @Expect(executeTeacherFailureCodexClassifier(["--request", fixture[1], "--output", fixture[2]],
                    executor: FailureProviderFake(), codexExecutable: "/fake/codex", timeoutMillis: 1000).diagnostic,
                    expected)
                @Expect(executeTeacherFailureClaudeClassifier(["--request", fixture[1], "--output", fixture[2]],
                    executor: FailureProviderFake(), claudeExecutable: "/fake/claude", timeoutMillis: 1000).diagnostic,
                    expected)
            } finally { try { remove(Path(fixture[0]), recursive: true) } catch (_: Exception) {} }
        }
        let invalid = prepareFailureRoot("request-encoding")
        try {
            File.writeTo(Path(invalid[1]), [UInt8(0xff), UInt8(0xfe)])
            @Expect(executeTeacherFailureCodexClassifier(["--request", invalid[1], "--output", invalid[2]],
                executor: FailureProviderFake(), codexExecutable: "/fake/codex", timeoutMillis: 1000).diagnostic,
                "invalid_request_encoding")
            @Expect(executeTeacherFailureClaudeClassifier(["--request", invalid[1], "--output", invalid[2]],
                executor: FailureProviderFake(), claudeExecutable: "/fake/claude", timeoutMillis: 1000).diagnostic,
                "invalid_request_encoding")
        } finally { try { remove(Path(invalid[0]), recursive: true) } catch (_: Exception) {} }
    }

    @TestCase public func forbiddenAndNonCanonicalResponsesAreRejected(): Unit {
        for (bad in [
            "{\"gapKind\":\"rules_gap\",\"knowledgeEligible\":false,\"skillEligible\":false,\"rulesEligible\":true,\"classificationReasonCode\":\"token=secret\"}",
            "{\"gapKind\":\"rules_gap\",\"knowledgeEligible\":false,\"skillEligible\":false,\"rulesEligible\":true,\"classificationReasonCode\":\"/home/private\"}",
            "{\"gapKind\":\"rules_gap\",\"knowledgeEligible\":false,\"skillEligible\":false,\"rulesEligible\":true,\"classificationReasonCode\":\"Authorization header\"}",
            "{\"gapKind\":\"rules_gap\",\"knowledgeEligible\":false,\"skillEligible\":false,\"rulesEligible\":true,\"classificationReasonCode\":\"api_key value\"}",
            "{\"gapKind\":\"rules_gap\",\"knowledgeEligible\":false,\"skillEligible\":false,\"rulesEligible\":true,\"classificationReasonCode\":\"hidden-test detail\"}",
            "{\"gapKind\":\"rules_gap\",\"knowledgeEligible\":false,\"skillEligible\":false,\"rulesEligible\":true,\"classificationReasonCode\":\"reference solution detail\"}",
            "{\"gapKind\":\"rules_gap\",\"knowledgeEligible\":false,\"skillEligible\":false,\"rulesEligible\":false,\"classificationReasonCode\":\"missing_global_invariant\"}"
        ]) {
            let a = prepareFailureRoot("bad-codex")
            let b = prepareFailureRoot("bad-claude")
            try {
                @Expect(executeTeacherFailureCodexClassifier(["--request", a[1], "--output", a[2]],
                    executor: FailureProviderFake(classification: bad), codexExecutable: "/fake/codex",
                    timeoutMillis: 1000).ok, false)
                @Expect(executeTeacherFailureClaudeClassifier(["--request", b[1], "--output", b[2]],
                    executor: FailureProviderFake(classification: bad), claudeExecutable: "/fake/claude",
                    timeoutMillis: 1000).ok, false)
            } finally {
                try { remove(Path(a[0]), recursive: true) } catch (_: Exception) {}
                try { remove(Path(b[0]), recursive: true) } catch (_: Exception) {}
            }
        }
    }
}

private class R7FailureTextStreamFake <: TeacherCommandExecutor {
    private let stream: String
    public var calls: Int64 = 0
    public init(stream: String) { this.stream = stream }
    public func execute(_: TeacherCommandSpec): TeacherProcessResult {
        calls += 1
        TeacherProcessResult(0, stream)
    }
}

private func r7FailureStreamEscape(value: String): String {
    value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
        .replace("\r", "\\r").replace("\t", "\\t")
}

private func r7FailureTextStream(model: String, mode!: String = "ok"): String {
    if (mode == "malformed_json") { return "{" }
    if (mode == "invalid_encoding") { return "invalid_response_encoding" }
    let initModel = if (mode == "wrong_init") { "GLM-5.1" } else { "GLM-5.2" }
    let usageModel = if (mode == "wrong_usage") { "GLM-5.1" } else { "GLM-5.2" }
    let payload = r7FailureStreamEscape(failureRulesJson())
    let initEvent = "{\"type\":\"system\",\"subtype\":\"init\",\"model\":\"${initModel}\"}\n"
    let thinking = "{\"type\":\"assistant\",\"message\":{\"model\":\"GLM-5.2\",\"content\":[{\"type\":\"thinking\",\"thinking\":\"review public syntax 中文🙂\"}]}}\n"
    let tool = if (mode == "tool") { "{\"type\":\"tool_use\"}," } else { "" }
    let text = "{\"type\":\"assistant\",\"message\":{\"model\":\"${r7FailureStreamEscape(model)}\",\"content\":[${tool}{\"type\":\"text\",\"text\":\"${payload}\"}]}}\n"
    let terminal = "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"modelUsage\":{\"${usageModel}\":{}},\"result\":\"${payload}\"}\n"
    (if (mode == "missing_init") { "" } else { initEvent }) + thinking + text +
        (if (mode == "duplicate_text") { text } else { "" }) + terminal
}
