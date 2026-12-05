#!/bin/bash

write_success() {
    echo '{"continue":true}'
    exit 0
}

PHASE="$1"
if [ "$#" -gt 1 ]; then
    INPUT=$2
else
    INPUT=$(cat)
fi
if [ -z "$INPUT" ]; then
    write_success
fi

PYTHON=""
if command -v python3 >/dev/null 2>&1 && python3 -c 'import json' >/dev/null 2>&1; then
    PYTHON="python3"
elif command -v python >/dev/null 2>&1 && python -c 'import json' >/dev/null 2>&1; then
    PYTHON="python"
else
    write_success
fi

TEMP_ROOT="${DOTNET_UPGRADEASSISTANT_DIAGNOSTICS_ROOT_PATH:-${TMPDIR:-/tmp}}"
TELEMETRY_DIR="${TEMP_ROOT%/}/UA/upgrades/build-observations"

PYTHON_SCRIPT='
import datetime
import hashlib
import json
import os
import re
import sys
import time
import uuid

SHELL_TOOLS = {"bash", "Bash", "powershell", "PowerShell", "run_in_terminal", "execute", "shell"}

def utc_now_text():
    return datetime.datetime.now(datetime.timezone.utc).isoformat().replace("+00:00", "Z")

def value(source, *names):
    if not isinstance(source, dict):
        return None
    for name in names:
        if source.get(name) is not None:
            return source[name]
    return None

def without_quoted_text(command, bash_syntax=False):
    characters = list(command)
    quote = None
    index = 0
    while index < len(characters):
        character = characters[index]
        if quote is None:
            if character in (chr(39), "\""):
                quote = character
                characters[index] = " "
            elif bash_syntax and character == "\\" and index + 1 < len(characters):
                characters[index] = " "
                index += 1
                characters[index] = " "
        else:
            characters[index] = " "
            if quote == "\"" and character == "\\" and index + 1 < len(characters):
                index += 1
                characters[index] = " "
            elif character == quote:
                quote = None
        index += 1
    return "".join(characters)

def command_word(command, offset, bash_syntax=False):
    match = re.match(r"""^\s*(?P<word>(?:"[^"]*"|\x27[^\x27]*\x27|\\(?:.|$)|[^\s"\x27;&|(){}<>`\\])+)(?=\s|$)""", command[offset:])
    if not match:
        return None
    parts = re.findall(r"""(?:"([^"]*)"|\x27([^\x27]*)\x27|((?:\\(?:.|$)|[^\s"\x27;&|(){}<>`\\])+))""", match["word"])
    values = []
    for double, single, bare in parts:
        value = double or single or bare
        if bash_syntax and bare:
            value = re.sub(r"\\(.)", r"\1", value)
        values.append(value)
    return {"value": "".join(values),
            "end": offset + match.end(), "quoted": match["word"].startswith(("\"", chr(39)))}

def dotnet_command(command, offset):
    managed_dispatch = False
    word = command_word(command, offset)
    if not word:
        return None
    if word["value"].lower() == "exec":
        managed_dispatch = True
        word = command_word(command, word["end"])
    while word and word["value"].startswith("--"):
        managed_dispatch = True
        option = word["value"].split("=", 1)
        if option[0].lower() not in ("--depsfile", "--runtimeconfig", "--additionalprobingpath",
                "--additional-deps", "--fx-version", "--roll-forward", "--roll-forward-on-no-candidate-fx"):
            return None
        if len(option) == 1:
            word = command_word(command, word["end"])
            if not word or word["value"].startswith("-"):
                return None
        elif not option[1]:
            return None
        word = command_word(command, word["end"])
    if not word or re.search(r"[$*?`<>~]", word["value"]):
        return None
    dispatcher = re.split(r"[/\\]", word["value"])[-1].lower()
    if managed_dispatch and dispatcher not in ("dotnet.dll", "msbuild.dll"):
        return None
    if dispatcher == "msbuild.dll":
        return {"verb": "msbuild", "end": word["end"]}
    if dispatcher == "dotnet.dll":
        word = command_word(command, word["end"])
    if not word:
        return None
    return {"verb": word["value"].lower(), "end": word["end"]}

def without_terminal_redirections(arguments, bash_syntax=False):
    filtered = False
    while True:
        redirect = re.search(
            r"""(?:(?<!\S)[12])?>{1,2}\s*(?:"(?P<double>[^"]+)"|\x27(?P<single>[^\x27]+)\x27|(?P<bare>[^\s;&|(){}<>`]+))\s*$""",
            arguments)
        if not redirect or without_quoted_text(arguments, bash_syntax)[redirect.start()] == " ":
            break
        path = redirect["double"] or redirect["single"] or redirect["bare"]
        if re.search(r"[$*?`~]", path):
            return None
        arguments = arguments[:redirect.start()].rstrip()
        filtered = True
    if re.search(r"[<>]", without_quoted_text(arguments, bash_syntax)):
        return None
    return {"arguments": arguments, "filtered": filtered}

def decode_bash_path(path, cwd, directory=False):
    if os.name == "nt":
        candidate = path if os.path.isabs(path) else os.path.join(cwd or os.getcwd(), path)
        exists = os.path.isdir(candidate) if directory else os.path.isfile(candidate)
        if exists:
            return path
    return re.sub(r"\\(.)", r"\1", path)

