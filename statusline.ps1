# Claude Code Status Line — PowerShell reusable
# 12 distinct colors, all italic, 4-line layout
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$_ESC = [char]27
$_RST = "$_ESC[0m"

# 12 unique colors — icon: plain, text: italic ;3m
$_MDL  = "$_ESC[96m"; $_MDLt  = "$_ESC[96;3m"   # 🤖 Bright Cyan
$_DIR  = "$_ESC[97m"; $_DIRt  = "$_ESC[97;3m"   # 📁 Bright White
$_GIT  = "$_ESC[92m"; $_GITt  = "$_ESC[92;3m"   # 🌿 Bright Green
$_GST  = "$_ESC[33m"; $_GSTt  = "$_ESC[33;3m"   #    staged
$_GMO  = "$_ESC[31m"; $_GMOt  = "$_ESC[31;3m"   #    modified
$_SKL  = "$_ESC[95m"; $_SKLt  = "$_ESC[95;3m"   # ⚙  Bright Magenta
$_HOK  = "$_ESC[94m"; $_HOKt  = "$_ESC[94;3m"   # 🪝 Bright Blue
$_CST  = "$_ESC[93m"; $_CSTt  = "$_ESC[93;3m"   # 💰 Bright Yellow
$_ELP  = "$_ESC[91m"; $_ELPt  = "$_ESC[91;3m"   # ⏳ Bright Red
$_TIM  = "$_ESC[90m"; $_TIMt  = "$_ESC[90;3m"   # 🕐 Gray
$_TKI  = "$_ESC[36m"; $_TKIt  = "$_ESC[36;3m"   # 📥 Cyan
$_TKO  = "$_ESC[35m"; $_TKOt  = "$_ESC[35;3m"   # 📤 Magenta
$_CAH  = "$_ESC[32m"; $_CAHt  = "$_ESC[32;3m"   # 💾 Green
$_CTX  = "$_ESC[37m"; $_CTXt  = "$_ESC[37;3m"   # 📊 White

# Icons as literal strings (avoid [char] conversion issues)
$_IC_MDL = [char]::ConvertFromUtf32(0x1F916)
$_IC_DIR = [char]::ConvertFromUtf32(0x1F4C1)
$_IC_GIT = [char]::ConvertFromUtf32(0x1F33F)
$_IC_SKL = [char]0x2699
$_IC_HOK = [char]::ConvertFromUtf32(0x1FA9D)
$_IC_CST = [char]::ConvertFromUtf32(0x1F4B0)
$_IC_ELP = [char]0x23F3
$_IC_TIM = [char]::ConvertFromUtf32(0x1F550)
$_IC_TKI = [char]::ConvertFromUtf32(0x1F4E5)
$_IC_TKO = [char]::ConvertFromUtf32(0x1F4E4)
$_IC_CAH = [char]::ConvertFromUtf32(0x1F4BE)
$_IC_CTX = [char]::ConvertFromUtf32(0x1F4CA)
$_BAR_F = [string][char]0x2588
$_BAR_E = [string][char]0x2591
# Live progress bar chars (▰▱) + spinner + state file
$_PRG_F  = [string][char]0x25B0
$_PRG_E  = [string][char]0x25B1
$_SPIN   = @('⠋','⠙','⠹','⠸','⠼','⠴','⠦','⠧','⠇','⠏')
$_STATEF = "$env:USERPROFILE\.claude\.progress-state.json"

# Helpers
function _FmtTok($n) {
    if (-not $n -or $n -le 0) { return "0" }
    if ($n -ge 1000000) { $m = $n / 1000000; $s = "{0:N1}m" -f $m; return $s -replace '\.0m','m' }
    if ($n -ge 1000)    { $k = $n / 1000;    $s = "{0:N1}k" -f $k; return $s -replace '\.0k','k' }
    return [string][math]::Floor($n)
}
function _FmtCtxSz($n) {
    if (-not $n -or $n -le 0) { return "" }
    if ($n -ge 1000000) { $m = $n / 1000000; $s = "{0:N1}m" -f $m; return $s -replace '\.0m','m' }
    $k = $n / 1000; $s = "{0:N1}k" -f $k; return $s -replace '\.0k','k'
}
function _FmtDur($ms) {
    if (-not $ms -or $ms -le 0) { return "" }
    $s = $ms / 1000
    if ($s -ge 3600) { return ("{0:N1}h" -f ($s / 3600)) }
    if ($s -ge 60)   { return "$([math]::Floor($s/60))m" }
    return "$([math]::Floor($s))s"
}
function _FmtCost($v) {
    if (-not $v -or $v -lt 0.001) { return "" }
    return ("`${0:N2}" -f $v)
}
function _Bar($pct, [int]$w=10) {
    $p = [math]::Max(0, [math]::Min(100, [int]$pct))
    $f = [math]::Max(0, [math]::Min($w, [math]::Round($p / 100 * $w)))
    return ($_BAR_F * $f) + ($_BAR_E * ($w - $f))
}
function _BarCol($pct) {
    if ($pct -ge 90) { return "$_ESC[31;3m" }
    if ($pct -ge 70) { return "$_ESC[33;3m" }
    return "$_ESC[32;3m"
}

