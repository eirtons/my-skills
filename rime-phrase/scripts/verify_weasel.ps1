param(
    [Parameter(Mandatory = $true)]
    [string]$Code,

    [string]$Expect = "",
    [string]$Forbid = "",
    [string]$Schema = "",
    [string]$UserDir = "",
    [string]$WeaselRoot = ""
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Get-RegValue($path, $name) {
    try {
        $item = Get-ItemProperty -Path $path -Name $name -ErrorAction Stop
        return $item.$name
    } catch {
        return $null
    }
}

if (-not $UserDir) {
    $UserDir = Get-RegValue "HKCU:\Software\Rime\Weasel" "RimeUserDir"
    if (-not $UserDir) {
        $UserDir = Join-Path $env:APPDATA "Rime"
    }
}

if (-not $WeaselRoot) {
    $WeaselRoot = Get-RegValue "HKLM:\SOFTWARE\WOW6432Node\Rime\Weasel" "WeaselRoot"
    if (-not $WeaselRoot) {
        $WeaselRoot = Get-RegValue "HKLM:\SOFTWARE\Rime\Weasel" "WeaselRoot"
    }
}

if (-not $WeaselRoot -or -not (Test-Path (Join-Path $WeaselRoot "rime.dll"))) {
    Write-Error "Cannot locate Weasel rime.dll (WeaselRoot=$WeaselRoot)."
    exit 2
}

if (-not $Schema) {
    foreach ($cfg in @("default.custom.yaml", "default.yaml")) {
        $p = Join-Path $UserDir $cfg
        if (Test-Path $p) {
            $m = Select-String -Path $p -Pattern 'schema:\s*([a-zA-Z0-9_\-]+)' | Select-Object -First 1
            if ($m) {
                $Schema = $m.Matches[0].Groups[1].Value
                break
            }
        }
    }
    if (-not $Schema) { $Schema = "rime_ice" }
}

$dllPath = Join-Path $WeaselRoot "rime.dll"
$sharedDir = Join-Path $WeaselRoot "data"
$tmp = Join-Path $env:TEMP ("rime_verify_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmp | Out-Null

try {
    # Copy top-level yaml/txt configs and needed subdirectories without touching *.userdb locks.
    Get-ChildItem -Path $UserDir -File | Where-Object {
        $_.Extension -in @(".txt", ".yaml") -and $_.Name -notlike "*.bak*"
    } | ForEach-Object {
        Copy-Item $_.FullName $tmp
    }
    foreach ($dir in @("build", "lua", "opencc", "en_dicts")) {
        $srcDir = Join-Path $UserDir $dir
        if (Test-Path $srcDir) {
            Copy-Item $srcDir (Join-Path $tmp $dir) -Recurse
        }
    }

    $escapedDll = $dllPath.Replace('\', '\\')
    $codeDef = @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public class RimeVerifier {
    [StructLayout(LayoutKind.Sequential)]
    public struct RimeTraits {
        public int data_size;
        public IntPtr shared_data_dir;
        public IntPtr user_data_dir;
        public IntPtr distribution_name;
        public IntPtr distribution_code_name;
        public IntPtr distribution_version;
        public IntPtr app_name;
        public IntPtr modules;
        public int min_log_level;
        public IntPtr log_dir;
        public IntPtr prebuilt_data_dir;
        public IntPtr staging_dir;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RimeComposition {
        public int length;
        public int cursor_pos;
        public int sel_start;
        public int sel_end;
        public IntPtr preedit;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RimeCandidate {
        public IntPtr text;
        public IntPtr comment;
        public IntPtr reserved;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RimeMenu {
        public int page_size;
        public int page_no;
        public int is_last_page;
        public int highlighted_candidate_index;
        public int num_candidates;
        public IntPtr candidates;
        public IntPtr select_keys;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RimeContext {
        public int data_size;
        public RimeComposition composition;
        public RimeMenu menu;
        public IntPtr commit_text_preview;
        public IntPtr select_labels;
    }

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern void RimeSetup(ref RimeTraits traits);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern void RimeInitialize(ref RimeTraits traits);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern UIntPtr RimeCreateSession();

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int RimeSelectSchema(UIntPtr session_id, [MarshalAs(UnmanagedType.LPStr)] string schema_id);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int RimeSimulateKeySequence(UIntPtr session_id, [MarshalAs(UnmanagedType.LPStr)] string key_sequence);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int RimeGetContext(UIntPtr session_id, ref RimeContext context);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int RimeFreeContext(ref RimeContext context);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int RimeDestroySession(UIntPtr session_id);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern void RimeFinalize();

    static string FromUtf8(IntPtr p) {
        if (p == IntPtr.Zero) return "";
        int len = 0;
        while (Marshal.ReadByte(p, len) != 0) len++;
        byte[] buf = new byte[len];
        Marshal.Copy(p, buf, 0, len);
        return Encoding.UTF8.GetString(buf);
    }

    static IntPtr ToUtf8(string s) {
        byte[] bytes = Encoding.UTF8.GetBytes(s + "\0");
        IntPtr p = Marshal.AllocHGlobal(bytes.Length);
        Marshal.Copy(bytes, 0, p, bytes.Length);
        return p;
    }

    public static string[] Query(string sharedDir, string userDir, string schemaId, string keys) {
        var list = new List<string>();
        var allocs = new List<IntPtr>();
        try {
            var traits = new RimeTraits();
            traits.data_size = Marshal.SizeOf(typeof(RimeTraits)) - sizeof(int);
            traits.shared_data_dir = ToUtf8(sharedDir); allocs.Add(traits.shared_data_dir);
            traits.user_data_dir = ToUtf8(userDir); allocs.Add(traits.user_data_dir);
            traits.app_name = ToUtf8("rime.verify"); allocs.Add(traits.app_name);
            traits.min_log_level = 3;
            traits.log_dir = ToUtf8(userDir); allocs.Add(traits.log_dir);

            RimeSetup(ref traits);
            RimeInitialize(ref traits);
            var sid = RimeCreateSession();
            RimeSelectSchema(sid, schemaId);
            RimeSimulateKeySequence(sid, keys);

            var ctx = new RimeContext();
            ctx.data_size = Marshal.SizeOf(typeof(RimeContext)) - sizeof(int);
            if (RimeGetContext(sid, ref ctx) != 0) {
                Console.WriteLine("schema=" + schemaId);
                Console.WriteLine("preedit=" + FromUtf8(ctx.composition.preedit));
                Console.WriteLine("num_candidates=" + ctx.menu.num_candidates);
                int candSize = Marshal.SizeOf(typeof(RimeCandidate));
                for (int i = 0; i < ctx.menu.num_candidates; i++) {
                    IntPtr ptr = new IntPtr(ctx.menu.candidates.ToInt64() + i * candSize);
                    var c = (RimeCandidate)Marshal.PtrToStructure(ptr, typeof(RimeCandidate));
                    string text = FromUtf8(c.text);
                    string comment = c.comment != IntPtr.Zero ? FromUtf8(c.comment) : "";
                    list.Add(text);
                    Console.WriteLine((i + 1) + ". " + text + (comment != "" ? " [" + comment + "]" : ""));
                }
                RimeFreeContext(ref ctx);
            }
            RimeDestroySession(sid);
            RimeFinalize();
        } finally {
            foreach (var p in allocs) Marshal.FreeHGlobal(p);
        }
        return list.ToArray();
    }
}
"@

    Add-Type -TypeDefinition $codeDef
    $candidates = [RimeVerifier]::Query($sharedDir, $tmp, $Schema, $Code)

    if ($Expect) {
        $idx = [Array]::IndexOf($candidates, $Expect)
        if ($idx -lt 0) {
            Write-Output "ASSERT_FAILED: expected '$Expect' not found for code '$Code'"
            exit 1
        }
        Write-Output ("ASSERT_OK: expected '" + $Expect + "' at rank " + ($idx + 1))
    }

    if ($Forbid) {
        $idx = [Array]::IndexOf($candidates, $Forbid)
        if ($idx -ge 0) {
            Write-Output ("ASSERT_FAILED: forbidden '" + $Forbid + "' still found at rank " + ($idx + 1))
            exit 1
        }
        Write-Output "ASSERT_OK: forbidden '$Forbid' not present"
    }
} finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