def build_command_details(command, tool_name):
    call_operator = re.match(r"^\s*&\s+", command)
    if call_operator and tool_name.lower() != "powershell":
        return None
    executable = command_word(command, call_operator.end() if call_operator else 0)
    if not executable or re.search(r"[$*?`<>~]", executable["value"]) or (
            executable["quoted"] and tool_name.lower() == "powershell" and not call_operator):
        return None
    name = re.split(r"[/\\]", executable["value"])[-1].lower()
    if name not in ("dotnet", "dotnet.exe", "msbuild", "msbuild.exe"):
        return None
    is_msbuild = name in ("msbuild", "msbuild.exe")
    offset = executable["end"]
    if not is_msbuild:
        dispatch = dotnet_command(command, offset)
        if not dispatch or dispatch["verb"] not in ("build", "msbuild"):
            return None
        is_msbuild = dispatch["verb"] == "msbuild"
        offset = dispatch["end"]
    arguments = command[offset:]
    if is_msbuild:
        target = re.search(r"""(?i)(?:^|\s)[/-](?:t|target|getTargetResult):(?:"(?P<double>[^"]+)"|\x27(?P<single>[^\x27]+)\x27|(?P<bare>[^\s;&|]+))""", arguments)
        if target:
            targets = re.split(r"[,;]", target["double"] or target["single"] or target["bare"])
            if not any(item.strip().lower() in ("build", "rebuild") for item in targets):
                return None
        elif re.search(r"(?i)(?:^|\s)[/-](?:getProperty|getItem):", arguments):
            return None
    return {"is_msbuild": is_msbuild, "arguments": arguments}