# ── Live streaming indicator ──
# progress-hook.py writes a per-session phase to $_STATEF; read it here.
function _ReadProgress($sid) {
    try {
        if ((Test-Path $_STATEF) -and $sid) {
            $st = Get-Content $_STATEF -Raw -Encoding UTF8 | ConvertFrom-Json
            $e = $st.$sid
            if ($e -and $e.phase) { return $e }
        }
    } catch {}
    return $null
}
function _ProgressLine($sid, [int]$w=14) {
    $e = _ReadProgress $sid
    $phase = if ($e) { $e.phase } else { $null }
    if ($phase -eq "streaming") {
        $b = [int]$e.batches
        $f = [math]::Max(0, [math]::Min($w, $b))
        $bar = ($_PRG_F * $f) + ($_PRG_E * ($w - $f))
        return "$_ESC[96m📡 Streaming$_RST $_ESC[36m$bar$_RST $_ESC[90m$b blk$_RST"
    }
    if ($phase -eq "thinking") {
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $elapsed = $now - [int64][double]$e.submit_ts
        $spin = $_SPIN[[int]$elapsed % $_SPIN.Count]
        $bar = $_PRG_E * $w
        return "$_ESC[94m💭 $spin Thinking$_RST $_ESC[34m$bar$_RST"
    }
    $bar = $_PRG_E * $w
    return "$_ESC[90m✅ Ready$_RST $_ESC[90m$bar$_RST"
}

# ── Git (5s cache) ──
function _Git {
    $cf = "$env:USERPROFILE\.claude\git-cache.txt"
    if (Test-Path $cf) {
        $age = (Get-Date) - (Get-Item $cf).LastWriteTime
        if ($age.TotalSeconds -lt 5) {
            $c = Get-Content $cf -Raw
            if ($c) { $p = $c.Trim().Split('|'); if ($p.Count -eq 3) { return @{B=$p[0];S=$p[1];M=$p[2]} } }
        }
    }
    $b="";$s="";$m=""
    try {
        $null = git rev-parse --git-dir 2>$null
        if ($LASTEXITCODE -eq 0) {
            $b = (git branch --show-current 2>$null).Trim()
            if (-not $b) { $b = (git rev-parse --short HEAD 2>$null).Trim() }
            $s = [string]((git diff --cached --numstat 2>$null | Where-Object { $_ }).Count)
            $m = [string]((git diff --numstat 2>$null | Where-Object { $_ }).Count)
        }
    } catch {}
    try {
        $d = Split-Path $cf -Parent
        if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
        "$b|$s|$m" | Out-File -FilePath $cf -Encoding utf8 -Force
    } catch {}
    return @{B=$b;S=$s;M=$m}
}

# ── Skills & Hooks counts ──
function _SkillsCount {
    $sk = @{}
    $paths = @("$env:USERPROFILE\.claude\skills", "$env:USERPROFILE\.claude\skills-custom")
    foreach ($p in $paths) {
        if (Test-Path $p) {
            $items = Get-ChildItem -Path $p -Name
            foreach ($it in $items) { $sk[$it -replace '@$',''] = $true }
        }
    }
    return $sk.Count
}
function _HooksCount {
    try {
        $sf = "$env:USERPROFILE\.claude\settings.json"
        if (Test-Path $sf) {
            $st = Get-Content $sf -Raw | ConvertFrom-Json
            $h = $st.hooks
            if ($h) {
                $c = 0
                foreach ($prop in $h.PSObject.Properties) {
                    if ($prop.Value -is [array]) { $c += $prop.Value.Count }
                }
                return $c
            }
        }
    } catch {}
    return 0
}

# ═══════════ READ STDIN ═══════════
$raw = $null
try {
    $ms = New-Object System.IO.MemoryStream
    $buf = New-Object byte[] 4096
    $ins = [Console]::OpenStandardInput()
    while (($rd = $ins.Read($buf, 0, $buf.Length)) -gt 0) { $ms.Write($buf, 0, $rd) }
    $raw = [System.Text.Encoding]::UTF8.GetString($ms.ToArray())
    $ms.Dispose()
} catch { $raw = [Console]::In.ReadToEnd() }

try { $data = $raw | ConvertFrom-Json } catch {
    try { $data = ($raw -replace '(?<=current_dir":\s*"[^"]*?)\\','\\') | ConvertFrom-Json } catch { $data = $null }
}

