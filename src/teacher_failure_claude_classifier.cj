package cangjie_teacher

import std.collection.*
import std.env.getVariable
import std.fs.*
import stdx.encoding.json.*

private let FAILURE_CLAUDE_MODEL = "GLM-5.2"
private let FAILURE_CLAUDE_REQUEST_MAX_BYTES: Int64 = 262144
private let FAILURE_CLAUDE_OUTPUT_MAX_BYTES: Int64 = 1048576
public let FAILURE_CLAUDE_CLASSIFIER_TIMEOUT_MILLIS: Int64 = 600000

public func runTeacherFailureClaudeClassifier(args: Array<String>,
    executor!: TeacherCommandExecutor = NativeTeacherCommandExecutor(),
    claudeExecutable!: String = "",
    timeoutMillis!: Int64 = FAILURE_CLAUDE_CLASSIFIER_TIMEOUT_MILLIS): Int64 {
    let runtime = if (claudeExecutable.isEmpty()) {
        failureClaudeProviderRuntime()
    } else { claudeExecutable }
    let result = executeTeacherFailureClaudeClassifier(args, executor: executor,
        claudeExecutable: runtime, timeoutMillis: timeoutMillis)
    if (result.ok) { return 0 }
    let parsed = failureClaudeOptions(args)
    if (parsed[2] == "ok") {
        let safe = if (failureClaudeDiagnosticAllowed(result.diagnostic)) {
            result.diagnostic
        } else {
            "classifier_failure_unknown"
        }
        try {
            _ = teacherAtomicWrite(Path(parsed[0]).parent.join("classifier-diagnostic.json").toString(),
                "{\"schemaVersion\":\"cangjie-teacher-classifier-diagnostic-v1\",\"diagnostic\":\"${safe}\"}\n")
        } catch (_: Exception) {}
    }
    1
}

private func failureClaudeProviderRuntime(): String {
    let executable = match (getVariable(TEACHER_FAILURE_PROVIDER_RUNTIME_ENV)) {
        case Some(value) => value
        case None => ""
    }
    let expectedHash = match (getVariable(TEACHER_FAILURE_PROVIDER_RUNTIME_HASH_ENV)) {
        case Some(value) => value
        case None => ""
    }
    if (executable.isEmpty() || executable.contains("\n") || executable.contains("\r") ||
        !expectedHash.startsWith("sha256:")) {
        return ""
    }
    try {
        let path = Path(executable)
        if (!path.isAbsolute() || !exists(path)) { return "" }
        if (FileInfo(path).isSymbolicLink() || !FileInfo(path).isRegular() ||
            canonicalize(path).toString() != executable ||
            teacherValidationExecutableHash(executable) != expectedHash) {
            return ""
        }
        executable
    } catch (_: Exception) { "" }
}

private func failureClaudeDiagnosticAllowed(value: String): Bool {
    ["invalid_adapter_arguments", "adapter_identity_invalid", "adapter_path_invalid",
        "invalid_request_encoding", "request_too_large", "request_contract_invalid",
        "classifier_timeout", "classifier_process_failed", "invalid_response_encoding",
        "classifier_output_too_large", "malformed_json", "provider_identity_mismatch",
        "malformed_terminal_json", "classifier_unsuccessful_result",
        "observed_model_mismatch", "malformed_structured_output",
        "missing_init", "duplicate_init", "missing_or_duplicate_terminal_result",
        "response_contract_invalid", "response_contains_forbidden_data",
        "response_write_failed"].contains(value)
}

