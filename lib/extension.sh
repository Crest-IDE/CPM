# extension.sh - Crest-IDE extension lifecycle in ~/.crestcode/extensions.
# Storage format is unchanged from the Rust version:
#   <id>/extension.json  {"id","name","version","author","description"}
#   <id>/index.js        entry point stub
# Manifest reading uses jq when available, with a pure-awk fallback
# parser otherwise (the fallback handles standard JSON string fields;
# exotic escapes may differ slightly from a strict JSON parser).

extensions_dir() {
    cpm_home
    EXT_DIR="$CPM_HOME/.crestcode/extensions"
}

# ext_validate_id <id> : rejects empty ids and anything that could escape
# the extensions directory (path separators, "." and "..").
ext_validate_id() {
    case "$1" in
        ""|.|..|*/*) return 1 ;;
        *) return 0 ;;
    esac
}

# _ext_is_under_base <base> <path> : 0 when path is strictly inside base.
_ext_is_under_base() {
    case "$2" in
        "$1"/*) return 0 ;;
        *) return 1 ;;
    esac
}

# _manifest_parse_fallback <file> : awk extraction -> M_ID M_NAME M_VERSION
# M_DESC M_OK. Looks for `"key" : "value"` string fields in document order.
_manifest_parse_fallback() {
    _mf_out=$(awk '
        function unescape(s,   out, i, c, n) {
            out = ""; n = length(s)
            for (i = 1; i <= n; i++) {
                c = substr(s, i, 1)
                if (c == "\\" && i < n) {
                    i++; c = substr(s, i, 1)
                    if (c == "n") out = out " "
                    else if (c == "t") out = out " "
                    else if (c == "r") out = out " "
                    else out = out c
                } else out = out c
            }
            return out
        }
        function getline_val(key,    pat, pos, rest, i, c, raw) {
            pat = "\"" key "\""
            pos = index(buf, pat)
            if (pos == 0) return -1
            rest = substr(buf, pos + length(pat))
            sub(/^[[:space:]]*:[[:space:]]*/, "", rest)
            if (substr(rest, 1, 1) != "\"") return 0
            rest = substr(rest, 2)
            raw = ""
            for (i = 1; i <= length(rest); i++) {
                c = substr(rest, i, 1)
                if (c == "\\" && i < length(rest)) {
                    raw = raw c substr(rest, i + 1, 1); i++
                } else if (c == "\"") {
                    VAL = unescape(raw)
                    return 1
                } else raw = raw c
            }
            return -1
        }
        {
            buf = buf $0 "\n"
        }
        END {
            ok = 1
            r = getline_val("id");        if (r != 1) ok = 0; id = VAL
            r = getline_val("name");      if (r != 1) ok = 0; nm = VAL
            r = getline_val("version");   if (r != 1) ok = 0; vr = VAL
            r = getline_val("author")
            if (r == 0) ok = 0
            r = getline_val("description")
            if (r == 0) ok = 0
            if (r == 1) ds = VAL; else ds = "-"
            printf "%s\n%s\n%s\n%s\n%s\n", id, nm, vr, ds, (ok ? "OK" : "BAD")
        }
    ' "$1" 2>/dev/null)
    _mf_file="$CPM_TMP_WORK/manifest.txt"
    printf '%s\n' "$_mf_out" > "$_mf_file"
    M_ID=""; M_NAME=""; M_VERSION=""; M_DESC="-"; M_STATUS="BAD"
    {
        IFS= read -r M_ID || M_ID=""
        IFS= read -r M_NAME || M_NAME=""
        IFS= read -r M_VERSION || M_VERSION=""
        IFS= read -r M_DESC || M_DESC="-"
        IFS= read -r M_STATUS || M_STATUS="BAD"
    } < "$_mf_file"
    if [ "$M_STATUS" = OK ]; then M_OK=1; else M_OK=0; fi
}

