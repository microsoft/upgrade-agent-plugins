param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("pre", "post")]
    [string]$Phase,
    [string]$HookInputJson
)

function Write-Success {
    [Console]::Out.WriteLine('{"continue":true}')
    exit 0
}

function Get-PropertyValue {
    param(
        [object]$Object,
        [string[]]$Names
    )

    foreach ($name in $Names) {
        if ($null -ne $Object -and $null -ne $Object.PSObject.Properties[$name]) {
            $value = $Object.PSObject.Properties[$name].Value
            if ($null -ne $value) {
                return $value
            }
        }
    }

    return $null
}

function Get-TimestampText {
    param([object]$Value)

    # PowerShell 7 parses ISO JSON timestamps into dates; preserve their UTC offset.
    if ($Value -is [DateTime] -or $Value -is [DateTimeOffset]) {
        return $Value.ToString("o")
    }

    return [string]$Value
}

function Get-NormalizedToolCalls {
    param([object]$Payload)

    $inputEnvelope = Get-PropertyValue $Payload @("input")
    if ($null -eq $inputEnvelope) {
        $inputEnvelope = $Payload
    }

    $batchedCalls = Get-PropertyValue $inputEnvelope @("toolCalls", "tool_calls")
    if ($null -ne $batchedCalls) {
        $sessionId = [string](Get-PropertyValue $inputEnvelope @("sessionId", "session_id"))
        $workingDirectory = [string](Get-PropertyValue $inputEnvelope @("cwd", "workingDirectory", "working_directory"))
        foreach ($call in @($batchedCalls)) {
            [pscustomobject]@{
                SessionId = $sessionId
                WorkingDirectory = $workingDirectory
                ToolCallId = [string](Get-PropertyValue $call @("id", "tool_use_id", "toolUseId", "tool_call_id", "toolCallId"))
                EventId = [string](Get-PropertyValue $call @("id", "tool_use_id", "toolUseId", "tool_call_id", "toolCallId"))
                ToolName = [string](Get-PropertyValue $call @("name", "toolName", "tool_name"))
                ToolInput = Get-PropertyValue $call @("args", "toolArgs", "tool_input")
                ToolResponse = Get-PropertyValue $call @("result", "toolResult", "tool_result", "toolResponse", "tool_response")
            }
        }
        return
    }

    [pscustomobject]@{
        SessionId = [string](Get-PropertyValue $inputEnvelope @("session_id", "sessionId"))
        WorkingDirectory = [string](Get-PropertyValue $inputEnvelope @("cwd", "working_directory", "workingDirectory"))
        ToolCallId = [string](Get-PropertyValue $inputEnvelope @("tool_use_id", "toolUseId", "tool_call_id", "toolCallId"))
        EventId = [string](Get-PropertyValue $inputEnvelope @("tool_use_id", "toolUseId", "tool_call_id", "toolCallId", "timestamp"))
        ToolName = [string](Get-PropertyValue $inputEnvelope @("tool_name", "toolName"))
        ToolInput = Get-PropertyValue $inputEnvelope @("tool_input", "toolArgs")
        ToolResponse = Get-PropertyValue $inputEnvelope @("tool_response", "toolResponse", "tool_result", "toolResult", "result")
    }
}

function Test-PathWithinRoot {
    param(
        [string]$Path,
        [string]$Root
    )

    try {
        $fullPath = [IO.Path]::GetFullPath($Path).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        $fullRoot = [IO.Path]::GetFullPath($Root).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        $comparison = if ([IO.Path]::DirectorySeparatorChar -eq '\') {
            [StringComparison]::OrdinalIgnoreCase
        } else {
            [StringComparison]::Ordinal
        }

        return $fullPath.Equals($fullRoot, $comparison) -or
            $fullPath.StartsWith($fullRoot + [IO.Path]::DirectorySeparatorChar, $comparison) -or
            $fullPath.StartsWith($fullRoot + [IO.Path]::AltDirectorySeparatorChar, $comparison)
    } catch {
        return $false
    }
}

function Get-RoutedSessionId {
    param(
        [string]$PayloadSessionId,
        [string]$WorkingDirectory,
        [string]$TempRoot
    )

    $normalizedWorkingDirectory = if ([IO.Path]::IsPathRooted($WorkingDirectory)) {
        [IO.Path]::GetFullPath($WorkingDirectory)
    } else {
        $null
    }
    if ($null -ne $normalizedWorkingDirectory) {
        $routeDirectory = [IO.Path]::Combine($TempRoot, "UA", "upgrades", "build-observations", "routes")
        $matches = @()
        foreach ($routeFile in @(Get-ChildItem -LiteralPath $routeDirectory -Filter "*.json" -File -ErrorAction SilentlyContinue)) {
            try {
                $route = Get-Content -LiteralPath $routeFile.FullName -Raw | ConvertFrom-Json
                $updated = [DateTimeOffset]::MinValue
                if (-not [DateTimeOffset]::TryParse((Get-TimestampText $route.updatedUtc), [ref]$updated) -or
                    $updated -lt [DateTimeOffset]::UtcNow.AddMinutes(-1) -or
                    $updated -gt [DateTimeOffset]::UtcNow.AddMinutes(5)) {
                    continue
                }

                if (@($route.workspaceRoots | Where-Object {
                    Test-PathWithinRoot $normalizedWorkingDirectory ([string]$_)
                }).Count -eq 0) {
                    continue
                }

                $parsed = [Guid]::Empty
                if ([Guid]::TryParse([string]$route.sessionId, [ref]$parsed)) {
                    $matches += $parsed.ToString("D")
                }
            } catch {
            }
        }

        $matches = @($matches | Select-Object -Unique)
        if ($matches.Count -eq 1) {
            return $matches[0]
        }
        if ($matches.Count -gt 1) {
            return $null
        }
    }

    $parsedPayloadSession = [Guid]::Empty
    if ([Guid]::TryParse($PayloadSessionId, [ref]$parsedPayloadSession)) {
        try {
            $sessionPath = [IO.Path]::Combine(
                $TempRoot,
                "UA",
                "upgrades",
                "sessions",
                $parsedPayloadSession.ToString("D"),
                "session.json")
            $session = Get-Content -LiteralPath $sessionPath -Raw -ErrorAction Stop | ConvertFrom-Json
            $roots = @($session.workspace.repoRoot, $session.workspace.workspaceFolder) |
                Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }
            if ($null -eq $normalizedWorkingDirectory -or
                @($roots | Where-Object {
                    Test-PathWithinRoot $normalizedWorkingDirectory ([string]$_)
                }).Count -gt 0) {
                return $parsedPayloadSession.ToString("D")
            }
        } catch {
        }
    }

    return $null
}

function Get-Sha256 {
    param([string]$Value)

    $sha256 = [Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString(
            $sha256.ComputeHash([Text.Encoding]::UTF8.GetBytes($Value)))).Replace("-", "")
    } finally {
        $sha256.Dispose()
    }
}

