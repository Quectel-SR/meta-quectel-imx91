#!/bin/bash
#
# Quectel SRG091X Yocto Project Build Environment Setup Script
# Copyright 2026 Quectel
# SPDX-License-Identifier: GPL-2.0-or-later

QCT_BSP_DIR=$(pwd)
QCT_LAYER_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd) || return 1

if [ ! -f "$QCT_BSP_DIR/imx-setup-release.sh" ]; then
    echo "error: source this script from the BSP root"
    return 1
fi

QCT_SCRIPTS="${QCT_SCRIPT_DIR:-${QCT_LAYER_DIR}/scripts}"
if [ ! -f "$QCT_SCRIPTS/qct-external-dependencies.sh" ]; then
    echo "error: license helper not found in $QCT_SCRIPTS" >&2
    return 1
fi
. "$QCT_SCRIPTS/qct-external-dependencies.sh"
QCT_REQUESTED_BUILD=build
QCT_EXPECT_BUILD=0
for QCT_ARG in "$@"; do
    if [ "$QCT_EXPECT_BUILD" = 1 ]; then
        QCT_REQUESTED_BUILD=$QCT_ARG
        QCT_EXPECT_BUILD=0
        continue
    fi
    case "$QCT_ARG" in
        -b) QCT_EXPECT_BUILD=1 ;;
        -b?*) QCT_REQUESTED_BUILD=${QCT_ARG#-b} ;;
    esac
done
case "$QCT_REQUESTED_BUILD" in
    /*) QCT_REQUESTED_CONF="$QCT_REQUESTED_BUILD/conf/local.conf" ;;
    *) QCT_REQUESTED_CONF="$QCT_BSP_DIR/$QCT_REQUESTED_BUILD/conf/local.conf" ;;
esac
if ! qct_require_bsp_license "$QCT_REQUESTED_CONF" "$QCT_BSP_DIR/sources/meta-imx/LICENSE.txt"; then
    return 1
fi

# Shared cache ($IMX91_SHARED_CACHE, /home/share/imx91-cache by default):
#
#   <cache>/downloads : read-only baseline, symlinked into the BSP's downloads/
#   <cache>/git2      : read-only bare repositories, each cloned into
#                       downloads/git2 as a private mirror that borrows its
#                       objects through Git alternates
#   <cache>/sstate    : read-only sstate mirror
#
# It is used only when downloads/, git2/ and sstate/ can all be read. Otherwise
# nothing cache-related is written to local.conf: hosts without the share
# (customers, containers) build with the stock BitBake defaults and fetch from
# PREMIRRORS first and upstream second.
QCT_SHARED_CACHE=${IMX91_SHARED_CACHE:-/home/share/imx91-cache}
QCT_SHARED_REASON=
if [ ! -d "$QCT_SHARED_CACHE" ]; then
    QCT_SHARED_REASON="not found"
elif [ ! -r "$QCT_SHARED_CACHE" ] || [ ! -x "$QCT_SHARED_CACHE" ]; then
    QCT_SHARED_REASON="not readable"
elif [ -z "$(ls -A "$QCT_SHARED_CACHE" 2>/dev/null)" ]; then
    QCT_SHARED_REASON="empty"
else
    for QCT_CACHE_DIR in downloads git2 sstate; do
        if [ ! -d "$QCT_SHARED_CACHE/$QCT_CACHE_DIR" ] ||
            [ ! -r "$QCT_SHARED_CACHE/$QCT_CACHE_DIR" ] ||
            [ ! -x "$QCT_SHARED_CACHE/$QCT_CACHE_DIR" ]; then
            QCT_SHARED_REASON="incomplete or unreadable ($QCT_CACHE_DIR/)"
            break
        fi
    done
    unset QCT_CACHE_DIR
fi
if [ -z "$QCT_SHARED_REASON" ]; then
    echo "Shared cache: $QCT_SHARED_CACHE"
else
    echo "Shared cache $QCT_SHARED_CACHE: $QCT_SHARED_REASON; using BitBake defaults"
fi

QCT_BUILD_DIRECTORY=build
if [ "${1:-}" = "-b" ] && [ -n "${2:-}" ]; then
    QCT_BUILD_DIRECTORY=$2
fi
if { [ $# -eq 0 ] || { [ $# -eq 2 ] && [ "$1" = "-b" ]; }; } \
    && [ -f "$QCT_BSP_DIR/$QCT_BUILD_DIRECTORY/conf/local.conf" ]; then
    . ./setup-environment "$QCT_BUILD_DIRECTORY" || return 1
else
    EULA=$EULA DISTRO=$DISTRO MACHINE=$MACHINE . ./imx-setup-release.sh "$@" || return 1
fi

for layer in "$QCT_LAYER_DIR" \
    "$QCT_LAYER_DIR/layers/meta-swupdate" \
    "$QCT_LAYER_DIR/layers/meta-swupdate-imx"; do
    if [ ! -f "$layer/conf/layer.conf" ]; then
        echo "error: required layer is missing: $layer"
        return 1
    fi
    if ! grep -Fq "BBLAYERS += \"$layer\"" conf/bblayers.conf; then
        printf 'BBLAYERS += "%s"\n' "$layer" >> conf/bblayers.conf
    fi
done

if ! grep -q '^LICENSE_FLAGS_ACCEPTED' conf/local.conf; then
    echo 'LICENSE_FLAGS_ACCEPTED += "commercial"' >> conf/local.conf
fi
if ! qct_record_licenses conf/local.conf; then
    echo "error: could not record accepted licenses in conf/local.conf" >&2
    return 1
fi

if ! grep -q '^QUECTEL_MIRROR' conf/local.conf; then
    cat >> conf/local.conf << 'EOF'

QUECTEL_MIRROR = "ftp://mirrors.quectel.com/src_files/short-range/srg09x"
PREMIRRORS:prepend = " \
    http://.*/.* ${QUECTEL_MIRROR}/ \n \
    https://.*/.* ${QUECTEL_MIRROR}/ \n \
    svn://.*/.* ${QUECTEL_MIRROR}/ \n \
    git://.*/.* ${QUECTEL_MIRROR}/ \n \
    gitsm://.*/.* ${QUECTEL_MIRROR}/ \n \
    ftp://.*/.* ${QUECTEL_MIRROR}/ \n \
"
BB_ALLOW_TOP_LEVEL_GIT = "1"
EOF
fi

# The cache settings live in a managed block of conf/local.conf that is
# regenerated in place on every run, so sourcing again follows the share when
# it appears or disappears. Without the share the block is removed entirely.
# The block written by older versions is replaced, and so is the
# BB_FETCH_PREMIRRORONLY = "1" they added after BB_ALLOW_TOP_LEVEL_GIT: files
# missing from QUECTEL_MIRROR must still be fetched from upstream.
QCT_CACHE_BEGIN="# >>> IMX91 shared cache (managed by qct-setup-release.sh) >>>"
QCT_CACHE_END="# <<< IMX91 shared cache <<<"
QCT_CACHE_BLOCK=$(mktemp "${TMPDIR:-/tmp}/qct-cache-block.XXXXXX") || return 1
QCT_CACHE_CONF=$(mktemp "${TMPDIR:-/tmp}/qct-local-conf.XXXXXX") || {
    rm -f "$QCT_CACHE_BLOCK"
    return 1
}
if [ -z "$QCT_SHARED_REASON" ]; then
    cat > "$QCT_CACHE_BLOCK" << EOF
$QCT_CACHE_BEGIN
IMX91_SHARED_CACHE = "$QCT_SHARED_CACHE"
# Private bare clones seeded by scripts/imx91-cache-seed.sh. They belong to
# this user, so Git's ownership check passes and BitBake can fetch into them,
# while their objects are borrowed from \${IMX91_SHARED_CACHE}/git2.
GITDIR = "\${DL_DIR}/git2"
SSTATE_MIRRORS:prepend = "file://.* file://\${IMX91_SHARED_CACHE}/sstate/PATH \\n "
# The thread counts end up in task signatures; pin them so the shared sstate
# matches on hosts with any number of cores.
XZ_THREADS = "8"
ZSTD_THREADS = "8"
$QCT_CACHE_END
EOF
fi

# setup-environment strips comments when it regenerates local.conf from a
# copied one, so a block may also start at its first assignment.
awk -v begin="$QCT_CACHE_BEGIN" -v end="$QCT_CACHE_END" \
    -v legacy_head='# i.MX91 shared cache' \
    -v legacy_vars='IMX91_SHARED_CACHE = "|GITDIR = "${DL_DIR}/git2"' \
    -v legacy_end='ZSTD_THREADS = "8"' -v legacy_tail='' \
    -v anchor='BB_ALLOW_TOP_LEVEL_GIT = "1"' -v drop='BB_FETCH_PREMIRRORONLY = "1"' \
    -v blockfile="$QCT_CACHE_BLOCK" '
function push(line) { out[++m] = line }
function emit(blank,  line) {
    if (done) return
    done = 1
    if (!has_block) return
    if (blank) push("")
    while ((getline line < blockfile) > 0) push(line)
    close(blockfile)
}
function starts_block(line,  i) {
    if (line == begin || line == legacy_head) return 1
    for (i = 1; i <= nvars; i++)
        if (index(line, vars[i]) == 1) return 1
    return 0
}
BEGIN {
    has_block = (getline probe < blockfile) > 0
    close(blockfile)
    nvars = split(legacy_vars, vars, "|")
    ntail = (legacy_tail == "") ? 0 : split(legacy_tail, tails, "|")
}
skip != "" {
    buf[++n] = $0
    if ($0 == skip) {
        skip = ""
        n = 0
        emit(blank_before)
        tail = (ntail > 0) ? 1 : 0
        held = 0
    }
    next
}
tail {
    if ($0 == "") { held++; next }
    if ($0 == tails[tail]) {
        held = 0
        tail = (tail < ntail) ? tail + 1 : 0
        next
    }
    while (held > 0) { push(""); held-- }
    tail = 0
}
starts_block($0) {
    blank_before = (m > 0 && out[m] == "")
    if (blank_before) m--
    skip = ($0 == begin) ? end : legacy_end
    n = 0
    buf[++n] = $0
    after_anchor = 0
    next
}
$0 == anchor { after_anchor = 1; push($0); next }
after_anchor && $0 == drop {
    if (out[m] == "") m--
    after_anchor = 0
    next
}
$0 != "" { after_anchor = 0 }
{ push($0) }
END {
    while (held > 0) { push(""); held-- }
    # An unterminated block is kept as it was rather than dropped.
    if (skip != "") {
        if (blank_before) push("")
        for (i = 1; i <= n; i++) push(buf[i])
    }
    if (!done && has_block) {
        if (m > 0 && out[m] != "") push("")
        emit(0)
    }
    for (i = 1; i <= m; i++) print out[i]
}' conf/local.conf > "$QCT_CACHE_CONF" || {
    rm -f "$QCT_CACHE_BLOCK" "$QCT_CACHE_CONF"
    echo "error: failed to update conf/local.conf" >&2
    return 1
}
# Rewrite only on change: an unchanged local.conf does not trigger a reparse.
if ! cmp -s "$QCT_CACHE_CONF" conf/local.conf; then
    cat "$QCT_CACHE_CONF" > conf/local.conf