public func executeTeacherFailureClaudeClassifier(args: Array<String>,
    executor!: TeacherCommandExecutor, claudeExecutable!: String,
    timeoutMillis!: Int64): TeacherFailureCodexResult {
    let result = TeacherFailureCodexResult()
    // Claude shares the strict two-path parser, request validator, canonical sealer,
    // and diagnostics with Codex; only the provider transport differs.
    let parsed = failureClaudeOptions(args)
    if (parsed[2] != "ok") { result.diagnostic = parsed[2]; return result }
    if (timeoutMillis < 1 || timeoutMillis > 3600000 || claudeExecutable.trimAscii() == "") {
        result.diagnostic = "adapter_identity_invalid"; return result
    }
    let request = parsed[0]; let output = parsed[1]
    if (!failureClaudePathsValid(request, output)) { result.diagnostic = "adapter_path_invalid"; return result }
    let raw = try { String.fromUtf8(File.readFrom(Path(request))) } catch (_: Exception) {
        result.diagnostic = "invalid_request_encoding"; return result
    }
    if (raw.toArray().size > FAILURE_CLAUDE_REQUEST_MAX_BYTES) { result.diagnostic = "request_too_large"; return result }
    let hash = try { failureClaudeRequestHash(raw.trimAscii()) } catch (e: IllegalArgumentException) {
        result.diagnostic = e.message; return result
    }
    let workspace = canonicalize(Path(request).parent).toString()
    let decisions = "knowledge_gap => (true,false,false) / missing_versioned_fact\n" +
        "procedure_gap => (false,true,false) / missing_reusable_procedure\n" +
        "rules_gap => (false,false,true) / missing_global_invariant\n" +
        "knowledge_procedure_gap => (true,true,false) / multiple_reusable_gaps\n" +
        "knowledge_rules_gap => (true,false,true) / multiple_reusable_gaps\n" +
        "procedure_rules_gap => (false,true,true) / multiple_reusable_gaps\n" +
        "all_assets_gap => (true,true,true) / multiple_reusable_gaps\n" +
        "none => (false,false,false) / no_reusable_gap\n" +
        "reasoning_error => (false,false,false) / reasoning_only\n" +
        "translation_defect => (false,false,false) / translation_defect_only\n" +
        "infrastructure_failure => (false,false,false) / infrastructure_only\n"
    let prompt = "Classify this sanitized Cangjie Student failure. Return exactly one compact raw JSON object " +
        "with only gapKind, knowledgeEligible, skillEligible, rulesEligible, and classificationReasonCode. " +
        "Do not emit reasoning, prose, Markdown, code fences, or leading/trailing text. " +
        "Choose exactly one valid gapKind/eligibility/reason combination. Reusable missing facts use " +
        "knowledge_gap/missing_versioned_fact; reusable procedures use procedure_gap/missing_reusable_procedure; " +
        "global behavioral constraints use rules_gap/missing_global_invariant; combinations use the matching " +
        "combined gap and multiple_reusable_gaps. Use infrastructure_failure/infrastructure_only for provider, " +
        "timeout, protocol, runner, or environment failures. Classify the root cause, not a surfaced compiler symptom. " +
        "A fact already supplied by the authority is not missing knowledge. If the supplied syntax fact is known and " +
        "the failure violates an evaluator-owned completion-only boundary, use rules_gap/missing_global_invariant only. " +
        "Use the exact field names and enum tokens in this output schema; do not invent aliases:\n" +
        failureClaudeSchema() + "\nLegal decisions: gapKind => " +
        "(knowledgeEligible,skillEligible,rulesEligible) / classificationReasonCode:\n" + decisions +
        "Never reveal case identifiers, hidden tests, reference " +
        "solutions, credentials, or local paths. Request:\n" + raw.trimAscii()
    var structuredAttempt: Int64 = 0
    while (structuredAttempt < 2) {
        let process = executor.execute(TeacherCommandSpec(claudeExecutable,
            ["-p", prompt, "--bare", "--tools", "", "--disable-slash-commands",
             "--setting-sources", "", "--max-turns", "1", "--verbose",
             "--no-session-persistence", "--model", FAILURE_CLAUDE_MODEL,
             "--output-format", "stream-json", "--strict-mcp-config", "--mcp-config",
             "{\"mcpServers\":{}}",
             "--dangerously-skip-permissions"], workspace,
            env: failureClaudeProviderEnvironment(), timeoutMillis: timeoutMillis))
        if (process.timedOut) { result.diagnostic = "classifier_timeout"; return result }
        if (process.exitCode != 0) { result.diagnostic = "classifier_process_failed"; return result }
        if (process.output == "invalid_response_encoding") { result.diagnostic = "invalid_response_encoding"; return result }
        if (process.output.toArray().size > FAILURE_CLAUDE_OUTPUT_MAX_BYTES) { result.diagnostic = "classifier_output_too_large"; return result }
        let model = try { failureClaudeTerminal(process.output) } catch (e: IllegalArgumentException) {
            result.diagnostic = e.message; return result
        }
        let response = try { failureClaudeSeal(hash, model) } catch (e: IllegalArgumentException) {
            if (e.message == "response_contract_invalid" && structuredAttempt == 0) {
                structuredAttempt += 1
                continue
            }
            result.diagnostic = e.message; return result
        }
        try { _ = teacherAtomicWrite(output, response + "\n") }
        catch (_: Exception) { result.diagnostic = "response_write_failed"; return result }
        result.ok = true; result.diagnostic = "ok"; return result
    }
    result.diagnostic = "response_contract_invalid"; result
}