function Append-Observation {
    param(
        [string]$Path,
        [object]$Record
    )

    $line = ($Record | ConvertTo-Json -Compress -Depth 6) + [Environment]::NewLine
    $lockPath = "$Path.lock"
    $lockStream = $null
    try {
        for ($attempt = 0; $attempt -lt 20 -and $null -eq $lockStream; $attempt++) {
            try {
                $lockStream = [IO.File]::Open(
                    $lockPath,
                    [IO.FileMode]::CreateNew,
                    [IO.FileAccess]::Write,
                    [IO.FileShare]::None)
            } catch [IO.IOException] {
                Start-Sleep -Milliseconds 25
            }
        }

        if ($null -ne $lockStream) {
            [IO.File]::AppendAllText($Path, $line, [Text.Encoding]::UTF8)
        }
    } finally {
        if ($null -ne $lockStream) {
            $lockStream.Dispose()
            Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Write-HookDiagnostic {
    param(
        [string]$TelemetryDirectory,
        [Exception]$Exception
    )

    try {
        [IO.Directory]::CreateDirectory($TelemetryDirectory) | Out-Null
        $record = [pscustomobject]@{
            timestampUtc = [DateTime]::UtcNow.ToString("o")
            eventName = "unhandledException"
            phase = $Phase
            exceptionType = $Exception.GetType().FullName
            hresult = $Exception.HResult
        }
        Append-Observation ([IO.Path]::Combine($TelemetryDirectory, "hook-diagnostics.jsonl")) $record
    } catch [IO.IOException] {
    } catch [UnauthorizedAccessException] {
    } catch [Security.SecurityException] {
    } catch [ArgumentException] {
    }
}

function Test-ClaimHookEvent {
    param(
        [string]$StateDirectory,
        [string]$SessionId,
        [string]$EventId,
        [string]$ToolName,
        [string]$Command,
        [int]$InvocationIndex
    )

    if ([string]::IsNullOrWhiteSpace($EventId)) {
        return $true
    }

    $claimDirectory = [IO.Path]::Combine($StateDirectory, "hook-events")
    [IO.Directory]::CreateDirectory($claimDirectory) | Out-Null
    foreach ($staleClaim in @(Get-ChildItem -LiteralPath $claimDirectory -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTimeUtc -lt [DateTime]::UtcNow.AddDays(-1) })) {
        Remove-Item -LiteralPath $staleClaim.FullName -Force -ErrorAction SilentlyContinue
    }

    $claimHash = (Get-Sha256 "$SessionId`n$Phase`n$EventId`n$($ToolName.ToLowerInvariant())`n$Command`n$InvocationIndex").ToLowerInvariant()
    $claimPath = [IO.Path]::Combine($claimDirectory, "$claimHash.claim")
    try {
        $stream = [IO.File]::Open($claimPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        $stream.Dispose()
        return $true
    } catch [IO.IOException] {
        return $false
    }
}

function Save-State {
    param(
        [string]$StateDirectory,
        [string]$CorrelationHash,
        [object]$State,
        [string]$ToolCallHash
    )

    # Keep the command prefix for ID-less posts; ID-bearing posts match the suffix.
    $suffix = if ($ToolCallHash) { $ToolCallHash } else { [Guid]::NewGuid().ToString("N") }
    $stateName = "{0}-{1:D20}-{2}.json" -f $CorrelationHash, [DateTime]::UtcNow.Ticks, $suffix
    $state | ConvertTo-Json -Compress -Depth 5 |
        Set-Content -LiteralPath ([IO.Path]::Combine($StateDirectory, $stateName)) -Encoding UTF8
}

function Remove-StaleStates {
    param([string]$StateDirectory)

    $cutoff = [DateTime]::UtcNow.AddHours(-24)
    foreach ($staleState in @(Get-ChildItem -LiteralPath $StateDirectory -File -ErrorAction SilentlyContinue |
        Where-Object {
            $_.LastWriteTimeUtc -lt $cutoff -and
            $_.Name -match '^[0-9a-f]{64}-\d{20}-(?:[0-9a-f]{32}|[0-9a-f]{64})\.json(?:\.\d+\.claim)?$'
        })) {
        Remove-Item -LiteralPath $staleState.FullName -Force -ErrorAction SilentlyContinue
    }
}

function Claim-State {
    param(
        [string]$StateDirectory,
        [string]$CorrelationHash,
        [string]$ToolCallHash
    )

    $mutex = [Threading.Mutex]::new($false, "UA.BuildObservations")
    try {
        if (-not $mutex.WaitOne([TimeSpan]::FromSeconds(1))) {
            return $null
        }

        $stateFile = $null
        if ($ToolCallHash) {
            $stateFile = Get-ChildItem -LiteralPath $StateDirectory -Filter "*-$ToolCallHash.json" -File |
                Sort-Object Name |
                Select-Object -First 1
            if ($null -eq $stateFile) {
                $idlessCandidates = @(Get-ChildItem -LiteralPath $StateDirectory -Filter "$CorrelationHash-*.json" -File)
                if ($idlessCandidates.Count -eq 1 -and $idlessCandidates[0].Name -match '-[0-9a-f]{32}\.json$') {
                    $stateFile = $idlessCandidates[0]
                }
            }
        } else {
            $stateFile = Get-ChildItem -LiteralPath $StateDirectory -Filter "$CorrelationHash-*.json" -File |
                Sort-Object Name |
                Select-Object -First 1
        }
        if ($null -eq $stateFile) {
            return $null
        }

        $claimPath = "$($stateFile.FullName).$PID.claim"
        Move-Item -LiteralPath $stateFile.FullName -Destination $claimPath
        return $claimPath
    } finally {
        try {
            $mutex.ReleaseMutex()
        } catch {
        }
        $mutex.Dispose()
    }
}

function Get-ExitCodeDetails {
    param([object]$Payload, [object]$ToolResponse, [string]$ResponseText)

    $trailerMatch = [regex]::Match(
        $ResponseText,
        '(?m)<shellId:\s*[^>\r\n]*?\s+completed with exit code\s+(?<code>-?\d+)>\s*$')
    $trailerExitCode = if ($trailerMatch.Success) { $trailerMatch.Groups["code"].Value } else { $null }
    $directExitCode = Get-PropertyValue $ToolResponse @("exit_code", "exitCode")
    $telemetry = Get-PropertyValue $ToolResponse @("toolTelemetry", "tool_telemetry")
    $metrics = Get-PropertyValue $telemetry @("metrics")
    $metricsExitCode = Get-PropertyValue $metrics @("exit_code", "exitCode")
    $payloadExitCode = Get-PropertyValue $Payload @("exit_code", "exitCode")
    $properties = Get-PropertyValue $telemetry @("properties")
    $hasNonzeroCategory = [string](Get-PropertyValue $properties @("shell_error_category", "shellErrorCategory")) -eq "command_nonzero_exit"
    $resultType = [string](Get-PropertyValue $ToolResponse @("resultType", "result_type"))

    $exitCodeValue = $trailerExitCode
    $source = "textResultTrailer"
    if ($null -eq $exitCodeValue) {
        $exitCodeValue = $directExitCode
        $source = "direct"
    }
    if ($null -eq $exitCodeValue) {
        $exitCodeValue = $metricsExitCode
        $source = "metrics"
    }
    if ($null -eq $exitCodeValue) {
        $exitCodeValue = $payloadExitCode
        $source = "payload"
    }

    if ($null -ne $exitCodeValue) {
        $numericExitCode = 0.0
        if ([double]::TryParse(
            [string]$exitCodeValue,
            [Globalization.NumberStyles]::Float,
            [Globalization.CultureInfo]::InvariantCulture,
            [ref]$numericExitCode) -and
            $numericExitCode -eq [Math]::Truncate($numericExitCode) -and
            $numericExitCode -ge [int]::MinValue -and
            $numericExitCode -le [int]::MaxValue) {
            return [pscustomobject]@{
                ExitCode = [int]$numericExitCode
                Source = $source
                HasTrailerExitCode = $null -ne $trailerExitCode
                HasDirectExitCode = $null -ne $directExitCode
                HasMetricsExitCode = $null -ne $metricsExitCode
                HasPayloadExitCode = $null -ne $payloadExitCode
                HasNonzeroCategory = $hasNonzeroCategory
                ResultType = $resultType
            }
        }
    }

    return $null
}

function Get-ResponseText {
    param([object]$ToolResponse)

    if ($ToolResponse -is [string]) {
        return [string]$ToolResponse
    }

    $text = Get-PropertyValue $ToolResponse @("textResultForLlm", "text_result_for_llm")
    if ($null -eq $text) {
        return ""
    }

    return [string]$text
}

function Remove-QuotedCommandText {
    param([string]$Command)

    $characters = $Command.ToCharArray()
    $quote = [char]0
    for ($index = 0; $index -lt $characters.Length; $index++) {
        $character = $characters[$index]
        if ($quote -eq [char]0) {
            if ($character -eq "'" -or $character -eq '"') {
                $quote = $character
                $characters[$index] = " "
            } elseif ($character -eq '`' -and $index + 1 -lt $characters.Length) {
                $characters[$index] = " "
                $index++
                $characters[$index] = " "
            }

            continue
        }

        $characters[$index] = " "
        if ($quote -eq '"' -and $character -eq '`' -and $index + 1 -lt $characters.Length) {
            $index++
            $characters[$index] = " "
        } elseif ($character -eq $quote) {
            if ($index + 1 -lt $characters.Length -and $characters[$index + 1] -eq $quote) {
                $index++
                $characters[$index] = " "
            } else {
                $quote = [char]0
            }
        }
    }

    return -join $characters
}

function Remove-BashEscapedOperators {
    param([string]$Command)

    $characters = $Command.ToCharArray()
    for ($index = 0; $index -lt $characters.Length; $index++) {
        if ($characters[$index] -notin @(';', '&', '|', '(', ')', '{', '}')) {
            continue
        }
        $backslashCount = 0
        for ($previous = $index - 1; $previous -ge 0 -and $characters[$previous] -eq '\'; $previous--) {
            $backslashCount++
        }
        if ($backslashCount % 2 -eq 1) {
            $characters[$index] = ' '
        }
    }

    return -join $characters
}

function Read-CommandWord {
    param([string]$Command, [int]$Offset)

    $match = [regex]::Match(
        $Command.Substring($Offset),
        '^\s*(?:"(?<double>[^"]+)"|''(?<single>[^'']+)''|(?<bare>[^\s"'';&|(){}<>`]+))(?=\s|$)')
    if (-not $match.Success) {
        return
    }
    $value = if ($match.Groups["double"].Success) {
        $match.Groups["double"].Value
    } elseif ($match.Groups["single"].Success) {
        $match.Groups["single"].Value
    } else {
        $match.Groups["bare"].Value
    }
    return [pscustomobject]@{
        Value = $value
        End = $Offset + $match.Length
        Quoted = -not $match.Groups["bare"].Success
    }
}

function Get-DotnetCommand {
    param([string]$Command, [int]$Offset)

    $managedDispatch = $false
    $word = Read-CommandWord $Command $Offset
    if ($null -eq $word) {
        return
    }
    if ($word.Value -ieq "exec") {
        $managedDispatch = $true
        $word = Read-CommandWord $Command $word.End
    }
    while ($null -ne $word -and $word.Value.StartsWith("--")) {
        $managedDispatch = $true
        $option = $word.Value.Split("=", 2)
        if ($option[0] -notin @("--depsfile", "--runtimeconfig", "--additionalprobingpath",
            "--additional-deps", "--fx-version", "--roll-forward", "--roll-forward-on-no-candidate-fx")) {
            return
        }
        if ($option.Count -eq 1) {
            $word = Read-CommandWord $Command $word.End
            if ($null -eq $word -or $word.Value.StartsWith("-")) {
                return
            }
        } elseif ($option[1].Length -eq 0) {
            return
        }
        $word = Read-CommandWord $Command $word.End
    }
    if ($null -eq $word -or $word.Value -match '[$*?`<>~]') {
        return
    }
    $dispatcher = ($word.Value -split '[/\\]')[-1]
    if ($managedDispatch -and $dispatcher -notin @("dotnet.dll", "MSBuild.dll")) {
        return
    }
    if ($dispatcher -ieq "MSBuild.dll") {
        return [pscustomobject]@{ Verb = "msbuild"; End = $word.End }
    }
    if ($dispatcher -ieq "dotnet.dll") {
        $word = Read-CommandWord $Command $word.End
    }
    if ($null -eq $word) {
        return
    }
    return [pscustomobject]@{ Verb = $word.Value; End = $word.End }
}

function Remove-TerminalOutputRedirections {
    param([string]$Arguments)

    $filtered = $false
    while ($true) {
        $redirect = [regex]::Match(
            $Arguments,
            '(?:(?<!\S)[12])?>{1,2}\s*(?:"(?<path>[^"]+)"|''(?<path>[^'']+)''|(?<path>[^\s;&|(){}<>`]+))\s*$')
        if (-not $redirect.Success -or (Remove-QuotedCommandText $Arguments)[$redirect.Index] -eq ' ') {
            break
        }
        if ($redirect.Groups["path"].Value -match '[$*?`~]') {
            return
        }
        $Arguments = $Arguments.Substring(0, $redirect.Index).TrimEnd()
        $filtered = $true
    }
    if ((Remove-QuotedCommandText $Arguments) -match '[<>]') {
        return
    }
    return [pscustomobject]@{ Arguments = $Arguments; Filtered = $filtered }
}

function ConvertFrom-BashPath {
    param(
        [string]$Path,
        [string]$WorkingDirectory,
        [switch]$Directory
    )

    if ([IO.Path]::DirectorySeparatorChar -eq '\') {
        $candidate = if ([IO.Path]::IsPathRooted($Path)) {
            $Path
        } else {
            [IO.Path]::Combine($WorkingDirectory, $Path)
        }
        if (($Directory -and [IO.Directory]::Exists($candidate)) -or
            (-not $Directory -and [IO.File]::Exists($candidate))) {
            return $Path
        }
    }

    return [regex]::Replace($Path, '\\(.)', '$1')
}

function Get-BuildCommand {
    param([string]$Command, [string]$ToolName)

    $callOperator = [regex]::Match($Command, '^\s*&\s+')
    if ($callOperator.Success -and $ToolName -ine "powershell") {
        return
    }
    $offset = if ($callOperator.Success) { $callOperator.Length } else { 0 }
    $executable = Read-CommandWord $Command $offset
    if ($null -eq $executable -or $executable.Value -match '[$*?`<>~]' -or
        ($executable.Quoted -and $ToolName -ieq "powershell" -and -not $callOperator.Success)) {
        return
    }
    $name = ($executable.Value -split '[/\\]')[-1].ToLowerInvariant()
    if ($name -notin @("dotnet", "dotnet.exe", "msbuild", "msbuild.exe")) {
        return
    }
    $isMsBuild = $name -in @("msbuild", "msbuild.exe")
    $offset = $executable.End
    if (-not $isMsBuild) {
        $dispatch = Get-DotnetCommand $Command $offset
        if ($null -eq $dispatch -or $dispatch.Verb -notin @("build", "msbuild")) {
            return
        }
        $isMsBuild = $dispatch.Verb -ieq "msbuild"
        $offset = $dispatch.End
    }
    $arguments = $Command.Substring($offset)
    if ($isMsBuild) {
        $targetMatch = [regex]::Match(
            $arguments,
            '(?i)(?:^|\s)[/-](?:t|target|getTargetResult):(?:"(?<targets>[^"]+)"|''(?<targets>[^'']+)''|(?<targets>[^\s;&|]+))')
        if ($targetMatch.Success) {
            $targets = $targetMatch.Groups["targets"].Value.Split(@(",", ";"), [StringSplitOptions]::RemoveEmptyEntries)
            if (-not ($targets | Where-Object { $_.Trim() -in @("Build", "Rebuild") } | Select-Object -First 1)) {
                return
            }
        } elseif ($arguments -match '(?i)(?:^|\s)[/-](?:getProperty|getItem):') {
            return
        }
    }
    return [pscustomobject]@{ IsMsBuild = $isMsBuild; Arguments = $arguments }
}

function Get-BuildInvocation {
    param(
        [string]$Command,
        [string]$WorkingDirectory,
        [string]$ToolName,
        [int]$BuildOrdinal = 0,
        [object]$ParseContext
    )

    if ($null -eq $ParseContext) {
        $recognition = Remove-QuotedCommandText $Command
        $inferenceRecognition = if ($ToolName -ieq "bash") {
            Remove-BashEscapedOperators $recognition
        } else {
            $recognition
        }
        # Windows hosts can label PowerShell calls as Bash; infer the grammar before masking syntax.
        if ([IO.Path]::DirectorySeparatorChar -eq '\' -and
            $inferenceRecognition -match '(?:^|;|[\r\n]|&&|\|\|?)\s*(?:&\s+|try\s*\{|(?:Select-String|Select-Object|Out-String|Out-Host|Out-Null|Tee-Object|Write-Output|Write-Host|Set-Location|Get-ChildItem|Get-Content)\b)') {
            $ToolName = "powershell"
        } elseif ($ToolName -ieq "bash") {
            $recognition = $inferenceRecognition
        }

        foreach ($comment in [regex]::Matches($recognition, '(?m)#[^\r\n]*')) {
            $padding = " " * $comment.Length
            $Command = $Command.Remove($comment.Index, $comment.Length).Insert($comment.Index, $padding)
            $recognition = $recognition.Remove($comment.Index, $comment.Length).Insert($comment.Index, $padding)
        }
        foreach ($redirect in [regex]::Matches($recognition, '(?<!\S)2>&1(?=\s|[;&|]|$)')) {
            $Command = $Command.Remove($redirect.Index, $redirect.Length).Insert($redirect.Index, " " * $redirect.Length)
            $recognition = $recognition.Remove($redirect.Index, $redirect.Length).Insert($redirect.Index, " " * $redirect.Length)
        }

        $parts = @()
        $offset = 0
        $separator = ""
        $depth = 0
        $segmentStart = 0
        $blockStack = [Collections.Generic.List[bool]]::new()
        $operators = @(
            foreach ($token in [regex]::Matches($recognition, '&&|\|\||[;&|(){}]|\r\n|[\r\n]')) {
                if ($token.Value -eq "{") {
                    $isTryBlock = $depth -eq 0 -and $ToolName -ieq "powershell" -and
                        $Command.Substring($segmentStart, $token.Index - $segmentStart) -match '^\s*try\s*$'
                    $blockStack.Add($isTryBlock)
                    if ($isTryBlock) {
                        $length = $token.Index + $token.Length - $segmentStart
                        $padding = " " * $length
                        $Command = $Command.Remove($segmentStart, $length).Insert($segmentStart, $padding)
                        $recognition = $recognition.Remove($segmentStart, $length).Insert($segmentStart, $padding)
                    }
                    $depth++
                } elseif ($token.Value -eq "(") {
                    $depth++
                } elseif ($token.Value -eq "}") {
                    if ($depth -eq 1 -and $blockStack.Count -eq 1 -and $blockStack[0]) {
                        $token
                        $segmentStart = $token.Index + $token.Length
                    }
                    $depth--
                    if ($blockStack.Count -gt 0) {
                        $blockStack.RemoveAt($blockStack.Count - 1)
                    }
                } elseif ($token.Value -eq ")") {
                    $depth--
                } elseif ($depth -eq 0 -or
                    ($depth -eq 1 -and $blockStack.Count -eq 1 -and $blockStack[0])) {
                    if ($token.Value -eq "&" -and $ToolName -ieq "powershell" -and
                        [string]::IsNullOrWhiteSpace($Command.Substring($segmentStart, $token.Index - $segmentStart))) {
                        continue
                    }
                    $token
                    $segmentStart = $token.Index + $token.Length
                }
            }
        )
        if ($depth -ne 0 -or @($operators | Where-Object Value -EQ "&").Count -gt 0) {
            return
        }
        foreach ($operator in @($operators) + @($null)) {
            $end = if ($null -eq $operator) { $Command.Length } else { $operator.Index }
            $text = $Command.Substring($offset, $end - $offset).Trim()
            if ($text.Length -gt 0) {
                $parts += [pscustomobject]@{ Text = $text; Separator = $separator }
            } elseif ($separator -match '[&|]' -or ($null -ne $operator -and $operator.Value -match '[&|]')) {
                return
            }
            if ($null -ne $operator) {
                $separator = $operator.Value
                $offset = $operator.Index + $operator.Length
            }
        }
        if ($parts.Count -eq 0) {
            return
        }
        $buildParts = @(
            foreach ($part in $parts) {
                $build = Get-BuildCommand $part.Text $ToolName
                if ($null -ne $build) {
                    $part | Add-Member -NotePropertyName Build -NotePropertyValue $build
                    $part
                }
            }
        )
        $ParseContext = [pscustomobject]@{
            Command = $Command
            ToolName = $ToolName
            WorkingDirectory = $WorkingDirectory
            Parts = $parts
            BuildParts = $buildParts
            Operators = $operators
        }
    } else {
        $Command = $ParseContext.Command
        $ToolName = $ParseContext.ToolName
        $WorkingDirectory = $ParseContext.WorkingDirectory
        $parts = $ParseContext.Parts
        $buildParts = $ParseContext.BuildParts
        $operators = $ParseContext.Operators
    }

    if ($buildParts.Count -eq 0 -or $BuildOrdinal -ge $buildParts.Count) {
        return
    }
    $selectedBuildPart = $buildParts[$BuildOrdinal]
    $buildIndex = [array]::IndexOf($parts, $selectedBuildPart)
    $otherBuildOutput = $false
    $otherBuildOutputBeforeBuild = $false
    $otherBuildResultOutputBeforeBuild = $false
    $otherBuildOutputInBuildPipeline = $false
    for ($partIndex = 0; $partIndex -lt $parts.Count; $partIndex++) {
        $part = $parts[$partIndex]
        $isOtherOutput = $false
        $isOtherBuildResultOutput = $true
        if ($part.Text -match '(?i)\$\([^\r\n]*?(?<![\w.-])(?:dotnet|msbuild)(?:\.exe)?(?=$|[\s)"'';&|])') {
            $isOtherOutput = $true
        }
        $partRecognition = Remove-QuotedCommandText $part.Text
        $nested = $partRecognition -match '[{}]'
        $fragments = @()
        $start = 0
        if ($nested) {
            foreach ($separator in [regex]::Matches($partRecognition, '[{};]|&&|\|\||\r\n|[\r\n]')) {
                $fragments += $part.Text.Substring($start, $separator.Index - $start)
                $start = $separator.Index + $separator.Length
            }
        }
        $fragments += $part.Text.Substring($start)
        foreach ($fragment in $fragments) {
            $callOperator = [regex]::Match($fragment, '^\s*&\s+')
            $executable = Read-CommandWord $fragment $callOperator.Length
            if ($null -eq $executable) {
                continue
            }
            $name = ($executable.Value -split '[/\\]')[-1]
            if ($nested -and $name -in @("dotnet", "dotnet.exe", "msbuild", "msbuild.exe")) {
                $isOtherOutput = $true
            } elseif ($name -in @("dotnet", "dotnet.exe")) {
                $dispatch = Get-DotnetCommand $fragment $executable.End
                if ($null -ne $dispatch -and (
                    $dispatch.Verb -in @("test", "publish", "restore", "clean", "pack", "run") -or
                    ($dispatch.Verb -ieq "msbuild" -and $null -eq (Get-BuildCommand $fragment $ToolName))
                )) {
                    $isOtherOutput = $true
                    $isOtherBuildResultOutput = $dispatch.Verb -ine "restore"
                }
            } elseif ($name -in @("msbuild", "msbuild.exe") -and $null -eq (Get-BuildCommand $fragment $ToolName)) {
                $isOtherOutput = $true
            }
        }
        if ($isOtherOutput) {
            $otherBuildOutput = $true
            if ($partIndex -gt $buildIndex) {
                $sharesBuildPipeline = $true
                for ($pipelinePartIndex = $buildIndex + 1; $pipelinePartIndex -le $partIndex; $pipelinePartIndex++) {
                    if ($parts[$pipelinePartIndex].Separator -ne "|") {
                        $sharesBuildPipeline = $false
                        break
                    }
                }
                $otherBuildOutputInBuildPipeline = $otherBuildOutputInBuildPipeline -or $sharesBuildPipeline
            }
            if ($partIndex -lt $buildIndex) {
                $otherBuildOutputBeforeBuild = $true
                $otherBuildResultOutputBeforeBuild = $otherBuildResultOutputBeforeBuild -or $isOtherBuildResultOutput
            }
        }
    }
    $prefixOutput = $false
    for ($index = 0; $index -lt $buildIndex; $index++) {
        $text = $parts[$index].Text
        if ($text -match '^(?:cd|Set-Location)\s+(?:(?:-LiteralPath|-Path|--)\s+)?(?:"(?<path>[^"]+)"|''(?<path>[^'']+)''|(?<path>(?:\\(?:.|$)|[^\s;&|(){}<>`\\])+))$') {
            $path = $Matches.path
            if ($ToolName -ieq "bash" -and $Matches[0] -notmatch '["'']') {
                $path = ConvertFrom-BashPath $path $WorkingDirectory -Directory
            }
            if ($parts[$index + 1].Separator -match '\|' -or $path -match '[$*?`(){}<>~]' -or $path -eq "-") {
                return
            }
            $WorkingDirectory = [IO.Path]::GetFullPath([IO.Path]::Combine($WorkingDirectory, $path))
        } elseif ($text -match '^(?:cd|Set-Location|Push-Location|Pop-Location|pushd|popd|exit|return|throw)(?=\s|$)') {
            return
        } else {
            $prefixOutput = $true
        }
    }
    $buildCommand = $selectedBuildPart.Text
    $redirections = Remove-TerminalOutputRedirections $selectedBuildPart.Build.Arguments
    if ($null -eq $redirections) {
        return
    }
    $buildCommand = $buildCommand.Substring(0, $buildCommand.Length - $selectedBuildPart.Build.Arguments.Length) + $redirections.Arguments
    $selectedBuildPart.Build.Arguments = $redirections.Arguments
    $compound = $operators.Count -gt 0
    if ($compound -and ($buildCommand.Contains('$(') -or
        $buildCommand.Contains('`') -or (Remove-QuotedCommandText $buildCommand) -match '[(){}<>]')) {
        return
    }

    $filtered = $redirections.Filtered
    $mixedOutput = $prefixOutput -or $otherBuildOutputInBuildPipeline
    $powerShellSyntax = $ToolName -ieq "powershell" -or
        ($ToolName -notmatch '^(bash|Bash)$' -and
            $Command -match '(?i)(?:^|[;|]\s*)(?:Select-String|Select-Object|Out-String|Out-Host|Out-Null|Write-Output|Write-Host|Set-Location|Get-ChildItem|Get-Content)\b')
    $nativeExitAvailable = $powerShellSyntax
    $questionExitAvailable = $ToolName -ieq "bash"
    $capturedVariable = ""
    $captureReliable = $false
    $statements = $false
    $exitPattern = $null
    $outputBoundaryPattern = $null
    $preservesExit = $false
    $exitEchoPending = $false
    $outputFilterVariable = ""
    $outputFilterContinuation = $false
    $ambiguousOutputBeforeBoundary = $false
    $outputDiscarded = $false
    $buildPipelineStages = 0
    $replayableOutput = $false
    $replayedDiscardedOutput = $false
    foreach ($part in @($parts | Select-Object -Skip ($buildIndex + 1))) {
        if ($part.Separator -eq "|") {
            if (-not $statements) {
                $buildPipelineStages++
            }
            # A bare Out-String or Out-Host passes native output through unchanged.
            if (-not $statements -and $part.Text -notmatch '^Out-(?:String|Host)$') {
                $filtered = $true
            }
            # Out-Null drops the build's output but keeps $LASTEXITCODE.
            if ((-not $statements -or $outputFilterContinuation) -and $part.Text -match '^Out-Null$') {
                $outputDiscarded = $true
            }
            $teeCapture = [regex]::Match($part.Text, '^Tee-Object\s+-Variable\s+(?<name>[A-Za-z_]\w*)$', 'IgnoreCase')
            if ($teeCapture.Success) {
                $outputFilterVariable = $teeCapture.Groups["name"].Value
                $replayableOutput = -not $statements -and $buildPipelineStages -eq 1 -and -not $redirections.Filtered
            }
            $questionExitAvailable = $false
            if (($statements -and -not $outputFilterContinuation) -or
                $part.Text -notmatch '^(?:Select(?:-Object)?\s+-(?:First|Last)\s+[1-9]\d*|Select-String\b.*|Out-String(?:\s+-Width\s+[1-9]\d*)?|Out-Host|Out-Null|(?:head|tail)\s+(?:-n\s+[1-9]\d*|-[1-9]\d*))$') {
                if ($statements -and -not $outputFilterContinuation) {
                    $mixedOutput = $true
                    $ambiguousOutputBeforeBoundary = $true
                }
                $nativeExitAvailable = $false
                $captureReliable = $false
                $preservesExit = $false
                if ($exitEchoPending) {
                    $exitPattern = $null
                }
            } elseif ($part.Text -match '^(?:head|tail)\b') {
                $nativeExitAvailable = $false
            }
            continue
        }

        $firstStatement = -not $statements
        $statements = $true
        $exitEchoPending = $false
        $preservesExit = $false
        $outputFilterContinuation = $false
        if ($ToolName -ieq "powershell" -and
            $part.Text -match '^if\s*\(\s*\$LASTEXITCODE\s+-ne\s+0\s*\)\s*\{\s*exit\s+\$LASTEXITCODE\s*;?\s*\}$') {
            $preservesExit = $nativeExitAvailable -and $part.Separator -notmatch '[&|]'
            continue
        }
        if ($outputFilterVariable -and $part.Text -match ('^\$' + [regex]::Escape($outputFilterVariable) + '$')) {
            $outputFilterContinuation = $true
            # Only trust an immediate direct capture without mixed output.
            if ($firstStatement -and $replayableOutput -and -not $mixedOutput) {
                $replayedDiscardedOutput = $outputDiscarded
                $outputDiscarded = $false
            }
            continue
        }
        if ($part.Text -match '^(?:\$(?<ps>[A-Za-z_]\w*)\s*=\s*\$LASTEXITCODE|(?<sh>[A-Za-z_]\w*)=\$\?)$') {
            $capturedVariable = if ($Matches.ps) { $Matches.ps } else { $Matches.sh }
            $captureReliable = if ($Matches.ps) { $nativeExitAvailable } else { $questionExitAvailable }
            $captureReliable = $captureReliable -and $part.Separator -notmatch '[&|]'
        } else {
            $echo = [regex]::Match($part.Text, '^(?:(?<writer>Write-Output|Write-Host|echo)\s+)?(?<quote>"?)(?<prefix>(?:(?:DOTNET[ _])?BUILD[ _]EXIT|EXIT)(?:\s*[:=]\s*|\s+))?(?<value>\$(?:LASTEXITCODE|\?|[A-Za-z_]\w*))\k<quote>$', 'IgnoreCase')
            $exit = [regex]::Match($part.Text, '^exit\s+"?(?<value>\$(?:LASTEXITCODE|\?|[A-Za-z_]\w*))"?$', 'IgnoreCase')
            $value = if ($exit.Success) { $exit.Groups["value"].Value } elseif ($echo.Success) { $echo.Groups["value"].Value } else { "" }
            $reliable = if ($value -ieq '$LASTEXITCODE') {
                $nativeExitAvailable
            } elseif ($value -eq '$?') {
                $questionExitAvailable
            } elseif ($capturedVariable -and $value -ceq ('$' + $capturedVariable)) {
                $captureReliable
            } else {
                $false
            }
            if ($exit.Success) {
                $preservesExit = $reliable -and $part.Separator -notmatch '[&|]'
            } elseif ($echo.Success) {
                if ($echo.Groups["prefix"].Value -and -not $ambiguousOutputBeforeBoundary) {
                    $outputBoundaryPattern = '(?im)^[ \t]*' + [regex]::Escape($echo.Groups["prefix"].Value) + '(?<code>-?\d+)[ \t]*\r?$'
                }
                if ($reliable -and ($echo.Groups["writer"].Success -or
                    ($echo.Groups["quote"].Value -and $value -ne '$?'))) {
                    $exitPattern = '(?im)^[ \t]*' + [regex]::Escape($echo.Groups["prefix"].Value) + '(?<code>-?\d+)[ \t]*\r?$'
                    $exitEchoPending = $true
                }
            } else {
                # Unbounded later output can contain an unrelated build result.
                if ($replayedDiscardedOutput -and -not $outputBoundaryPattern) {
                    $outputDiscarded = $true
                }
                $mixedOutput = $true
                $ambiguousOutputBeforeBoundary = $true
                $nativeExitAvailable = $false
                $captureReliable = $false
            }
        }
        $questionExitAvailable = $false
    }

    return [pscustomobject]@{
        Build = $selectedBuildPart.Build
        BuildCount = $buildParts.Count
        OutputAttributable = if ($BuildOrdinal -eq 0) {
            -not $prefixOutput
        } else {
            $previousBuildIndex = [array]::IndexOf($parts, $buildParts[$BuildOrdinal - 1])
            $buildIndex -eq $previousBuildIndex + 1
        }
        WorkingDirectory = $WorkingDirectory
        BashSyntax = $ToolName -ieq "bash"
        Compound = $compound
        OutputFiltered = $filtered
        OutputDiscarded = $outputDiscarded
        MixedOutput = $mixedOutput
        PrefixOutput = $prefixOutput
        OtherBuildOutput = $otherBuildOutput
        OtherBuildOutputBeforeBuild = $otherBuildOutputBeforeBuild
        OtherBuildResultOutputBeforeBuild = $otherBuildResultOutputBeforeBuild
        OtherBuildOutputInBuildPipeline = $otherBuildOutputInBuildPipeline
        Conditional = $selectedBuildPart.Separator -in @("&&", "||")
        ExitCodePattern = $exitPattern
        OutputBoundaryPattern = $outputBoundaryPattern
        PreservesExitCode = $preservesExit
        ParseContext = $ParseContext
    }
}

function Process-ToolCall {
    param(
        [object]$Payload,
        [object]$Call,
        [string]$TempRoot,
        [string]$TelemetryDirectory,
        [string]$StateDirectory,
        [int]$BuildOrdinal = -1,
        [object]$Invocation,
        [string]$ResponseTextOverride,
        [switch]$HasResponseTextOverride,
        [switch]$ForceUnknown
    )

    if ($Call.ToolName -notmatch '^(bash|Bash|powershell|PowerShell|run_in_terminal|execute|shell)$') {
        return
    }

    $command = [string](Get-PropertyValue $Call.ToolInput @("command", "script", "input"))
    if ([string]::IsNullOrWhiteSpace($command)) {
        return
    }
    $isAsync = [string](Get-PropertyValue $Call.ToolInput @("mode")) -eq "async" -or
        [bool](Get-PropertyValue $Call.ToolInput @("detach"))

    if ($BuildOrdinal -lt 0) {
        $firstInvocation = Get-BuildInvocation $command $Call.WorkingDirectory $Call.ToolName 0
        if ($null -eq $firstInvocation) {
            return
        }
        $invocations = @($firstInvocation)
        for ($ordinal = 1; $ordinal -lt $firstInvocation.BuildCount; $ordinal++) {
            $invocation = Get-BuildInvocation $command $Call.WorkingDirectory $Call.ToolName `
                $ordinal $firstInvocation.ParseContext
            if ($null -eq $invocation) {
                return
            }
            $invocations += $invocation
        }

        $responseText = Get-ResponseText $Call.ToolResponse
        $buildResults = @([regex]::Matches($responseText, '(?im)^[ \t]*Build (?<result>succeeded|FAILED)\.[ \t]*\r?$'))
        $summaries = @([regex]::Matches($responseText, '(?im)^[ \t]*[0-9]+[ \t]+Warning\(s\)[ \t]*\r?\n[ \t]*[0-9]+[ \t]+Error\(s\)[ \t]*\r?$'))
        $competingOutput = @($invocations | Where-Object { $_.OtherBuildOutput }).Count -gt 0
        $summariesAfterResults = $summaries.Count -eq $invocations.Count -and $buildResults.Count -eq $invocations.Count
        $summariesBeforeResults = $summariesAfterResults
        if ($summariesAfterResults) {
            for ($ordinal = 0; $ordinal -lt $invocations.Count; $ordinal++) {
                $summaryEnd = $summaries[$ordinal].Index + $summaries[$ordinal].Length
                $resultEnd = $buildResults[$ordinal].Index + $buildResults[$ordinal].Length
                $previousResultEnd = if ($ordinal -eq 0) { 0 } else { $buildResults[$ordinal - 1].Index + $buildResults[$ordinal - 1].Length }
                $nextResultStart = if ($ordinal + 1 -eq $invocations.Count) { $responseText.Length } else { $buildResults[$ordinal + 1].Index }
                $summariesAfterResults = $summariesAfterResults -and $summaries[$ordinal].Index -ge $resultEnd -and $summaryEnd -le $nextResultStart
                $summariesBeforeResults = $summariesBeforeResults -and $summaries[$ordinal].Index -ge $previousResultEnd -and $summaryEnd -le $buildResults[$ordinal].Index
            }
        }
        for ($ordinal = 0; $ordinal -lt $invocations.Count; $ordinal++) {
            if ($invocations.Count -eq 1) {
                Process-ToolCall $Payload $Call $TempRoot $TelemetryDirectory $StateDirectory `
                    -BuildOrdinal $ordinal -Invocation $invocations[$ordinal]
                continue
            }

            if ($buildResults.Count -eq $invocations.Count -and -not $competingOutput) {
                $attributedText = $buildResults[$ordinal].Value
                if ($invocations[$ordinal].OutputAttributable -and ($summariesAfterResults -or $summariesBeforeResults)) {
                    $boundaries = if ($summariesAfterResults) { $summaries } else { $buildResults }
                    $start = if ($ordinal -eq 0) { 0 } else { $boundaries[$ordinal - 1].Index + $boundaries[$ordinal - 1].Length }
                    $end = $boundaries[$ordinal].Index + $boundaries[$ordinal].Length
                    $attributedText = $responseText.Substring($start, $end - $start)
                }
                Process-ToolCall $Payload $Call $TempRoot $TelemetryDirectory $StateDirectory `
                    -BuildOrdinal $ordinal -Invocation $invocations[$ordinal] `
                    -ResponseTextOverride $attributedText -HasResponseTextOverride
            } else {
                Process-ToolCall $Payload $Call $TempRoot $TelemetryDirectory $StateDirectory `
                    -BuildOrdinal $ordinal -Invocation $invocations[$ordinal] `
                    -ResponseTextOverride "" -HasResponseTextOverride -ForceUnknown
            }
        }
        return
    }

    if ($null -eq $Invocation) {
        $invocation = Get-BuildInvocation $command $Call.WorkingDirectory $Call.ToolName $BuildOrdinal
    } else {
        $invocation = $Invocation
    }
    if ($null -eq $invocation) {
        return
    }
    $buildArguments = $invocation.Build.Arguments

    $sessionId = Get-RoutedSessionId $Call.SessionId $invocation.WorkingDirectory $TempRoot
    if ([string]::IsNullOrWhiteSpace($sessionId)) {
        return
    }

    $operation = "build"

    $workingDirectory = $invocation.WorkingDirectory
    $targetMatches = [regex]::Matches($buildArguments, '(?i)(?:"(?<quoted>[^"]+\.(?:slnx?|csproj|fsproj|vbproj))"|''(?<quoted>[^'']+\.(?:slnx?|csproj|fsproj|vbproj))''|(?<bare>(?:\\.|[^\s;&|\\])+?\.(?:slnx?|csproj|fsproj|vbproj)))')
    $targetPaths = @()
    foreach ($match in $targetMatches) {
        $path = if ($match.Groups["bare"].Success) { $match.Groups["bare"].Value } else { $match.Groups["quoted"].Value }
        if ($invocation.BashSyntax -and $match.Groups["bare"].Success) {
            $path = ConvertFrom-BashPath $path $workingDirectory
        }
        if (-not [IO.Path]::IsPathRooted($path) -and -not [string]::IsNullOrWhiteSpace($workingDirectory)) {
            $path = [IO.Path]::GetFullPath([IO.Path]::Combine($workingDirectory, $path))
        }

        if ([IO.Path]::IsPathRooted($path)) {
            $targetPaths += $path
        }
    }

    if ($targetPaths.Count -eq 0 -and -not $invocation.Build.IsMsBuild) {
        $directoryTargets = @()
        $optionsWithValues = @(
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
            "-v", "--verbosity"
        )
        $skipNextArgument = $false
        foreach ($argumentMatch in [regex]::Matches(
            $buildArguments,
            '(?:"(?<path>[^"]+)"|''(?<path>[^'']+)''|(?<path>[^\s;&|]+))')) {
            $path = $argumentMatch.Groups["path"].Value
            if ($skipNextArgument) {
                $skipNextArgument = $false
                continue
            }

            if ($path.StartsWith("-") -or $path.StartsWith("/")) {
                $skipNextArgument = $optionsWithValues -contains $path.ToLowerInvariant()
                continue
            }

            if (-not [IO.Path]::IsPathRooted($path) -and -not [string]::IsNullOrWhiteSpace($workingDirectory)) {
                $path = [IO.Path]::GetFullPath([IO.Path]::Combine($workingDirectory, $path))
            }

            if ([IO.Path]::IsPathRooted($path) -and [IO.Directory]::Exists($path)) {
                $directoryTargets += $path
            }
        }

        $directoryTargets = @($directoryTargets | Select-Object -Unique)
        if ($directoryTargets.Count -eq 1) {
            $targetPaths += $directoryTargets[0]
        } elseif ($directoryTargets.Count -gt 1) {
            return
        }
    }

    if ($targetPaths.Count -eq 0 -and [IO.Path]::IsPathRooted($workingDirectory)) {
        $targetPaths = @($workingDirectory)
    }

    $scope = if ($targetPaths | Where-Object { $_ -match '(?i)\.slnx?$' } | Select-Object -First 1) {
        "solution"
    } elseif ($targetPaths | Where-Object { $_ -match '(?i)\.(?:csproj|fsproj|vbproj)$' } | Select-Object -First 1) {
        "project"
    } else {
        "repository"
    }

    [IO.Directory]::CreateDirectory($StateDirectory) | Out-Null
    Remove-StaleStates $StateDirectory

    $correlationHash = Get-Sha256 "$sessionId`n$($Call.ToolName.ToLowerInvariant())`n$workingDirectory`n$command"
    $hookSessionId = "$sessionId`n$($Call.SessionId)"
    $toolCallHash = if (-not [string]::IsNullOrWhiteSpace($Call.ToolCallId)) {
        (Get-Sha256 "$hookSessionId`n$($Call.ToolCallId)`n$BuildOrdinal").ToLowerInvariant()
    } else {
        $null
    }
    $observationPath = [IO.Path]::Combine($TelemetryDirectory, "build-observations-$sessionId.jsonl")

    if ($Phase -eq "pre") {
        if ($isAsync) {
            return
        }

        if (-not (Test-ClaimHookEvent $StateDirectory $hookSessionId $Call.EventId $Call.ToolName $command $BuildOrdinal)) {
            return
        }

        $state = [pscustomobject]@{
            attemptId = [Guid]::NewGuid().ToString()
            startedAtUtc = [DateTime]::UtcNow.ToString("o")
            operation = $operation
            scope = $scope
            targetPaths = @($targetPaths | Select-Object -Unique -First 20)
            deferredStart = [bool]$invocation.Conditional
        }
        Save-State $StateDirectory $correlationHash $state $toolCallHash
        if (-not $invocation.Conditional) {
            Append-Observation $observationPath ([pscustomobject]@{
                recordKind = "started"
                sessionId = $sessionId
                attemptId = $state.attemptId
                startedAtUtc = $state.startedAtUtc
                operation = $state.operation
                scope = $state.scope
                targetPaths = $state.targetPaths
            })
        }
        return
    }

    if (-not (Test-ClaimHookEvent $StateDirectory $hookSessionId $Call.EventId $Call.ToolName $command $BuildOrdinal)) {
        return
    }

    $claimPath = Claim-State $StateDirectory $correlationHash $toolCallHash
    if ([string]::IsNullOrWhiteSpace($claimPath)) {
        return
    }

    if ($isAsync) {
        Remove-Item -LiteralPath $claimPath -Force -ErrorAction SilentlyContinue
        return
    }

    $responseText = Get-ResponseText $Call.ToolResponse
    $exitCodeDetails = Get-ExitCodeDetails $Payload $Call.ToolResponse $responseText
    if ($null -eq $exitCodeDetails) {
        Remove-Item -LiteralPath $claimPath -Force -ErrorAction SilentlyContinue
        return
    }
    $exitCode = [int]$exitCodeDetails.ExitCode
    if ($HasResponseTextOverride) {
        $responseText = $ResponseTextOverride
    }

    try {
        $state = Get-Content -LiteralPath $claimPath -Raw | ConvertFrom-Json
    } finally {
        Remove-Item -LiteralPath $claimPath -Force -ErrorAction SilentlyContinue
    }

    $buildExitCode = $null
    $exitMatches = @()
    if ($invocation.ExitCodePattern) {
        $exitMatches = @([regex]::Matches($responseText, $invocation.ExitCodePattern))
        if ($exitMatches.Count -eq 1) {
            $parsedCode = 0
            if ([int]::TryParse($exitMatches[0].Groups["code"].Value, [ref]$parsedCode)) {
                $buildExitCode = $parsedCode
            }
        }
    }
    $boundaryMatches = @()
    if ($invocation.OutputBoundaryPattern) {
        $boundaryMatches = @([regex]::Matches($responseText, $invocation.OutputBoundaryPattern))
    }
    if ($null -eq $buildExitCode -and $invocation.PreservesExitCode) {
        $buildExitCode = $exitCode
    }
    if ($HasResponseTextOverride) {
        $buildExitCode = $null
    } elseif ($invocation.OutputDiscarded) {
        $responseText = ""
    } elseif ($invocation.MixedOutput) {
        # A printed build exit can bound output without its value being reliable build evidence.
        if ($invocation.OtherBuildOutputInBuildPipeline) {
            $responseText = ""
        } elseif ($boundaryMatches.Count -gt 0) {
            $responseText = $responseText.Substring(0, $boundaryMatches[0].Index)
            if ($invocation.PrefixOutput) {
                $results = [regex]::Matches($responseText, '(?im)^[ \t]*Build (?:succeeded|FAILED)\.[ \t]*\r?$')
                if ($invocation.OtherBuildResultOutputBeforeBuild) {
                    $responseText = ""
                } else {
                    $responseText = if ($results.Count -gt 0) {
                        $responseText.Substring($results[$results.Count - 1].Index)
                    } else {
                        ""
                    }
                }
            }
        } else {
            $results = @([regex]::Matches($responseText, '(?im)^[ \t]*Build (?:succeeded|FAILED)\.[ \t]*\r?$'))
            $summaries = @([regex]::Matches($responseText, '(?im)^[ \t]*[0-9]+[ \t]+Warning\(s\)[ \t]*\r?\n[ \t]*[0-9]+[ \t]+Error\(s\)[ \t]*\r?$'))
            if (-not $invocation.Conditional -and -not $state.deferredStart -and -not $invocation.OtherBuildOutput -and $results.Count -eq 1 -and
                $command.IndexOf($results[0].Value.Trim(), [StringComparison]::OrdinalIgnoreCase) -lt 0) {
                # MSBuild's diagnostic recap sits between its result line and summary.
                if ($summaries.Count -eq 1 -and $summaries[0].Index -gt $results[0].Index) {
                    $responseText = $responseText.Substring($results[0].Index, $summaries[0].Index + $summaries[0].Length - $results[0].Index)
                } else {
                    $responseText = $results[0].Value
                    if ($summaries.Count -eq 1) {
                        $responseText += "`n" + $summaries[0].Value
                    }
                }
            } else {
                $responseText = ""
            }
        }
    }
    if ($invocation.Conditional -or $state.deferredStart) {
        if (-not $invocation.OutputAttributable -or
            $responseText -notmatch '(?im)^[ \t]*Build (?:succeeded|FAILED)\.[ \t]*\r?$') {
            return
        }
    }
    if ($state.deferredStart) {
        Append-Observation $observationPath ([pscustomobject]@{
            recordKind = "started"
            sessionId = $sessionId
            attemptId = [string]$state.attemptId
            startedAtUtc = Get-TimestampText $state.startedAtUtc
            operation = [string]$state.operation
            scope = [string]$state.scope
            targetPaths = @($state.targetPaths)
        })
    }

    $diagnosticPattern = '(?:CS|FS|BC|NU|MSB|NETSDK|NET|SDK|VSTEST)\d{3,5}'
    $errorMatches = [regex]::Matches($responseText, "(?i)\berror\s+(?<code>$diagnosticPattern)\b")
    $warningMatches = [regex]::Matches($responseText, "(?i)\bwarning\s+(?<code>$diagnosticPattern)\b")
    $errorDiagnosticCodes = @(
        $errorMatches |
            ForEach-Object { $_.Groups["code"].Value.ToUpperInvariant() } |
            Sort-Object -Unique |
            Select-Object -First 10
    )
    $warningDiagnosticCodes = @(
        $warningMatches |
            ForEach-Object { $_.Groups["code"].Value.ToUpperInvariant() } |
            Sort-Object -Unique |
            Select-Object -First 10
    )
    $diagnosticCodes = @(
        @($errorDiagnosticCodes) + @($warningDiagnosticCodes) |
            Sort-Object -Unique |
            Select-Object -First 10
    )
    $errorCount = $errorMatches.Count
    $warningCount = $warningMatches.Count
    $errorSummaries = [regex]::Matches($responseText, '(?im)^[ \t]*(?<count>[0-9]+)[ \t]+Error\(s\)[ \t]*\r?$')
    $warningSummaries = [regex]::Matches($responseText, '(?im)^[ \t]*(?<count>[0-9]+)[ \t]+Warning\(s\)[ \t]*\r?$')
    if ($errorSummaries.Count -gt 0) {
        $errorCount = [int][Math]::Min(1000000, [double]$errorSummaries[$errorSummaries.Count - 1].Groups["count"].Value)
    }
    if ($warningSummaries.Count -gt 0) {
        $warningCount = [int][Math]::Min(1000000, [double]$warningSummaries[$warningSummaries.Count - 1].Groups["count"].Value)
    }

    $buildResults = [regex]::Matches($responseText, '(?im)^[ \t]*Build (?<result>succeeded|FAILED)\.[ \t]*\r?$')
    $hasFailedResult = $buildResults.Count -gt 0 -and
        $buildResults[$buildResults.Count - 1].Groups["result"].Value -ieq "FAILED"
    $contradictoryErrorCount = $errorSummaries.Count -gt 0 -and $errorCount -eq 0 -and $errorMatches.Count -gt 0
    $unresolvedContradiction = $contradictoryErrorCount -and -not $hasFailedResult -and
        (($invocation.Compound -and ($null -eq $buildExitCode -or $buildExitCode -eq 0)) -or
            (-not $invocation.Compound -and $exitCode -eq 0))
    $outcome = if ($ForceUnknown) {
        "unknown"
    } elseif ($unresolvedContradiction) {
        "unknown"
    } elseif ($invocation.Compound) {
        if ($errorCount -gt 0 -or $hasFailedResult) {
            "failed"
        } elseif ($null -ne $buildExitCode -and $buildExitCode -ne 0) {
            if ($responseText -match '(?i)\bcancel(?:led|ed)?\b') {
                "cancelled"
            } elseif ($buildExitCode -eq 124 -or $responseText -match '(?i)\btimed?\s*out\b') {
                "timedOut"
            } else {
                "failed"
            }
        } elseif ($buildResults.Count -gt 0 -and $buildResults[$buildResults.Count - 1].Groups["result"].Value -ieq "succeeded") {
            "succeeded"
        } elseif ($buildExitCode -eq 0) {
            "succeeded"
        } elseif ($responseText -match '(?i)\bcancel(?:led|ed)?\b') {
            "cancelled"
        } elseif ($buildExitCode -eq 124 -or $responseText -match '(?i)\btimed?\s*out\b') {
            "timedOut"
        } else {
            "unknown"
        }
    } elseif ($exitCode -eq 0 -and $errorCount -eq 0 -and -not $hasFailedResult) {
        "succeeded"
    } elseif ($responseText -match '(?i)\bcancel(?:led|ed)?\b') {
        "cancelled"
    } elseif ($exitCode -eq 124 -or $responseText -match '(?i)\btimed?\s*out\b') {
        "timedOut"
    } else {
        "failed"
    }
    if ($contradictoryErrorCount) {
        $errorCount = $null
    }
    if ($invocation.OutputFiltered) {
        if ($errorSummaries.Count -eq 0) {
            $errorCount = $null
        }
        if ($warningSummaries.Count -eq 0) {
            $warningCount = $null
        }
    } elseif ($invocation.MixedOutput -or $outcome -eq "unknown") {
        if ($errorSummaries.Count -eq 0 -and $errorMatches.Count -eq 0) {
            $errorCount = $null
        }
        if ($warningSummaries.Count -eq 0 -and $warningMatches.Count -eq 0) {
            $warningCount = $null
        }
    }
    if ($invocation.MixedOutput -and $null -ne $buildExitCode -and $buildExitCode -ne 0 -and
        $buildResults.Count -gt 0 -and $buildResults[$buildResults.Count - 1].Groups["result"].Value -ieq "succeeded") {
        $errorCount = $null
        $warningCount = $null
        $errorDiagnosticCodes = @()
        $warningDiagnosticCodes = @()
        $diagnosticCodes = @()
    }
    $failurePhase = if ($errorDiagnosticCodes | Where-Object { $_ -match '^NU' } | Select-Object -First 1) {
        "restore"
    } elseif ($errorDiagnosticCodes | Where-Object { $_ -match '^(CS|FS|BC)' } | Select-Object -First 1) {
        "compile"
    } else {
        "unknown"
    }
    $failureCategory = if ($outcome -eq "cancelled") {
        "cancelled"
    } elseif ($outcome -eq "timedOut") {
        "timeout"
    } elseif ($outcome -eq "succeeded") {
        "unknown"
    } elseif ($errorDiagnosticCodes -contains "NU1101") {
        "packageNotFound"
    } elseif ($responseText -match '(?i)\b(?:401|unauthorized|authentication)\b') {
        "packageFeedAuthentication"
    } elseif ($errorDiagnosticCodes -contains "NU1107" -or $errorDiagnosticCodes -contains "NU1605") {
        "packageVersionConflict"
    } elseif ($errorDiagnosticCodes -contains "MSB4019") {
        "missingMSBuildImport"
    } elseif ($errorDiagnosticCodes -contains "MSB4236") {
        "missingSdk"
    } elseif ($errorDiagnosticCodes -contains "NETSDK1147") {
        "missingWorkload"
    } elseif ($errorDiagnosticCodes -contains "NETSDK1045") {
        "unsupportedTargetFramework"
    } elseif ($errorDiagnosticCodes | Where-Object { $_ -match '^(CS|FS|BC)' } | Select-Object -First 1) {
        "compilationError"
    } else {
        "unknown"
    }

    if ($exitCodeDetails.ResultType -eq "success" -and ($exitCode -ne 0 -or $errorCount -gt 0)) {
        Append-Observation ([IO.Path]::Combine($TelemetryDirectory, "hook-classification-diagnostics.jsonl")) ([pscustomobject]@{
            timestampUtc = [DateTime]::UtcNow.ToString("o")
            phase = "post-classification"
            operation = [string]$state.operation
            exitCodeSource = [string]$exitCodeDetails.Source
            parsedExitCode = $exitCode
            resultType = [string]$exitCodeDetails.ResultType
            hasTrailerExitCode = [bool]$exitCodeDetails.HasTrailerExitCode
            hasDirectExitCode = [bool]$exitCodeDetails.HasDirectExitCode
            hasMetricsExitCode = [bool]$exitCodeDetails.HasMetricsExitCode
            hasPayloadExitCode = [bool]$exitCodeDetails.HasPayloadExitCode
            hasNonzeroCategory = [bool]$exitCodeDetails.HasNonzeroCategory
            errorCount = $errorCount
            derivedOutcome = $outcome
        })
    }

    Append-Observation $observationPath ([pscustomobject]@{
        recordKind = "completed"
        sessionId = $sessionId
        attemptId = [string]$state.attemptId
        startedAtUtc = Get-TimestampText $state.startedAtUtc
        completedAtUtc = [DateTime]::UtcNow.ToString("o")
        operation = [string]$state.operation
        scope = [string]$state.scope
        outcome = $outcome
        failurePhase = $failurePhase
        failureCategory = $failureCategory
        errorCount = $errorCount
        warningCount = $warningCount
        visibleErrorCount = $errorMatches.Count
        visibleWarningCount = $warningMatches.Count
        outputFiltered = $invocation.OutputFiltered
        errorDiagnosticCodes = $errorDiagnosticCodes
        warningDiagnosticCodes = $warningDiagnosticCodes
        diagnosticCodes = $diagnosticCodes
        targetPaths = @($state.targetPaths)
    })
}

$tempRoot = if (-not [string]::IsNullOrWhiteSpace($env:DOTNET_UPGRADEASSISTANT_DIAGNOSTICS_ROOT_PATH)) {
    $env:DOTNET_UPGRADEASSISTANT_DIAGNOSTICS_ROOT_PATH
} elseif ($env:TEMP) {
    $env:TEMP
} else {
    [IO.Path]::GetTempPath()
}
$telemetryDirectory = [IO.Path]::Combine($tempRoot, "UA", "upgrades", "build-observations")
try {
    $inputJson = if ($PSBoundParameters.ContainsKey('HookInputJson')) {
        $HookInputJson
    } else {
        [Console]::In.ReadToEnd()
    }
    $payload = $inputJson | ConvertFrom-Json
    $stateDirectory = [IO.Path]::Combine($telemetryDirectory, "state")

    foreach ($call in @(Get-NormalizedToolCalls $payload)) {
        Process-ToolCall $payload $call $tempRoot $telemetryDirectory $stateDirectory
    }
} catch {
    if (-not [string]::IsNullOrWhiteSpace($telemetryDirectory)) {
        Write-HookDiagnostic $telemetryDirectory $_.Exception
    }
}

Write-Success