fi
rm -f "$QCT_CACHE_BLOCK" "$QCT_CACHE_CONF"

# Seed private mirrors and download links from the share, or drop the ones
# that depended on it once it is gone. Neither step can fail the setup:
# BitBake fetches whatever is not in DL_DIR.
if [ -z "$QCT_SHARED_REASON" ]; then
    bash "$QCT_LAYER_DIR/scripts/imx91-cache-seed.sh" \
        "$QCT_SHARED_CACHE" "$QCT_BSP_DIR/downloads" ||
        echo "warning: seeding from $QCT_SHARED_CACHE failed; BitBake fetches what is missing" >&2
elif [ -d "$QCT_BSP_DIR/downloads" ]; then
    bash "$QCT_LAYER_DIR/scripts/imx91-cache-seed.sh" --release \
        "$QCT_SHARED_CACHE" "$QCT_BSP_DIR/downloads"
fi
unset QCT_SHARED_CACHE QCT_SHARED_REASON QCT_CACHE_BEGIN QCT_CACHE_END \
    QCT_CACHE_BLOCK QCT_CACHE_CONF

if [ ! -e "$QCT_BSP_DIR/build.sh" ] || [ -L "$QCT_BSP_DIR/build.sh" ]; then
    ln -sfn "$QCT_LAYER_DIR/scripts/build.sh" "$QCT_BSP_DIR/build.sh" || return 1
fi

echo "Quectel SRG091X setup complete: $QCT_LAYER_DIR"