private func failureClaudeProviderEnvironment(): Array<(String, String)> {
    let environment = ArrayList<(String, String)>()
    environment.add(("ANTHROPIC_MODEL", FAILURE_CLAUDE_MODEL))
    environment.add(("ANTHROPIC_MAX_RETRIES", "0"))
    environment.add(("CLAUDE_CODE_MAX_RETRIES", "0"))
    environment.add(("CLAUDE_CODE_DISABLE_THINKING", "1"))
    environment.add(("CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING", "1"))
    environment.add(("DISABLE_INTERLEAVED_THINKING", "1"))
    environment.add(("CLAUDE_CODE_EFFORT_LEVEL", "low"))
    environment.add(("CLAUDE_CODE_EXTRA_BODY", "{\"metadata\":{},\"thinking\":{\"type\":\"disabled\"}}"))
    match (getVariable("GLM_API_KEY")) {
        case Some(value) => if (!value.isEmpty()) { environment.add(("ANTHROPIC_AUTH_TOKEN", value)) }
        case None => ()
    }
    match (getVariable("GLM_BASE_URL")) {
        case Some(value) => if (!value.isEmpty()) { environment.add(("ANTHROPIC_BASE_URL", value)) }
        case None => ()
    }
    environment.toArray()
}

private func failureClaudeOptions(args: Array<String>): (String, String, String) {
    if (args.size != 4) { return ("", "", "invalid_adapter_arguments") }
    if (args[0] == "--request" && args[2] == "--output" && args[1].trimAscii() != "" && args[3].trimAscii() != "") {
        return (args[1].trimAscii(), args[3].trimAscii(), "ok")
    }
    if (args[0] == "--output" && args[2] == "--request" && args[1].trimAscii() != "" && args[3].trimAscii() != "") {
        return (args[3].trimAscii(), args[1].trimAscii(), "ok")
    }
    ("", "", "invalid_adapter_arguments")
}

private func failureClaudePathsValid(request: String, output: String): Bool {
    try {
        Path(request).isAbsolute() && Path(output).isAbsolute() && exists(Path(request)) &&
            !exists(Path(output)) && request != output && !FileInfo(Path(request)).isSymbolicLink() &&
            canonicalize(Path(request)).toString() == request &&
            canonicalize(Path(request).parent).toString() == canonicalize(Path(output).parent).toString() &&
            Path(request).parent.join(Path(request).fileName).toString() == request &&
            Path(output).parent.join(Path(output).fileName).toString() == output
    } catch (_: Exception) { false }
}