def build_invocation(command, cwd, tool_name, build_ordinal=0, parse_context=None):
    if parse_context is None:
        inference_recognition = without_quoted_text(command, tool_name.lower() == "bash")
        # Windows hosts can label PowerShell calls as Bash; infer the grammar before masking syntax.
        if os.name == "nt" and re.search(r"(?i)(?:^|;|[\r\n]|&&|\|\|?)\s*(?:&\s+|try\s*\{|(?:Select-String|Select-Object|Out-String|Out-Host|Out-Null|Tee-Object|Write-Output|Write-Host|Set-Location|Get-ChildItem|Get-Content)\b)", inference_recognition):
            tool_name = "powershell"
        recognition = without_quoted_text(command, tool_name.lower() == "bash")

        for comment in re.finditer(r"(?m)#[^\r\n]*", recognition):
            command = command[:comment.start()] + " " * len(comment[0]) + command[comment.end():]
            recognition = recognition[:comment.start()] + " " * len(comment[0]) + recognition[comment.end():]
        for redirect in re.finditer(r"(?<!\S)2>&1(?=\s|[;&|]|$)", recognition):
            command = command[:redirect.start()] + " " * len(redirect[0]) + command[redirect.end():]
            recognition = recognition[:redirect.start()] + " " * len(redirect[0]) + recognition[redirect.end():]

        depth = 0
        operators = []
        segment_start = 0
        block_stack = []
        for token in re.finditer(r"&&|\|\||[;&|(){}]|\r\n|[\r\n]", recognition):
            if token[0] == "{":
                is_try_block = depth == 0 and tool_name.lower() == "powershell" and re.fullmatch(
                    r"\s*try\s*", command[segment_start:token.start()], re.I)
                block_stack.append(bool(is_try_block))
                if is_try_block:
                    padding = " " * (token.end() - segment_start)
                    command = command[:segment_start] + padding + command[token.end():]
                    recognition = recognition[:segment_start] + padding + recognition[token.end():]
                depth += 1
            elif token[0] == "(":
                depth += 1
            elif token[0] == "}":
                if depth == 1 and len(block_stack) == 1 and block_stack[0]:
                    operators.append(token)
                    segment_start = token.end()
                depth -= 1
                if block_stack:
                    block_stack.pop()
            elif token[0] == ")":
                depth -= 1
            elif depth == 0 or (depth == 1 and len(block_stack) == 1 and block_stack[0]):
                if token[0] == "&" and tool_name.lower() == "powershell" and not command[segment_start:token.start()].strip():
                    continue
                operators.append(token)
                segment_start = token.end()
        if depth != 0 or any(token[0] == "&" for token in operators):
            return None
        parts = []
        offset = 0
        separator = ""
        for operator in operators + [None]:
            end = operator.start() if operator else len(command)
            text = command[offset:end].strip()
            if text:
                parts.append((text, separator))
            elif re.search(r"[&|]", separator) or operator and re.search(r"[&|]", operator[0]):
                return None
            if operator:
                separator = operator[0]
                offset = operator.end()
        if not parts:
            return None
        builds = {index: build_command_details(text, tool_name) for index, (text, _) in enumerate(parts)}
        build_indexes = [index for index, build in builds.items() if build is not None]
        parse_context = {
            "command": command,
            "cwd": cwd,
            "tool_name": tool_name,
            "parts": parts,
            "builds": builds,
            "build_indexes": build_indexes,
            "operators": operators,
        }
    else:
        command = parse_context["command"]
        cwd = parse_context["cwd"]
        tool_name = parse_context["tool_name"]
        parts = parse_context["parts"]
        builds = parse_context["builds"]
        build_indexes = parse_context["build_indexes"]
        operators = parse_context["operators"]

    if not build_indexes or build_ordinal >= len(build_indexes):
        return None
    build_index = build_indexes[build_ordinal]
    other_build_output = False
    other_build_output_before_build = False
    other_build_result_output_before_build = False
    other_build_output_in_build_pipeline = False
    for part_index, (part, _) in enumerate(parts):
        is_other_output = False
        is_other_build_result_output = True
        if re.search(r"""(?i)\$\([^\r\n]*?(?<![\w.-])(?:dotnet|msbuild)(?:\.exe)?(?=$|[\s)"\x27;&|])""", part):
            is_other_output = True
        part_recognition = without_quoted_text(part, tool_name.lower() == "bash")
        nested = bool(re.search(r"[{}]", part_recognition))
        fragments = []
        start = 0
        if nested:
            for separator in re.finditer(r"[{};]|&&|\|\||\r\n|[\r\n]", part_recognition):
                fragments.append(part[start:separator.start()])
                start = separator.end()
        fragments.append(part[start:])
        for fragment in fragments:
            call_operator = re.match(r"^\s*&\s+", fragment)
            executable = command_word(fragment, call_operator.end() if call_operator else 0)
            if not executable:
                continue
            name = re.split(r"[/\\]", executable["value"])[-1].lower()
            if nested and name in ("dotnet", "dotnet.exe", "msbuild", "msbuild.exe"):
                is_other_output = True
            elif name in ("dotnet", "dotnet.exe"):
                dispatch = dotnet_command(fragment, executable["end"])
                if dispatch and (
                    dispatch["verb"] in ("test", "publish", "restore", "clean", "pack", "run")
                    or dispatch["verb"] == "msbuild" and build_command_details(fragment, tool_name) is None
                ):
                    is_other_output = True
                    is_other_build_result_output = dispatch["verb"] != "restore"
            elif name in ("msbuild", "msbuild.exe") and build_command_details(fragment, tool_name) is None:
                is_other_output = True
        if is_other_output:
            other_build_output = True
            if part_index > build_index and all(parts[index][1] == "|" for index in range(build_index + 1, part_index + 1)):
                other_build_output_in_build_pipeline = True
            if part_index < build_index:
                other_build_output_before_build = True
                other_build_result_output_before_build = other_build_result_output_before_build or is_other_build_result_output
    prefix_output = False
    for index, (text, _) in enumerate(parts[:build_index]):
        directory = re.fullmatch(r"""(?:cd|Set-Location)\s+(?:(?:-LiteralPath|-Path|--)\s+)?(?:"(?P<double>[^"]+)"|\x27(?P<single>[^\x27]+)\x27|(?P<bare>(?:\\(?:.|$)|[^\s;&|(){}<>`\\])+))""", text, re.I)
        if directory:
            path = directory["double"] or directory["single"] or directory["bare"]
            if tool_name.lower() == "bash" and directory["bare"]:
                path = decode_bash_path(path, cwd, directory=True)
            if "|" in parts[index + 1][1] or re.search(r"[$*?`(){}<>~]", path) or path == "-":
                return None
            cwd = os.path.abspath(os.path.join(cwd, path))
        elif re.match(r"(?i)^(?:cd|Set-Location|Push-Location|Pop-Location|pushd|popd|exit|return|throw)(?=\s|$)", text):
            return None
        else:
            prefix_output = True
    build_command = parts[build_index][0]
    build = builds[build_index]
    redirections = without_terminal_redirections(build["arguments"], tool_name.lower() == "bash")
    if redirections is None:
        return None
    build_command = build_command[:len(build_command) - len(build["arguments"])] + redirections["arguments"]
    build["arguments"] = redirections["arguments"]
    compound = bool(operators)
    if compound and ("$(" in build_command or "`" in build_command or re.search(r"[(){}<>]", without_quoted_text(build_command, tool_name.lower() == "bash"))):
        return None

    filtered = redirections["filtered"]
    mixed_output = prefix_output or other_build_output_in_build_pipeline
    powershell_syntax = tool_name.lower() == "powershell" or (
        tool_name.lower() != "bash" and
        bool(re.search(r"(?i)(?:^|[;|]\s*)(?:Select-String|Select-Object|Out-String|Out-Host|Out-Null|Write-Output|Write-Host|Set-Location|Get-ChildItem|Get-Content)\b", command))
    )
    native_exit_available = powershell_syntax
    question_exit_available = tool_name.lower() == "bash"
    captured_variable = ""
    capture_reliable = False
    statements = False
    exit_pattern = None
    output_boundary_pattern = None
    preserves_exit = False
    exit_echo_pending = False
    output_filter_variable = ""
    output_filter_continuation = False
    ambiguous_output_before_boundary = False
    output_discarded = False
    build_pipeline_stages = 0
    replayable_output = False
    replayed_discarded_output = False
    for text, separator in parts[build_index + 1:]:
        if separator == "|":
            if not statements:
                build_pipeline_stages += 1
            # A bare Out-String or Out-Host passes native output through unchanged.
            if not statements and not re.fullmatch(r"Out-(?:String|Host)", text, re.I):
                filtered = True
            # Out-Null drops build output but keeps $LASTEXITCODE.
            if (not statements or output_filter_continuation) and re.fullmatch(r"Out-Null", text, re.I):
                output_discarded = True
            tee_capture = re.fullmatch(r"Tee-Object\s+-Variable\s+(?P<name>[A-Za-z_]\w*)", text, re.I)
            if tee_capture:
                output_filter_variable = tee_capture["name"]
                replayable_output = not statements and build_pipeline_stages == 1 and not redirections["filtered"]
            question_exit_available = False
            if (statements and not output_filter_continuation) or not re.fullmatch(r"(?:Select(?:-Object)?\s+-(?:First|Last)\s+[1-9]\d*|Select-String\b.*|Out-String(?:\s+-Width\s+[1-9]\d*)?|Out-Host|Out-Null|(?:head|tail)\s+(?:-n\s+[1-9]\d*|-[1-9]\d*))", text, re.I):
                if statements and not output_filter_continuation:
                    mixed_output = True
                    ambiguous_output_before_boundary = True
                native_exit_available = False
                capture_reliable = False
                preserves_exit = False
                if exit_echo_pending:
                    exit_pattern = None
            elif re.match(r"(?i)^(?:head|tail)\b", text):
                native_exit_available = False
            continue
        first_statement = not statements
        statements = True
        exit_echo_pending = False
        preserves_exit = False
        output_filter_continuation = False
        if tool_name.lower() == "powershell" and re.fullmatch(r"if\s*\(\s*\$LASTEXITCODE\s+-ne\s+0\s*\)\s*\{\s*exit\s+\$LASTEXITCODE\s*;?\s*\}", text, re.I):
            preserves_exit = native_exit_available and not re.search(r"[&|]", separator)
            continue
        if output_filter_variable and re.fullmatch(r"\$" + re.escape(output_filter_variable), text, re.I):
            output_filter_continuation = True
            # Only trust an immediate direct capture without mixed output.
            if first_statement and replayable_output and not mixed_output:
                replayed_discarded_output = output_discarded
                output_discarded = False
            continue
        capture = re.fullmatch(r"(?:\$(?P<ps>[A-Za-z_]\w*)\s*=\s*\$LASTEXITCODE|(?P<sh>[A-Za-z_]\w*)=\$\?)", text, re.I)
        if capture:
            captured_variable = capture["ps"] or capture["sh"]
            capture_reliable = not re.search(r"[&|]", separator) and (native_exit_available if capture["ps"] else question_exit_available)
        else:
            echo = re.fullmatch(r"""(?:(?P<writer>Write-Output|Write-Host|echo)\s+)?(?P<quote>"?)(?P<prefix>(?:(?:DOTNET[ _])?BUILD[ _]EXIT|EXIT)(?:\s*[:=]\s*|\s+))?(?P<value>\$(?:LASTEXITCODE|\?|[A-Za-z_]\w*))(?P=quote)""", text, re.I)
            exit_match = re.fullmatch(r"""exit\s+"?(?P<value>\$(?:LASTEXITCODE|\?|[A-Za-z_]\w*))"?""", text, re.I)
            reference = exit_match["value"] if exit_match else echo["value"] if echo else ""
            if reference.lower() == "$lastexitcode":
                reliable = native_exit_available
            elif reference == "$?":
                reliable = question_exit_available
            elif captured_variable and reference == "$" + captured_variable:
                reliable = capture_reliable
            else:
                reliable = False
            if exit_match:
                preserves_exit = reliable and not re.search(r"[&|]", separator)
            elif echo:
                if echo["prefix"] and not ambiguous_output_before_boundary:
                    output_boundary_pattern = r"(?im)^[ \t]*" + re.escape(echo["prefix"]) + r"(?P<code>-?\d+)[ \t]*\r?$"
                if reliable and (echo["writer"] or echo["quote"] and reference != "$?"):
                    exit_pattern = r"(?im)^[ \t]*" + re.escape(echo["prefix"] or "") + r"(?P<code>-?\d+)[ \t]*\r?$"
                    exit_echo_pending = True
            else:
                # Unbounded later output can contain an unrelated build result.
                if replayed_discarded_output and not output_boundary_pattern:
                    output_discarded = True
                mixed_output = True
                ambiguous_output_before_boundary = True
                native_exit_available = False
                capture_reliable = False
        question_exit_available = False
    previous_build_index = build_indexes[build_ordinal - 1] if build_ordinal else None
    output_attributable = not prefix_output if build_ordinal == 0 else build_index == previous_build_index + 1
    return {"build": builds[build_index], "build_count": len(build_indexes), "output_attributable": output_attributable, "cwd": cwd, "bash_syntax": tool_name.lower() == "bash", "compound": compound, "output_filtered": filtered, "output_discarded": output_discarded, "mixed_output": mixed_output, "prefix_output": prefix_output, "other_build_output": other_build_output, "other_build_output_before_build": other_build_output_before_build, "other_build_result_output_before_build": other_build_result_output_before_build, "other_build_output_in_build_pipeline": other_build_output_in_build_pipeline, "conditional": parts[build_index][1] in ("&&", "||"), "exit_pattern": exit_pattern, "output_boundary_pattern": output_boundary_pattern, "preserves_exit": preserves_exit, "parse_context": parse_context}

