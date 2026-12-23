# Local patches carried by this DSH profile.
#
# dsh-safe-install.sh re-installs packages through pnpm, and pnpm relinks (or
# replaces) files it considers stale, silently dropping any local edit. Rather
# than copying an old patched file over a newer version, the installer asks this
# registry to re-derive each patch on the freshly installed copy — once in the
# trial home, once in the real profile.
#
# Registry contract (sourced by dsh-safe-install.sh):
#   LOCAL_PATCH_FILES     installed files (relative to <profile>/node_modules)
#   LOCAL_PATCH_PATCHERS  space-separated patcher scripts, relative to this dir
#   LOCAL_PATCH_MARKERS   strings that must all be present in a patched file
#
# Index-aligned across the three arrays. A patcher is a python script that takes
# the absolute file path as argv[1], is idempotent, and exits non-zero when its
# anchors are gone (upstream moved: fix the patcher, never guess). The installer
# then refuses to report success instead of shipping a half-patched plugin.
#
# dsh-webui-auth — patches retired with the 0.3.6 -> 0.4.2 upgrade:
#   0.4.0+ targets DSH >=0.3.0-rc.1 through the public connection.authentication,
#   webserver/request, and webserver/upgrade APIs. 0.3.6's private route-table
#   hijack needed fallback-seat.py and crosssite-bridge.py; 0.4.2 has neither
#   the old fallback seat nor the old gate, so those patchers were deliberately
#   removed from this registry during the 0.3.0-rc.5 upgrade. The patcher files
#   stay in the tree as history for rolling back to the <=0.2.x profile only.
#
# dsh-restart-anywhere — NOT registered since 0.2.0-local.1.
#   Upstream 0.1.7 needed root-agents.py because DSH 0.2.2 replaced
#   agents.roots() with agents.list(), so the plugin's `agents` injection threw
#   and the per-root dsh_restart registration never ran. The 0.2.0-local.1 fork
#   (local-plugins/dsh-restart-anywhere, installed with `link:`) fixes that in
#   the source itself — `agents.list()` plus a parentSession root gate — so it is
#   no longer a pnpm-installed package and has nothing to re-patch after an
#   install. Going back to the npm 0.1.7 tarball means re-adding the entry and
#   the patcher from git history (deleted in the same commit).
#
# dsh-web-api-balance (1.0.5):
#   sidebar-row.py       The package renders its balance chip in the composer
#                        and a per-conversation cost column. This profile wants
#                        one row in sidebar.footer.action, above Restart dsh,
#                        with the wallet summary only. The Host half (route,
#                        credentials, cache) is untouched.

LOCAL_PATCH_FILES=(
  'dsh-web-api-balance/client.js'
)

LOCAL_PATCH_PATCHERS=(
  'dsh-web-api-balance/sidebar-row.py'
)

LOCAL_PATCH_MARKERS=(
  'LOCAL_PATCH_SIDEBAR_BALANCE_ROW'
)

PATCH_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

local_patch_list() {
  printf '%s\n' "${LOCAL_PATCH_FILES[@]}"
}

# Index of a registered file, or empty when it is not registered.
local_patch_index() {
  local i
  for i in "${!LOCAL_PATCH_FILES[@]}"; do
    if [ "${LOCAL_PATCH_FILES[$i]}" = "$1" ]; then
      printf '%s' "$i"
      return 0
    fi
  done
  return 1
}

# Apply every patcher registered for one installed file. Idempotent patchers are
# expected, so this is safe to call on an already-patched file.
local_patch_apply() {
  local rel=$1 file=$2 idx patcher out rc=0
  [ -f "$file" ] || return 0
  idx=$(local_patch_index "$rel") || { printf 'unregistered patch target: %s\n' "$rel" >&2; return 1; }
  for patcher in ${LOCAL_PATCH_PATCHERS[$idx]}; do
    if ! out=$(python3 "$PATCH_DIR/$patcher" "$file" 2>&1); then
      printf '%s failed on %s:\n%s\n' "$patcher" "$file" "$out" >&2
      # Patchers run in order and later ones build on earlier edits; stop here so
      # a half-patched file can never reach the trial or the real profile.
      return 1
    fi
    printf '%s: %s\n' "$patcher" "$(printf '%s' "$out" | tr '\n' ';')"
  done
  return 0
}

# Is the installed file already carrying every marker the registry expects?
local_patch_present() {
  local rel=$1 file=$2 idx marker
  [ -f "$file" ] || return 1
  idx=$(local_patch_index "$rel") || return 1
  for marker in ${LOCAL_PATCH_MARKERS[$idx]}; do
    grep -qF -- "$marker" "$file" || return 1
  done
  return 0
}