private func failureClaudeRequestHash(raw: String): String {
    try {
        let object = JsonValue.fromStr(raw).asObject()
        let hash = failureClaudeString(object, "failureEvidenceHash")
        let canonical = renderTeacherFailureAssetClassifierRequest(TeacherFailureAssetClassifierRequest(hash,
            failureClaudeString(object, "observation"), failureClaudeString(object, "publicSummary"),
            failureClaudeString(object, "authority")))
        if (object.getFields().size != 5 || hash.toRuneArray().size != 64 || raw != canonical) {
            throw IllegalArgumentException("request_contract_invalid")
        }
        hash
    } catch (_: Exception) { throw IllegalArgumentException("request_contract_invalid") }
}

private func failureClaudeEvents(raw: String): ArrayList<JsonObject> {
    let events = ArrayList<JsonObject>()
    try {
        let value = JsonValue.fromStr(raw)
        try { events.add(value.asObject()); return events } catch (_: Exception) {}
        for (item in value.asArray().getItems()) { events.add(item.asObject()) }
        if (!events.isEmpty()) { return events }
    } catch (_: Exception) {}
    try {
        for (line in raw.split("\n")) {
            if (!line.trimAscii().isEmpty()) { events.add(JsonValue.fromStr(line).asObject()) }
        }
    } catch (_: Exception) { throw IllegalArgumentException("malformed_terminal_json") }
    if (events.isEmpty()) { throw IllegalArgumentException("malformed_terminal_json") }
    events
}

private func failureClaudeTerminal(raw: String): String {
    try {
        let events = failureClaudeEvents(raw)
        var initCount: Int64 = 0; var observedModel = ""
        var terminalCount: Int64 = 0; var terminal: ?JsonObject = None
        var textCount: Int64 = 0; var text = ""; var textModel = ""
        var toolEvents: Int64 = 0
        for (object in events) {
            let kind = failureClaudeString(object, "type")
            if (kind == "system" && failureClaudeString(object, "subtype") == "init") {
                initCount += 1; observedModel = failureClaudeString(object, "model")
            }
            if (kind == "result") { terminalCount += 1; terminal = Some<JsonObject>(object) }
            if (kind != "assistant" && kind != "user") { continue }
            let message = try { object.get("message").getOrThrow().asObject() }
                catch (_: Exception) { continue }
            let content = try { message.get("content").getOrThrow().asArray().getItems() }
                catch (_: Exception) { continue }
            for (value in content) {
                let entry = try { value.asObject() } catch (_: Exception) { continue }
                let contentKind = failureClaudeString(entry, "type")
                if (contentKind == "tool_use" || contentKind == "tool_result") { toolEvents += 1 }
                if (kind == "assistant" && contentKind == "text") {
                    textCount += 1; text = failureClaudeString(entry, "text")
                    textModel = failureClaudeString(message, "model")
                }
            }
        }
        if (terminalCount != 1) { throw IllegalArgumentException("missing_or_duplicate_terminal_result") }
        let object = match (terminal) { case Some(value) => value case None =>
            throw IllegalArgumentException("missing_or_duplicate_terminal_result") }
        if (events.size > 1) {
            if (initCount == 0) { throw IllegalArgumentException("missing_init") }
            if (initCount > 1) { throw IllegalArgumentException("duplicate_init") }
            if (observedModel != FAILURE_CLAUDE_MODEL) {
                throw IllegalArgumentException("observed_model_mismatch")
            }
        }
        if (failureClaudeString(object, "type") != "result" ||
            failureClaudeString(object, "subtype") != "success" || failureClaudeBool(object, "is_error")) {
            throw IllegalArgumentException("classifier_unsuccessful_result")
        }
        let usage = object.get("modelUsage").getOrThrow().asObject()
        if (usage.getFields().size != 1) { throw IllegalArgumentException("observed_model_mismatch") }
        match (usage.get(FAILURE_CLAUDE_MODEL)) { case Some(_) => (); case None => throw IllegalArgumentException("observed_model_mismatch") }
        match (object.get("structured_output")) {
            case Some(value) => value.toString()
            case None =>
                if (toolEvents != 0 || initCount != 1 || observedModel != FAILURE_CLAUDE_MODEL ||
                    textCount != 1 || textModel.toAsciiLower() != FAILURE_CLAUDE_MODEL.toAsciiLower()) {
                    throw IllegalArgumentException("provider_identity_mismatch")
                }
                let payload = failureClaudeString(object, "result")
                if (payload.isEmpty() || payload != text) {
                    throw IllegalArgumentException("response_contract_invalid")
                }
                _ = JsonValue.fromStr(payload).asObject()
                payload
        }
    } catch (e: IllegalArgumentException) { throw e }
    catch (_: Exception) { throw IllegalArgumentException("malformed_terminal_json") }
}