# ── Fields ──
$mdl   = if ($data.model.display_name) { $data.model.display_name } else { "" }
$csz   = $data.context_window.context_window_size
$dir   = if ($data.workspace.current_dir) { $data.workspace.current_dir }
         elseif ($data.workspace.cwd)      { $data.workspace.cwd }
         elseif ($data.cwd)                { $data.cwd }
         else { "" }
$cv    = if ($data.cost.total_cost_usd)       { [double]$data.cost.total_cost_usd } else { 0 }
$dms   = if ($data.cost.total_duration_ms)     { [int64]$data.cost.total_duration_ms } else { 0 }
$cp    = if ($data.context_window.used_percentage) { [int][double]$data.context_window.used_percentage } else { 0 }
$sid   = if ($data.session_id) { $data.session_id } else { "" }
$ti    = if ($data.context_window.total_input_tokens)  { [int64]$data.context_window.total_input_tokens } else { 0 }
$to    = if ($data.context_window.total_output_tokens) { [int64]$data.context_window.total_output_tokens } else { 0 }

$usg = $data.context_window.current_usage
$cc = if ($usg.cache_creation_input_tokens) { [int64]$usg.cache_creation_input_tokens } else { 0 }
$cr = if ($usg.cache_read_input_tokens)     { [int64]$usg.cache_read_input_tokens }     else { 0 }
$iu = if ($usg.input_tokens)                { [int64]$usg.input_tokens }                else { 0 }
$dn = $iu + $cc + $cr
$cpc = if ($dn -gt 0 -and $cr -gt 0) { [math]::Floor($cr / $dn * 100) } else { 0 }

$now = Get-Date -Format "HH:mm"
$git = _Git
$skc = _SkillsCount
$hkc = _HooksCount

# ── Path ──
if ($dir) {
    $homeDir = $env:USERPROFILE -replace '\\','/'
    $df = $dir -replace '\\','/'
    if ($df.StartsWith($homeDir, [StringComparison]::OrdinalIgnoreCase)) {
        $df = '~' + $df.Substring($homeDir.Length)
    }
    if ($df -match '^/([a-zA-Z])/(.*)') { $df = $matches[1].ToUpper() + ':/' + $matches[2] }
} else { $df = '.' }

# ═══════════ BUILD OUTPUT ═══════════
$out = ""

# Line 1: Model · Path · Git
if ($mdl) {
    $sz = if ($csz) { "[$(_FmtCtxSz $csz)]" } else { "" }
    $out += "$_MDL$_IC_MDL $_MDLt Model $_MDLt${mdl}${sz}$_RST  "
}
$out += "$_DIR$_IC_DIR $_DIRt${df}$_RST"
if ($git.B) {
    $out += "  $_GIT$_IC_GIT $_GITt Git $_GITt$($git.B)$_RST"
    try { if ([int]$git.S -gt 0) { $out += " $_GST+$($git.S)$_RST" } } catch {}
    try { if ([int]$git.M -gt 0) { $out += " $_GMO~$($git.M)$_RST" } } catch {}
}
$out += "`n"

# Line 2: Skills · Hooks · Cost · Duration · Time
$out += "$_SKL$_IC_SKL $_SKLt Skills $_SKLt${skc}$_RST"
$out += "  $_HOK$_IC_HOK $_HOKt Hooks $_HOKt${hkc}$_RST"
$cs = _FmtCost $cv; if ($cs) { $out += "  $_CST$_IC_CST $_CSTt Cost $_CSTt${cs}$_RST" }
$ds = _FmtDur $dms; if ($ds) { $out += "  $_ELP$_IC_ELP $_ELPt Elap $_ELPt${ds}$_RST" }
$out += "  $_TIM$_IC_TIM $_TIMt Time $_TIMt${now}$_RST"
$out += "`n"

# Line 3: TokIn · TokOut · Cache
$out += "$_TKI$_IC_TKI $_TKIt TokIn $_TKIt$(_FmtTok $ti)t$_RST"
$out += "  $_TKO$_IC_TKO $_TKOt TokOut $_TKOt${to}$_RST"
$out += "  $_CAH$_IC_CAH $_CAHt Cache $_CAHt${cpc}%$_RST"
$out += "`n"

# Line 4: ctx bar
$bf = [math]::Max(0, [math]::Min(10, [math]::Round($cp / 100 * 10)))
$bar = ($_BAR_F * $bf) + ($_BAR_E * (10 - $bf))
$bcol = if ($cp -ge 90) { "$_ESC[31m" } elseif ($cp -ge 70) { "$_ESC[33m" } else { "$_ESC[32m" }
$out += "$_CTX$_IC_CTX $_CTXt ctx $_CTXt${cp}%$_RST  ${bcol}${bar}$_RST"

# Line 5: live Progress (▰▱) — animates while the assistant responds
$out += "`n" + (_ProgressLine $sid)

[Console]::Write($out)