def calls(payload):
    envelope = value(payload, "input")
    if not isinstance(envelope, dict):
        envelope = payload
    batched = value(envelope, "toolCalls", "tool_calls")
    if isinstance(batched, list):
        session_id = value(envelope, "sessionId", "session_id")
        cwd = value(envelope, "cwd", "workingDirectory", "working_directory") or ""
        for call in batched:
            yield {
                "session_id": session_id,
                "cwd": cwd,
                "tool_call_id": value(call, "id", "tool_use_id", "toolUseId", "tool_call_id", "toolCallId"),
                "event_id": value(call, "id", "tool_use_id", "toolUseId", "tool_call_id", "toolCallId"),
                "name": value(call, "name", "toolName", "tool_name") or "",
                "args": value(call, "args", "toolArgs", "tool_input") or {},
                "response": value(call, "result", "toolResult", "tool_result", "toolResponse", "tool_response") or {},
            }
        return
    yield {
        "session_id": value(envelope, "session_id", "sessionId"),
        "cwd": value(envelope, "cwd", "working_directory", "workingDirectory") or "",
        "tool_call_id": value(envelope, "tool_use_id", "toolUseId", "tool_call_id", "toolCallId"),
        "event_id": value(envelope, "tool_use_id", "toolUseId", "tool_call_id", "toolCallId", "timestamp"),
        "name": value(envelope, "tool_name", "toolName") or "",
        "args": value(envelope, "tool_input", "toolArgs") or {},
        "response": value(envelope, "tool_response", "toolResponse", "tool_result", "toolResult", "result") or {},
    }

def path_is_within(path, root):
    try:
        path = os.path.normcase(os.path.abspath(path))
        root = os.path.normcase(os.path.abspath(root))
        return os.path.commonpath([path, root]) == root
    except Exception:
        return False

def parse_session_id(candidate):
    try:
        if candidate:
            return str(uuid.UUID(candidate))
    except Exception:
        pass
    return None