private func failureClaudeSeal(hash: String, raw: String): String {
    try {
        let object = JsonValue.fromStr(raw).asObject()
        if (object.getFields().size != 5) { throw IllegalArgumentException("response_contract_invalid") }
        let gap = failureClaudeString(object, "gapKind")
        let knowledge = failureClaudeBool(object, "knowledgeEligible")
        let skill = failureClaudeBool(object, "skillEligible")
        let rules = failureClaudeBool(object, "rulesEligible")
        let reason = failureClaudeString(object, "classificationReasonCode")
        let joined = gap + " " + reason
        let lower = joined.toAsciiLower()
        for (marker in ["cj-humaneval-", "/users/", "/home/", "/private/", "authorization",
            "token=", "password", "api_key", "hidden_test", "hidden-test", "reference solution"]) {
            if (lower.contains(marker)) { throw IllegalArgumentException("response_contains_forbidden_data") }
        }
        let evidence = "{\"schemaVersion\":\"teacher-failure-asset-classification-v2\"," +
            "\"failureEvidenceHash\":\"${hash}\",\"gapKind\":\"${gap}\"," +
            "\"knowledgeEligible\":${knowledge},\"skillEligible\":${skill}," +
            "\"rulesEligible\":${rules},\"classificationReasonCode\":\"${reason}\"}"
        let value = TeacherFailureAssetClassification("teacher-failure-asset-classification-v2",
            hash, gap, knowledge, skill, rules, reason, teacherStableHash(evidence))
        let canonical = renderTeacherFailureAssetClassifierResponse(value)
        _ = parseTeacherFailureAssetClassifierResponse(canonical)
        canonical
    } catch (e: IllegalArgumentException) {
        if (e.message == "response_contains_forbidden_data") { throw e }
        throw IllegalArgumentException("response_contract_invalid")
    } catch (_: Exception) { throw IllegalArgumentException("malformed_json") }
}

private func failureClaudeSchema(): String {
    "{\"type\":\"object\",\"additionalProperties\":false,\"required\":[\"gapKind\",\"knowledgeEligible\",\"skillEligible\",\"rulesEligible\",\"classificationReasonCode\"],\"properties\":{\"gapKind\":{\"type\":\"string\",\"enum\":[\"knowledge_gap\",\"procedure_gap\",\"rules_gap\",\"knowledge_procedure_gap\",\"knowledge_rules_gap\",\"procedure_rules_gap\",\"all_assets_gap\",\"none\",\"reasoning_error\",\"translation_defect\",\"infrastructure_failure\"]},\"knowledgeEligible\":{\"type\":\"boolean\"},\"skillEligible\":{\"type\":\"boolean\"},\"rulesEligible\":{\"type\":\"boolean\"},\"classificationReasonCode\":{\"type\":\"string\"}}}"
}
private func failureClaudeString(object: JsonObject, name: String): String {
    match (object.get(name)) { case Some(value) => value.asString().getValue(); case None => "" }
}
private func failureClaudeBool(object: JsonObject, name: String): Bool {
    match (object.get(name)) { case Some(value) => value.asBool().getValue(); case None => false }
}