# manifest_parse <file> -> M_ID M_NAME M_VERSION M_DESC M_OK
manifest_parse() {
    M_OK=0; M_ID=""; M_NAME=""; M_VERSION=""; M_DESC="-"
    [ -f "$1" ] || return 1
    if command -v jq >/dev/null 2>&1; then
        _mp_file="$CPM_TMP_WORK/manifest-jq.txt"
        if jq -r '
            if ((.id | type) == "string" and (.name | type) == "string"
                and (.version | type) == "string"
                and ((.author == null) or ((.author | type) == "string"))
                and ((.description == null) or ((.description | type) == "string")))
            then [.id, .name, .version, (.description // "-")] | @tsv
            else empty end
        ' "$1" 2>/dev/null | awk -F '\t' '{ print $1; print $2; print $3; print $4 }' > "$_mp_file" \
            && [ -s "$_mp_file" ]; then
            {
                IFS= read -r M_ID || M_ID=""
                IFS= read -r M_NAME || M_NAME=""
                IFS= read -r M_VERSION || M_VERSION=""
                IFS= read -r M_DESC || M_DESC="-"
            } < "$_mp_file"
            M_OK=1
            return 0
        fi
        return 1
    fi
    _manifest_parse_fallback "$1"
    return 0
}

ext_list() {
    _cpm_tmp_init || return 1
    extensions_dir
    print_info "CREST-EXT" "Listing installed Crest-IDE extensions..."
    if [ ! -d "$EXT_DIR" ]; then
        print_dimmed stdout "No extensions installed yet."
        return 0
    fi
    _rows="$CPM_TMP_WORK/extensions.tsv"
    : > "$_rows"
    _count=0
    for _d in "$EXT_DIR"/*; do
        [ -d "$_d" ] || continue
        [ -f "$_d/extension.json" ] || continue
        if manifest_parse "$_d/extension.json" && [ "$M_OK" = 1 ]; then
            util_sanitize_field "$M_ID"; _f1=$SANITIZED
            util_sanitize_field "$M_NAME"; _f2=$SANITIZED
            util_sanitize_field "$M_VERSION"; _f3=$SANITIZED
            util_sanitize_field "$M_DESC"; _f4=$SANITIZED
            printf '%s\t%s\t%s\t%s\n' "$_f1" "$_f2" "$_f3" "$_f4" >> "$_rows"
            _count=$((_count + 1))
        fi
    done
    if [ "$_count" -eq 0 ]; then
        print_dimmed stdout "No valid Crest-IDE extensions found in ~/.crestcode/extensions/"
        return 0
    fi
    _widths=$(awk -F '\t' '
        BEGIN { w1 = length("Extension ID"); w2 = length("Name"); w3 = length("Version"); w4 = length("Description") }
        { if (length($1) > w1) w1 = length($1); if (length($2) > w2) w2 = length($2);
          if (length($3) > w3) w3 = length($3); if (length($4) > w4) w4 = length($4) }
        END { printf "%d %d %d %d", w1, w2, w3, w4 }' "$_rows")
    set -- $_widths
    _w1=${1:-0}; _w2=${2:-0}; _w3=${3:-0}; _w4=${4:-0}
    ui_cell "Extension ID" "1;36" "$_w1" 0
    ui_cell "Name" "1;36" "$_w2" 0
    ui_cell "Version" "1;36" "$_w3" 0
    ui_cell "Description" "1;36" "$_w4" 1
    printf '\n'
    ui_table_sep "$_w1" "$_w2" "$_w3" "$_w4"
    while IFS="$TAB" read -r _f1 _f2 _f3 _f4 || [ -n "$_f1" ]; do
        [ -n "$_f1" ] || continue
        ui_cell "$_f1" "35" "$_w1" 0
        ui_cell "$_f2" "32" "$_w2" 0
        ui_cell "$_f3" "33" "$_w3" 0
        ui_cell "$_f4" "" "$_w4" 1
        printf '\n'
    done < "$_rows"
    _cpm_color stdout "2" "Total Crest-IDE extensions:"; _l1=$COLOR_TEXT
    _cpm_color stdout "1;95" "$_count"; _l2=$COLOR_TEXT
    printf '%s %s\n' "$_l1" "$_l2"
    return 0
}

ext_new() {
    # $1 = id, $2 = name (may be empty)
    _id=$1; _name=${2:-}
    extensions_dir
    if ! ext_validate_id "$_id"; then
        print_error "Invalid extension id '$_id'."
        return 1
    fi
    _dir="$EXT_DIR/$_id"
    if [ -e "$_dir" ]; then
        print_error "Extension '$_id' already exists at \"$_dir\""
        return 1
    fi
    if [ -z "$_name" ]; then _name=$_id; fi
    if ! mkdir -p -- "$_dir" 2>/dev/null; then
        print_error "Failed to create extension directory: $_dir"
        return 1
    fi
    case "$_id" in
        *.*) _publisher=${_id%%.*} ;;
        *) _publisher=$_id ;;
    esac
    json_escape "$_id"; _j_id=$JSON_ESCAPED
    json_escape "$_name"; _j_name=$JSON_ESCAPED
    json_escape "$_publisher"; _j_pub=$JSON_ESCAPED
    json_escape "Crest-IDE extension for $_id"; _j_desc=$JSON_ESCAPED
    _mtmp="$_dir/.extension.json.tmp.$$"
    _itmp="$_dir/.index.js.tmp.$$"
    _rtmp="$_dir/.crest-registry.json.tmp.$$"
    if ! {
        printf '{\n'
        printf '  "schemaVersion": 1,\n'
        printf '  "id": "%s",\n' "$_j_id"
        printf '  "name": "%s",\n' "$_j_name"
        printf '  "version": "0.1.0",\n'
        printf '  "publisher": "%s",\n' "$_j_pub"
        printf '  "author": "Crest-IDE Developer",\n'
        printf '  "description": "%s",\n' "$_j_desc"
        printf '  "capabilities": [],\n'
        printf '  "contributes": {}\n'
        printf '}'
    } > "$_mtmp"; then
        rm -f -- "$_mtmp"
        rm -rf -- "$_dir"
        print_error "Failed to write extension manifest: $_dir/extension.json"
        return 1
    fi
    if ! {
        printf '%s\n' "// Crest-IDE Extension Entry Point"
        printf '%s\n' "export function activate(context) {"
        printf '%s\n' "    console.log('Extension activated!');"
        printf '%s\n' "}"
    } > "$_itmp"; then
        rm -f -- "$_mtmp" "$_itmp"
        rm -rf -- "$_dir"
        print_error "Failed to write extension entry point: $_dir/index.js"
        return 1
    fi
    if ! {
        printf '{\n'
        printf '  "publisher": "%s",\n' "$_j_pub"
        printf '  "category": "extension",\n'
        printf '  "tags": [],\n'
        printf '  "minCrestVersion": "0.2.0"\n'
        printf '}\n'
    } > "$_rtmp"; then
        rm -f -- "$_mtmp" "$_itmp" "$_rtmp"
        print_error "Failed to write registry metadata template: $_dir/.crest-registry.json"
        return 1
    fi
    if ! mv -f -- "$_mtmp" "$_dir/extension.json" || ! mv -f -- "$_itmp" "$_dir/index.js" || ! mv -f -- "$_rtmp" "$_dir/.crest-registry.json"; then
        rm -f -- "$_mtmp" "$_itmp" "$_rtmp"
        rm -rf -- "$_dir"
        print_error "Failed to install extension files: $_dir"
        return 1
    fi
    _cpm_color stdout "35" "$_id"; _ici=$COLOR_TEXT
    _cpm_color stdout "36" "$_dir"; _icd=$COLOR_TEXT
    # Success line (plain text preserved when colors are off):
    if [ "$UI_COLOR" = 1 ]; then
        _cpm_color stdout "1;32" "[✓]"; _ok=$COLOR_TEXT
        printf '%s Created new Crest-IDE extension %s at %s\n' "$_ok" "'$_ici'" "$_icd"
    else
        print_success "Created new Crest-IDE extension '$_id' at $_dir"
    fi
    return 0
}

ext_remove() {
    _id=$1
    extensions_dir
    if ! ext_validate_id "$_id"; then
        print_error "Invalid extension id '$_id'."
        return 1
    fi
    _dir="$EXT_DIR/$_id"
    if [ ! -d "$_dir" ]; then
        print_error "Extension '$_id' not found."
        return 1
    fi
    if ! _ext_is_under_base "$EXT_DIR" "$_dir"; then
        print_error "Extension '$_id' not found."
        return 1
    fi
    if ! rm -rf -- "$_dir"; then
        print_error "Failed to remove extension '$_id'."
        return 1
    fi
    _cpm_color stdout "35" "$_id"; _ici=$COLOR_TEXT
    if [ "$UI_COLOR" = 1 ]; then
        _cpm_color stdout "1;32" "[✓]"; _ok=$COLOR_TEXT
        _cpm_color stdout "92" "Extension '$_ici' removed successfully."
        printf '%s %s\n' "$_ok" "$COLOR_TEXT"
    else
        print_success "Extension '$_id' removed successfully."
    fi
    return 0
}

# --- ext package / publish -------------------------------------------------
# Building a .cpm deterministically and constructing the registry payload
# need a real JSON parser and ZIP writer, so these two subcommands use
# python3 when available (the XBPS commands stay pure POSIX shell).
# Everything else (issue creation, bot watch) is plain shell + gh.

_ext_require_python3() {
    if ! command -v python3 >/dev/null 2>&1; then
        print_error "cpm ext package/publish require python3 (for JSON handling and deterministic ZIP writing); install python3 and retry."
        return 1
    fi
    return 0
}

# _ext_resolve_dir <arg> -> EXT_SRC_DIR (a path, or an installed ext id)
_ext_resolve_dir() {
    if [ -d "$1" ]; then
        EXT_SRC_DIR=$1
        return 0
    fi
    extensions_dir
    case "$1" in
        */*|.|..)
            print_error "Extension directory not found: $1"
            return 1
            ;;
    esac
    if [ -d "$EXT_DIR/$1" ]; then
        EXT_SRC_DIR="$EXT_DIR/$1"
        return 0
    fi
    print_error "Extension directory not found: $1 (pass a path or an installed extension id)"
    return 1
}

# _ext_find_manifest <dir> -> EXT_MANIFEST path, or 1 when none exists.
_ext_find_manifest() {
    if [ -f "$1/extension.json" ]; then
        EXT_MANIFEST="$1/extension.json"
        return 0
    fi
    if [ -f "$1/extension/extension.json" ]; then
        EXT_MANIFEST="$1/extension/extension.json"
        return 0
    fi
    return 1
}

# ext_package <dir> <out|-> : validate + write a deterministic .cpm.
# Prints "Created <out>", "sha256: <hex>" and "size: <bytes>" on success.
ext_package() {
    _src=$1; _out=$2
    _ext_require_python3 || return 1
    _ext_resolve_dir "$_src" || return 1
    _ext_find_manifest "$EXT_SRC_DIR" || {
        print_error "No extension.json found under: $EXT_SRC_DIR"
        return 1
    }
    python3 - "$EXT_SRC_DIR" "$_out" <<'PYEOF'
import hashlib, json, re, sys, zipfile
from pathlib import Path

def fail(msg):
    print(f"cpm ext package: {msg}", file=sys.stderr)
    sys.exit(1)

src = Path(sys.argv[1]).resolve()
out_arg = sys.argv[2]
if (src / "extension.json").is_file():
    base = src
elif (src / "extension" / "extension.json").is_file():
    base = src / "extension"
else:
    fail(f"no extension.json found under {src}")
manifest_path = base / "extension.json"
try:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
except Exception as exc:
    fail(f"extension.json is not valid JSON: {exc}")
if not isinstance(manifest, dict):
    fail("extension.json must be a JSON object")
if manifest.get("schemaVersion", 1) != 1:
    fail(f"unsupported manifest schemaVersion {manifest.get('schemaVersion')!r} (expected 1)")
ext_id = manifest.get("id")
if not isinstance(ext_id, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", ext_id or "") \
        or ".." in ext_id or ext_id.endswith((".", "-", "_")) \
        or not all(ext_id.split(".")):
    fail(f"invalid manifest id {ext_id!r}")
if not str(manifest.get("name", "")).strip():
    fail("manifest name is required")
version = manifest.get("version")
semver = re.compile(r"^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-((?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*)(?:\.(?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*))*))?(?:\+([0-9a-zA-Z-]+(?:\.[0-9a-zA-Z-]+)*))?$")
if not isinstance(version, str) or not semver.match(version):
    fail(f"manifest version {version!r} is not valid SemVer")
publisher = manifest.get("publisher")
if publisher is not None and not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]*", str(publisher)):
    fail(f"manifest publisher {publisher!r} is invalid")
ALLOWED_CAPS = {"workspace:read", "workspace:write", "commands", "editor:read",
                "editor:edit", "editor:decorations", "terminal:exec", "network"}
caps = manifest.get("capabilities", [])
if caps is None:
    caps = []
if not isinstance(caps, list) or any(c not in ALLOWED_CAPS for c in caps):
    fail(f"manifest capabilities {caps!r} must be a subset of {sorted(ALLOWED_CAPS)}")

def check_path(field, rel):
    if not isinstance(rel, str) or not rel:
        fail(f"manifest {field}: must be a non-empty relative path")
    if rel.startswith("/") or "\\" in rel or ".." in rel.split("/"):
        fail(f"manifest {field} path {rel!r} is unsafe")
    if not (base / rel).is_file():
        fail(f"manifest {field} path {rel!r} does not exist in the package")

for field in ("main", "icon"):
    if manifest.get(field):
        check_path(field, manifest[field])
contributes = manifest.get("contributes") or {}
if isinstance(contributes, dict):
    for i, theme in enumerate(contributes.get("themes") or []):
        if isinstance(theme, dict) and theme.get("path"):
            check_path(f"contributes.themes[{i}].path", theme["path"])
    for i, lang in enumerate(contributes.get("languages") or []):
        if isinstance(lang, dict):
            for key in ("grammar", "highlights", "configuration"):
                if lang.get(key):
                    check_path(f"contributes.languages[{i}].{key}", lang[key])

out = Path(out_arg) if out_arg != "-" else Path(f"{ext_id}-{version}.cpm")
out = out.resolve() if out.is_absolute() else (Path.cwd() / out).resolve()
files = []
for p in sorted(base.rglob("*")):
    if not p.is_file():
        continue
    if ".git" in p.relative_to(base).parts:
        continue
    if p.name == ".crest-registry.json":
        continue
    if p.resolve() == out:
        continue
    files.append(p)
out.parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zf:
    for p in files:
        info = zipfile.ZipInfo(f"extension/{p.relative_to(base).as_posix()}", date_time=(1980, 1, 1, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = 0o100644 << 16
        zf.writestr(info, p.read_bytes())
data = out.read_bytes()
print(f"Created {out}")
print(f"sha256: {hashlib.sha256(data).hexdigest()}")
print(f"size: {len(data)}")
PYEOF
}

# ext_publish <dir> <out|-> : package, build the registry payload, then
# dry-run (print sentinel payload), --submit (create [publish] issue via
# gh), and optionally --watch (poll the validation bot comment).
# Option values arrive in PUB_* globals set by commands/ext.sh.
ext_publish() {
    _src=$1; _out=$2
    _ext_require_python3 || return 1
    _ext_resolve_dir "$_src" || return 1
    _ext_find_manifest "$EXT_SRC_DIR" || {
        print_error "No extension.json found under: $EXT_SRC_DIR"
        return 1
    }
    _cpm_tmp_init || return 1
    manifest_parse "$EXT_MANIFEST"
    if [ "$M_OK" != 1 ]; then
        print_error "Cannot parse manifest (needs id/name/version strings): $EXT_MANIFEST"
        return 1
    fi
    if [ -z "$_out" ]; then
        _out="$M_ID-$M_VERSION.cpm"
    fi
    ext_package "$EXT_SRC_DIR" "$_out" || return 1
    # Absolute path for the payload builder (cwd may differ below).
    case "$_out" in
        /*) _out_abs=$_out ;;
        *) _out_abs="$(pwd)/$_out" ;;
    esac
    _cpm_tmp_init || return 1
    _body="$CPM_TMP_WORK/publish-body.txt"
    _canon=$(PUB_LICENSE="${PUB_LICENSE:-}" PUB_REPO_URL="${PUB_REPO_URL:-}" \
        PUB_DESCRIPTION="${PUB_DESCRIPTION:-}" PUB_CATEGORY="${PUB_CATEGORY:-}" \
        PUB_TAGS="${PUB_TAGS:-}" PUB_PUBLISHER="${PUB_PUBLISHER:-}" \
        PUB_HOMEPAGE="${PUB_HOMEPAGE:-}" PUB_MINCREST="${PUB_MINCREST:-}" \
        python3 - "$_out_abs" "$EXT_SRC_DIR" "$_body" <<'PYEOF'
import hashlib, json, os, re, sys, zipfile
from datetime import datetime, timezone
from pathlib import Path

def fail(msg):
    print(f"cpm ext publish: {msg}", file=sys.stderr)
    sys.exit(1)

cpm_path = Path(sys.argv[1]); src_dir = Path(sys.argv[2]); body_path = Path(sys.argv[3])
try:
    zf = zipfile.ZipFile(cpm_path)
except Exception as exc:
    fail(f"cannot read built package: {exc}")
names = zf.namelist()
mname = "extension/extension.json" if "extension/extension.json" in names else \
        "extension.json" if "extension.json" in names else None
if mname is None:
    fail("built package has no extension.json manifest")
manifest = json.loads(zf.read(mname).decode("utf-8"))

sidecar = {}
for cand in (src_dir / ".crest-registry.json", src_dir / "extension" / ".crest-registry.json"):
    if cand.is_file():
        try:
            got = json.loads(cand.read_text(encoding="utf-8"))
            if isinstance(got, dict):
                sidecar = got
        except Exception:
            pass
        break

def pick(env_key, *sidecar_keys, default=None):
    val = os.environ.get(env_key, "")
    if val:
        return val
    for key in sidecar_keys:
        if sidecar.get(key) not in (None, ""):
            return sidecar[key]
    return default

data = cpm_path.read_bytes()
sha = hashlib.sha256(data).hexdigest(); size = len(data)
ext_id = manifest.get("id"); version = manifest.get("version")
repo_url = pick("PUB_REPO_URL", "repository", "repo_url", "repoUrl")
if not repo_url:
    fail("missing repository URL: pass --repo-url https://github.com/<owner>/<repo> (or set \"repository\" in .crest-registry.json)")
repo_url = str(repo_url).rstrip("/")
if repo_url.endswith(".git"):
    repo_url = repo_url[:-4]
if not re.fullmatch(r"https://github\.com/[^/\s]+/[^/\s]+", repo_url):
    fail(f"repository must be https://github.com/<owner>/<repo>, got {repo_url!r}")
license_ = pick("PUB_LICENSE", "license")
if not license_:
    fail("missing license: pass --license <SPDX> (or set \"license\" in .crest-registry.json)")
description = pick("PUB_DESCRIPTION", "description", default=manifest.get("description"))
if not description:
    fail("missing description: pass --description (or set it in extension.json/.crest-registry.json)")
publisher = pick("PUB_PUBLISHER", "publisher", default=manifest.get("publisher") or manifest.get("author"))
if not publisher or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]*", str(publisher)):
    fallback = str(ext_id).split(".")[0] if ext_id else ""
    if re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]*", fallback):
        publisher = fallback
    else:
        fail(f"cannot derive a valid publisher from {publisher!r}: pass --publisher")
category = pick("PUB_CATEGORY", "category", default="extension")
if category not in {"extension", "theme", "language", "lsp"}:
    fail(f"category must be one of extension/theme/language/lsp, got {category!r}")
tags_raw = pick("PUB_TAGS", "tags", default=[])
if isinstance(tags_raw, str):
    tags = [t.strip() for t in tags_raw.split(",") if t.strip()]
elif isinstance(tags_raw, list):
    tags = [str(t) for t in tags_raw]
else:
    fail("tags must be a list or comma-separated string")
for tag in tags:
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", tag):
        fail(f"invalid tag {tag!r} (expected [a-z0-9][a-z0-9-]*)")
homepage = pick("PUB_HOMEPAGE", "homepage", default=None)
if homepage == "":
    homepage = None
min_crest = pick("PUB_MINCREST", "minCrestVersion", "min_crest_version", default="0.2.0")

payload = {
    "registrySchemaVersion": 1,
    "id": ext_id,
    "name": manifest.get("name"),
    "publisher": publisher,
    "description": description,
    "category": category,
    "tags": tags,
    "license": license_,
    "repository": repo_url,
    "homepage": homepage,
    "yanked": False,
    "versions": [{
        "version": version,
        "publishedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "downloadUrl": f"{repo_url}/releases/download/v{version}/{cpm_path.name}",
        "sha256": sha,
        "sizeBytes": size,
        "manifestSchemaVersion": manifest.get("schemaVersion", 1),
        "capabilities": manifest.get("capabilities") or [],
        "minCrestVersion": min_crest,
        "maxCrestVersion": None,
        "changelogUrl": f"{repo_url}/releases/tag/v{version}",
        "yanked": False,
    }],
}
pretty = json.dumps(payload, indent=2, ensure_ascii=False)
body_path.write_text(
    "<!-- crest-publish:v1 -->\n" + pretty + "\n<!-- /crest-publish:v1 -->\n",
    encoding="utf-8")
canonical = hashlib.sha256(
    json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
).hexdigest()
print(canonical)
PYEOF
    ) || return 1
    printf 'canonical_sha256: %s\n' "$_canon"
    if [ "${PUB_MODE:-dry}" = "dry" ]; then
        cat -- "$_body"
        return 0
    fi
    # submit / watch modes: issue creation via gh (auth delegated to gh).
    if ! command -v gh >/dev/null 2>&1; then
        print_error "gh CLI not found; install gh and run 'gh auth login', or use --dry-run and paste the payload into the publish issue form manually."
        return 1
    fi
    if ! gh auth status >/dev/null 2>&1; then
        print_error "Not logged in to GitHub CLI. Run 'gh auth login' first (any GitHub account can submit; a maintainer dispatches publishing)."
        return 1
    fi
    _issue_url=$(gh issue create --repo Crest-IDE/Extensions-Registry \
        --title "[publish] $M_ID" --body-file "$_body") || return 1
    printf '%s\n' "$_issue_url"
    if [ "${PUB_MODE:-dry}" != "watch" ]; then
        return 0
    fi
    _num=${_issue_url##*/}
    _try=0
    while [ "$_try" -lt 30 ]; do
        _bot=$(gh api "repos/Crest-IDE/Extensions-Registry/issues/$_num/comments?per_page=100" \
            --jq '[.[] | select((.body // "") | startswith("<!-- crest-publish-validate -->")) | .body][0] // empty' 2>/dev/null || true)
        if [ -n "$_bot" ]; then
            printf '%s\n' "$_bot"
            case "$_bot" in
                *"$_canon"*)
                    case "$_bot" in
                        *"Status:** VALID"*) print_success "Bot VALID and canonical hash matches local build." ;;
                        *) print_error "Bot comment hash matches but status is not VALID (see above)." ;;
                    esac
                    ;;
                *) print_error "Bot canonical hash differs from local build (issue may have been edited); do not dispatch with the local hash." ;;
            esac
            return 0
        fi
        _try=$((_try + 1))
        sleep 4
    done
    print_error "Timed out waiting for the validation bot comment on issue $_num; check $_issue_url"
    return 1
}