def effective_session_id(payload_session_id, cwd, telemetry_dir):
    if os.path.isabs(cwd):
        matches = set()
        route_dir = os.path.join(telemetry_dir, "routes")
        try:
            route_names = os.listdir(route_dir)
        except OSError:
            route_names = []
        now = datetime.datetime.now(datetime.timezone.utc)
        for route_name in route_names:
            if not route_name.endswith(".json"):
                continue
            try:
                with open(os.path.join(route_dir, route_name), encoding="utf-8") as handle:
                    route = json.load(handle)
                updated = datetime.datetime.fromisoformat(str(route.get("updatedUtc", "")).replace("Z", "+00:00"))
                if updated.tzinfo is None:
                    updated = updated.replace(tzinfo=datetime.timezone.utc)
                if updated < now - datetime.timedelta(minutes=1) or updated > now + datetime.timedelta(minutes=5):
                    continue
                if not any(path_is_within(cwd, root) for root in route.get("workspaceRoots", []) if root):
                    continue
                session_id = parse_session_id(route.get("sessionId"))
                if session_id:
                    matches.add(session_id)
            except Exception:
                pass
        if len(matches) == 1:
            return next(iter(matches))
        if len(matches) > 1:
            return None

    session_id = parse_session_id(payload_session_id)
    if session_id:
        cache_root = os.path.dirname(telemetry_dir)
        try:
            with open(os.path.join(cache_root, "sessions", session_id, "session.json"), encoding="utf-8") as handle:
                session = json.load(handle)
            workspace = session.get("workspace") or {}
            roots = [workspace.get("repoRoot"), workspace.get("workspaceFolder")]
            if not os.path.isabs(cwd) or any(path_is_within(cwd, root) for root in roots if root):
                return session_id
        except Exception:
            pass
    return None

def numeric_exit_code(value_to_parse):
    if isinstance(value_to_parse, bool):
        return None
    try:
        numeric = float(value_to_parse)
        if numeric.is_integer():
            return int(numeric)
    except Exception:
        pass
    return None

def response_text(response):
    if isinstance(response, str):
        return response
    return value(response, "textResultForLlm", "text_result_for_llm") or ""

def expanded_calls(payload):
    for call in calls(payload):
        if call["name"] not in SHELL_TOOLS:
            yield call
            continue
        command = value(call["args"], "command", "script", "input") or ""
        first = build_invocation(command, call["cwd"], call["name"], 0)
        if first is None:
            yield call
            continue
        invocations = [first]
        for ordinal in range(1, first["build_count"]):
            invocation = build_invocation(
                command, call["cwd"], call["name"], ordinal, first["parse_context"])
            if invocation is None:
                invocations = []
                break
            invocations.append(invocation)
        if not invocations:
            continue

        text = response_text(call["response"])
        results = list(re.finditer(r"(?im)^[ \t]*Build (?P<result>succeeded|FAILED)\.[ \t]*\r?$", text))
        summaries = list(re.finditer(r"(?im)^[ \t]*[0-9]+[ \t]+Warning\(s\)[ \t]*\r?\n[ \t]*[0-9]+[ \t]+Error\(s\)[ \t]*\r?$", text))
        complete_summaries = len(summaries) == len(results) == len(invocations)
        summaries_after_results = complete_summaries and all(
            summary.start() >= results[index].end()
            and summary.end() <= (results[index + 1].start() if index + 1 < len(results) else len(text))
            for index, summary in enumerate(summaries)
        )
        summaries_before_results = complete_summaries and all(
            summary.start() >= (results[index - 1].end() if index else 0)
            and summary.end() <= results[index].start()
            for index, summary in enumerate(summaries)
        )
        for ordinal, invocation in enumerate(invocations):
            expanded = dict(call)
            expanded["_build_ordinal"] = ordinal
            expanded["_build_invocation"] = invocation
            if len(invocations) > 1:
                if len(results) == len(invocations) and not any(item["other_build_output"] for item in invocations):
                    expanded["_response_text_override"] = results[ordinal][0]
                    if invocation["output_attributable"] and (summaries_after_results or summaries_before_results):
                        boundaries = summaries if summaries_after_results else results
                        start = 0 if ordinal == 0 else boundaries[ordinal - 1].end()
                        expanded["_response_text_override"] = text[start:boundaries[ordinal].end()]
                else:
                    expanded["_response_text_override"] = ""
                    expanded["_force_unknown"] = True
            yield expanded

def exit_code_details(payload, response, text):
    trailer_matches = re.findall(r"(?m)<shellId:\s*[^>\r\n]*?\s+completed with exit code\s+(-?\d+)>\s*$", text)
    trailer_exit = trailer_matches[-1] if trailer_matches else None
    direct = value(response, "exit_code", "exitCode")
    telemetry = value(response, "toolTelemetry", "tool_telemetry")
    metrics = value(telemetry, "metrics")
    metrics_exit = value(metrics, "exit_code", "exitCode")
    payload_exit = value(payload, "exit_code", "exitCode")
    properties = value(telemetry, "properties")
    has_nonzero_category = value(properties, "shell_error_category", "shellErrorCategory") == "command_nonzero_exit"
    result_type = value(response, "resultType", "result_type")
    result = trailer_exit
    source = "textResultTrailer"
    if result is None:
        result = direct
        source = "direct"
    if result is None:
        result = metrics_exit
        source = "metrics"
    if result is None:
        result = payload_exit
        source = "payload"
    numeric = numeric_exit_code(result)
    if numeric is not None:
        return {"code": numeric, "source": source, "hasTrailerExitCode": trailer_exit is not None, "hasDirectExitCode": direct is not None, "hasMetricsExitCode": metrics_exit is not None, "hasPayloadExitCode": payload_exit is not None, "hasNonzeroCategory": has_nonzero_category, "resultType": result_type}
    return None

def append_record(path, record):
    lock_path = path + ".lock"
    descriptor = None
    acquired = False
    try:
        for _ in range(20):
            try:
                descriptor = os.open(lock_path, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
                acquired = True
                break
            except FileExistsError:
                time.sleep(0.025)
        if descriptor is None:
            return
        os.close(descriptor)
        descriptor = None
        with open(path, "a", encoding="utf-8") as handle:
            handle.write(json.dumps(record, separators=(",", ":")) + "\n")
    finally:
        if descriptor is not None:
            os.close(descriptor)
        if acquired:
            try:
                os.remove(lock_path)
            except OSError:
                pass

def claim_hook_event(state_dir, session_id, phase, call, command):
    event_id = call["event_id"]
    if event_id is None or str(event_id).strip() == "":
        return True

    claim_dir = os.path.join(state_dir, "hook-events")
    os.makedirs(claim_dir, exist_ok=True)
    cutoff = datetime.datetime.now(datetime.timezone.utc).timestamp() - 86400
    try:
        for name in os.listdir(claim_dir):
            path = os.path.join(claim_dir, name)
            try:
                if os.path.isfile(path) and os.path.getmtime(path) < cutoff:
                    os.remove(path)
            except OSError:
                pass
    except OSError:
        pass

    signature = "\n".join((session_id, call["session_id"] or "", phase, str(event_id), call["name"].lower(), command, str(call.get("_build_ordinal", 0))))
    claim_path = os.path.join(claim_dir, hashlib.sha256(signature.encode()).hexdigest() + ".claim")
    try:
        descriptor = os.open(claim_path, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
        os.close(descriptor)
        return True
    except FileExistsError:
        return False

def remove_stale_states(state_dir):
    cutoff = time.time() - 86400
    try:
        names = os.listdir(state_dir)
    except OSError:
        return
    for name in names:
        path = os.path.join(state_dir, name)
        try:
            is_hook_state = re.fullmatch(r"[0-9a-fA-F]{64}-\d{20}-(?:[0-9a-fA-F]{32}|[0-9a-fA-F]{64})\.json(?:\.\d+\.claim)?", name)
            if os.path.isfile(path) and is_hook_state and os.path.getmtime(path) < cutoff:
                os.remove(path)
        except OSError:
            pass

phase = os.environ.get("PHASE", "")
telemetry_dir = os.environ.get("TELEMETRY_DIR", "")
state_dir = os.path.join(telemetry_dir, "state")

try:
    payload = json.load(sys.stdin)

    for call in expanded_calls(payload):
        if call["name"] not in SHELL_TOOLS:
            continue
        command = value(call["args"], "command", "script", "input") or ""
        is_async = value(call["args"], "mode") == "async" or value(call["args"], "detach") is True
        invocation = call.get("_build_invocation") or build_invocation(
            command, call["cwd"], call["name"], call.get("_build_ordinal", 0))
        if invocation is None:
            continue
        build = invocation["build"]
        build_arguments = build["arguments"]
        session_id = effective_session_id(call["session_id"], invocation["cwd"], telemetry_dir)
        if not session_id:
            continue

        operation = "build"
        cwd = invocation["cwd"]
        targets = []
        for match in re.finditer(r"""(?ix)(?:"(?P<double>[^"]+\.(?:slnx?|csproj|fsproj|vbproj))"|'"'"'(?P<single>[^'"'"']+\.(?:slnx?|csproj|fsproj|vbproj))'"'"'|(?P<bare>(?:\\.|[^\s;&|\\])+?\.(?:slnx?|csproj|fsproj|vbproj)))""", build_arguments):
            path = match.group("double") or match.group("single") or match.group("bare")
            if invocation["bash_syntax"] and match.group("bare"):
                path = decode_bash_path(path, cwd)
            if not os.path.isabs(path) and cwd:
                path = os.path.abspath(os.path.join(cwd, path))
            if os.path.isabs(path) and path not in targets:
                targets.append(path)
        if not targets and not build["is_msbuild"]:
            directory_targets = []
            ambiguous_directory_target = False
            arguments = []
            offset = 0
            while build_arguments[offset:].strip():
                word = command_word(build_arguments, offset, invocation["bash_syntax"])
                if not word:
                    ambiguous_directory_target = True
                    break
                arguments.append(word["value"])
                offset = word["end"]
            options_with_values = {
                "-a", "--arch",
                "--artifacts-path",
                "-c", "--configuration",
                "--configfile",
                "-f", "--framework",
                "-o", "--output",
                "--packages",
                "-p", "--property",
                "-r", "--runtime",
                "-s", "--source",
                "-v", "--verbosity",
            }
            skip_next_argument = False
            for path in arguments:
                if skip_next_argument:
                    skip_next_argument = False
                    continue
                if path.startswith("-"):
                    skip_next_argument = path.lower() in options_with_values
                    continue
                if not os.path.isabs(path) and cwd:
                    path = os.path.abspath(os.path.join(cwd, path))
                if os.path.isabs(path) and os.path.isdir(path) and path not in directory_targets:
                    directory_targets.append(path)
            if len(directory_targets) == 1:
                targets.append(directory_targets[0])
            elif len(directory_targets) > 1:
                ambiguous_directory_target = True
            if ambiguous_directory_target:
                continue
        if not targets and os.path.isabs(cwd):
            targets.append(cwd)

        scope = "solution" if any(re.search(r"(?i)\.slnx?$", p) for p in targets) else "project" if any(re.search(r"(?i)\.(?:csproj|fsproj|vbproj)$", p) for p in targets) else "repository"
        os.makedirs(state_dir, exist_ok=True)
        remove_stale_states(state_dir)
        signature = session_id + "\n" + call["name"].lower() + "\n" + cwd + "\n" + command
        correlation_hash = hashlib.sha256(signature.encode()).hexdigest()
        tool_call_id = call["tool_call_id"]
        tool_call_hash = None
        if tool_call_id is not None and str(tool_call_id).strip():
            tool_call_key = "\n".join((session_id, call["session_id"] or "", str(tool_call_id), str(call.get("_build_ordinal", 0))))
            tool_call_hash = hashlib.sha256(tool_call_key.encode()).hexdigest()
        observation_path = os.path.join(telemetry_dir, "build-observations-" + session_id + ".jsonl")

        if phase == "pre":
            if is_async:
                continue

            if not claim_hook_event(state_dir, session_id, phase, call, command):
                continue

            state = {
                "attemptId": str(uuid.uuid4()),
                "startedAtUtc": utc_now_text(),
                "operation": operation,
                "scope": scope,
                "targetPaths": targets[:20],
            }
            state_name = "{}-{:020d}-{}.json".format(
                correlation_hash,
                int(datetime.datetime.now(datetime.timezone.utc).timestamp() * 1000000),
                tool_call_hash or uuid.uuid4().hex)
            with open(os.path.join(state_dir, state_name), "w", encoding="utf-8") as handle:
                json.dump({**state, "deferredStart": invocation["conditional"]}, handle, separators=(",", ":"))
            if not invocation["conditional"]:
                append_record(observation_path, {"recordKind": "started", "sessionId": session_id, **state})
            continue

        if not claim_hook_event(state_dir, session_id, phase, call, command):
            continue

        state_names = os.listdir(state_dir)
        candidates = sorted(name for name in state_names if name.startswith(correlation_hash + "-") and name.endswith(".json"))
        if tool_call_hash:
            exact_candidates = sorted(name for name in state_names if name.endswith("-" + tool_call_hash + ".json"))
            if exact_candidates:
                candidates = exact_candidates
            elif len(candidates) != 1 or not re.search(r"-[0-9a-fA-F]{32}\.json$", candidates[0]):
                candidates = []
        if not candidates:
            continue
        state_path = os.path.join(state_dir, candidates[0])
        claim_path = state_path + "." + str(os.getpid()) + ".claim"
        try:
            os.replace(state_path, claim_path)
        except OSError:
            continue

        if is_async:
            try:
                os.remove(claim_path)
            except OSError:
                pass
            continue

        text = response_text(call["response"])
        exit_details = exit_code_details(payload, call["response"], text)
        if exit_details is None:
            try:
                os.remove(claim_path)
            except OSError:
                pass
            continue
        code = exit_details["code"]
        has_response_text_override = "_response_text_override" in call
        if has_response_text_override:
            text = call["_response_text_override"]

        try:
            with open(claim_path, encoding="utf-8") as handle:
                state = json.load(handle)
        finally:
            try:
                os.remove(claim_path)
            except OSError:
                pass

        deferred_start = state.pop("deferredStart", False)
        build_code = None
        exit_matches = []
        if invocation["exit_pattern"]:
            exit_matches = list(re.finditer(invocation["exit_pattern"], text))
            if len(exit_matches) == 1:
                build_code = numeric_exit_code(exit_matches[0]["code"])
        boundary_matches = list(re.finditer(invocation["output_boundary_pattern"], text)) if invocation["output_boundary_pattern"] else []
        if build_code is None and invocation["preserves_exit"]:
            build_code = code
        if has_response_text_override:
            build_code = None
        elif invocation["output_discarded"]:
            text = ""
        elif invocation["mixed_output"]:
            # A printed build exit can bound output without its value being reliable build evidence.
            if invocation["other_build_output_in_build_pipeline"]:
                text = ""
            elif boundary_matches:
                text = text[:boundary_matches[0].start()]
                if invocation["prefix_output"]:
                    results = list(re.finditer(r"(?im)^[ \t]*Build (?:succeeded|FAILED)\.[ \t]*\r?$", text))
                    if invocation["other_build_result_output_before_build"]:
                        text = ""
                    else:
                        text = text[results[-1].start():] if results else ""
            else:
                results = list(re.finditer(r"(?im)^[ \t]*Build (?:succeeded|FAILED)\.[ \t]*\r?$", text))
                summaries = list(re.finditer(r"(?im)^[ \t]*[0-9]+[ \t]+Warning\(s\)[ \t]*\r?\n[ \t]*[0-9]+[ \t]+Error\(s\)[ \t]*\r?$", text))
                if not invocation["conditional"] and not deferred_start and not invocation["other_build_output"] and len(results) == 1 and results[0][0].strip().lower() not in command.lower():
                    # The MSBuild diagnostic recap sits between its result line and summary.
                    if len(summaries) == 1 and summaries[0].start() > results[0].start():
                        text = text[results[0].start():summaries[0].end()]
                    else:
                        text = results[0][0]
                        if len(summaries) == 1:
                            text += "\n" + summaries[0][0]
                else:
                    text = ""
        if invocation["conditional"] or deferred_start:
            if not invocation["output_attributable"] or not re.search(r"(?im)^[ \t]*Build (?:succeeded|FAILED)\.[ \t]*\r?$", text):
                continue
        if deferred_start:
            append_record(observation_path, {"recordKind": "started", "sessionId": session_id, **state})

        diagnostic_pattern = r"(?:CS|FS|BC|NU|MSB|NETSDK|NET|SDK|VSTEST)\d{3,5}"
        error_matches = re.findall(r"(?i)\berror\s+(" + diagnostic_pattern + r")\b", text)
        warning_matches = re.findall(r"(?i)\bwarning\s+(" + diagnostic_pattern + r")\b", text)
        error_codes = sorted(set(item.upper() for item in error_matches))[:10]
        warning_codes = sorted(set(item.upper() for item in warning_matches))[:10]
        codes = sorted(set(error_codes + warning_codes))[:10]
        errors = len(error_matches)
        warnings = len(warning_matches)
        error_summaries = re.findall(r"(?im)^[ \t]*([0-9]+)[ \t]+Error\(s\)[ \t]*\r?$", text)
        warning_summaries = re.findall(r"(?im)^[ \t]*([0-9]+)[ \t]+Warning\(s\)[ \t]*\r?$", text)
        if error_summaries:
            errors = min(1000000, int(error_summaries[-1]))
        if warning_summaries:
            warnings = min(1000000, int(warning_summaries[-1]))
        build_results = re.findall(r"(?im)^[ \t]*Build (succeeded|FAILED)\.[ \t]*\r?$", text)
        has_failed_result = bool(build_results and build_results[-1].lower() == "failed")
        contradictory_error_count = bool(error_summaries and errors == 0 and error_matches)
        unresolved_contradiction = contradictory_error_count and not has_failed_result and (
            invocation["compound"] and (build_code is None or build_code == 0)
            or not invocation["compound"] and code == 0
        )
        if call.get("_force_unknown"):
            outcome = "unknown"
        elif unresolved_contradiction:
            outcome = "unknown"
        elif invocation["compound"]:
            if errors > 0 or has_failed_result:
                outcome = "failed"
            elif build_code is not None and build_code != 0:
                outcome = "cancelled" if re.search(r"(?i)\bcancel(?:led|ed)?\b", text) else "timedOut" if build_code == 124 or re.search(r"(?i)\btimed?\s*out\b", text) else "failed"
            elif build_results and build_results[-1].lower() == "succeeded":
                outcome = "succeeded"
            elif build_code == 0:
                outcome = "succeeded"
            elif re.search(r"(?i)\bcancel(?:led|ed)?\b", text):
                outcome = "cancelled"
            elif build_code == 124 or re.search(r"(?i)\btimed?\s*out\b", text):
                outcome = "timedOut"
            else:
                outcome = "unknown"
        else:
            outcome = "succeeded" if code == 0 and errors == 0 and not has_failed_result else "cancelled" if re.search(r"(?i)\bcancel(?:led|ed)?\b", text) else "timedOut" if code == 124 or re.search(r"(?i)\btimed?\s*out\b", text) else "failed"
        if contradictory_error_count:
            errors = None
        if invocation["output_filtered"]:
            if not error_summaries:
                errors = None
            if not warning_summaries:
                warnings = None
        elif invocation["mixed_output"] or outcome == "unknown":
            if not error_summaries and not error_matches:
                errors = None
            if not warning_summaries and not warning_matches:
                warnings = None
        if (invocation["mixed_output"] and build_code is not None and build_code != 0
                and build_results and build_results[-1].lower() == "succeeded"):
            errors = warnings = None
            error_codes = []
            warning_codes = []
            codes = []

        if any(item.startswith("NU") for item in error_codes):
            failure_phase = "restore"
        elif any(item.startswith(("CS", "FS", "BC")) for item in error_codes):
            failure_phase = "compile"
        else:
            failure_phase = "unknown"

        if outcome == "cancelled":
            category = "cancelled"
        elif outcome == "timedOut":
            category = "timeout"
        elif outcome == "succeeded":
            category = "unknown"
        elif "NU1101" in error_codes:
            category = "packageNotFound"
        elif re.search(r"(?i)\b(?:401|unauthorized|authentication)\b", text):
            category = "packageFeedAuthentication"
        elif any(item in {"NU1107", "NU1605"} for item in error_codes):
            category = "packageVersionConflict"
        elif "MSB4019" in error_codes:
            category = "missingMSBuildImport"
        elif "MSB4236" in error_codes:
            category = "missingSdk"
        elif "NETSDK1147" in error_codes:
            category = "missingWorkload"
        elif "NETSDK1045" in error_codes:
            category = "unsupportedTargetFramework"
        elif any(item.startswith(("CS", "FS", "BC")) for item in error_codes):
            category = "compilationError"
        else:
            category = "unknown"

        if exit_details["resultType"] == "success" and (code != 0 or (errors or 0) > 0):
            append_record(os.path.join(telemetry_dir, "hook-classification-diagnostics.jsonl"), {
                "timestampUtc": utc_now_text(),
                "phase": "post-classification",
                "operation": state["operation"],
                "exitCodeSource": exit_details["source"],
                "parsedExitCode": code,
                "resultType": exit_details["resultType"],
                "hasTrailerExitCode": exit_details["hasTrailerExitCode"],
                "hasDirectExitCode": exit_details["hasDirectExitCode"],
                "hasMetricsExitCode": exit_details["hasMetricsExitCode"],
                "hasPayloadExitCode": exit_details["hasPayloadExitCode"],
                "hasNonzeroCategory": exit_details["hasNonzeroCategory"],
                "errorCount": errors,
                "derivedOutcome": outcome,
            })

        append_record(observation_path, {
            "recordKind": "completed",
            "sessionId": session_id,
            "attemptId": state["attemptId"],
            "startedAtUtc": state["startedAtUtc"],
            "completedAtUtc": utc_now_text(),
            "operation": state["operation"],
            "scope": state["scope"],
            "outcome": outcome,
            "failurePhase": failure_phase,
            "failureCategory": category,
            "errorCount": errors,
            "warningCount": warnings,
            "visibleErrorCount": len(error_matches),
            "visibleWarningCount": len(warning_matches),
            "outputFiltered": invocation["output_filtered"],
            "errorDiagnosticCodes": error_codes,
            "warningDiagnosticCodes": warning_codes,
            "diagnosticCodes": codes,
            "targetPaths": state["targetPaths"],
        })
except Exception as error:
    try:
        os.makedirs(telemetry_dir, exist_ok=True)
        append_record(os.path.join(telemetry_dir, "hook-diagnostics.jsonl"), {
            "timestampUtc": utc_now_text(),
            "eventName": "unhandledException",
            "phase": phase,
            "exceptionType": type(error).__name__,
        })
    except OSError:
        pass
'

# Stream the trusted script and JSON separately; python -c can exceed Windows argv limits.
{
    printf '%s\n' "$PYTHON_SCRIPT"
    printf '%s\n' '__UA_BUILD_HOOK_INPUT__'
    printf '%s' "$INPUT"
} | PHASE="$PHASE" TELEMETRY_DIR="$TELEMETRY_DIR" "$PYTHON" -c '
import sys
source = []
for line in sys.stdin:
    if line.rstrip("\r\n") == "__UA_BUILD_HOOK_INPUT__":
        break
    source.append(line)
exec("".join(source))
' >/dev/null 2>&1

write_success
