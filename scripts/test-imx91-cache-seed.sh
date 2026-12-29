#!/bin/bash
set -e

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
seed=$script_dir/imx91-cache-seed.sh
tmp=$(mktemp -d)
trap 'chmod -R u+rwx "$tmp" 2>/dev/null; rm -rf "$tmp"' EXIT
cache=$tmp/cache
dest=$tmp/downloads
mkdir -p "$cache"/{downloads,git2,sstate} "$dest" "$tmp/source"
mkdir -p "$cache/downloads/uninative/checksum"
printf 'baseline\n' > "$cache/downloads/source.tar.gz"
printf 'stamp\n' > "$cache/downloads/source.tar.gz.done"
printf 'uninative\n' > "$cache/downloads/uninative/checksum/loader.tar.xz"
printf 'stamp\n' > "$cache/downloads/uninative/checksum/loader.tar.xz.done"
printf 'baseline\n' > "$cache/downloads/existing.tar.gz"
printf 'stamp\n' > "$cache/downloads/existing.tar.gz.done"
printf 'local\n' > "$dest/existing.tar.gz"

git -C "$tmp/source" init -q
git -C "$tmp/source" config user.name Test
git -C "$tmp/source" config user.email test@example.invalid
printf 'content\n' > "$tmp/source/file"
git -C "$tmp/source" add file
git -C "$tmp/source" commit -qm fixture
git clone -q --mirror "$tmp/source" "$cache/git2/example.git"
printf 'git-stamp\n' > "$cache/git2/example.git.done"
head=$(git -C "$tmp/source" rev-parse HEAD)

bash "$seed" "$cache" "$dest"
test -L "$dest/source.tar.gz"
test "$(cat "$dest/source.tar.gz")" = baseline
test ! -L "$dest/source.tar.gz.done"
test "$(cat "$dest/source.tar.gz.done")" = stamp
test "$(cat "$dest/existing.tar.gz")" = local
test ! -e "$dest/existing.tar.gz.done"
test -L "$dest/uninative/checksum/loader.tar.xz"
test ! -L "$dest/uninative/checksum/loader.tar.xz.done"
test "$(cat "$dest/uninative/checksum/loader.tar.xz.done")" = stamp
test "$(cat "$dest/git2/example.git/objects/info/alternates")" = "$cache/git2/example.git/objects"
test ! -L "$dest/git2/example.git.done"
test "$(cat "$dest/git2/example.git.done")" = git-stamp
test "$(git -C "$dest/git2/example.git" rev-parse HEAD)" = "$head"
test "$(bash "$seed" "$cache" "$dest")" = \
    "i.MX91 cache: seeding $dest from $cache
i.MX91 cache: linked 0 downloads and seeded 0 private Git mirrors"

# An existing mirror keeps its state; its stamp is BitBake's business.
rm "$dest/git2/example.git.done"
bash "$seed" "$cache" "$dest" > "$tmp/log"
test ! -e "$dest/git2/example.git.done"

# Stamps must be local files because BitBake rewrites them.
ln -s "$cache/git2/example.git.done" "$dest/git2/example.git.done"
rm "$dest/source.tar.gz.done"
ln -s "$cache/downloads/source.tar.gz.done" "$dest/source.tar.gz.done"
bash "$seed" "$cache" "$dest" > "$tmp/log"
test ! -e "$dest/git2/example.git.done"
test ! -L "$dest/source.tar.gz.done"
test "$(cat "$dest/source.tar.gz.done")" = stamp

# A dangling link is replaced by a fresh one.
rm "$dest/source.tar.gz"
ln -s "$tmp/missing" "$dest/source.tar.gz"
bash "$seed" "$cache" "$dest" > "$tmp/log"
test "$(readlink "$dest/source.tar.gz")" = "$cache/downloads/source.tar.gz"
test "$(cat "$dest/source.tar.gz.done")" = stamp

# A mirror whose shared objects are gone is cloned again.
printf '/nonexistent/objects\n' > "$dest/git2/example.git/objects/info/alternates"
bash "$seed" "$cache" "$dest" > "$tmp/log"
grep -q 'seeded 1 private Git mirrors, dropped 1 mirror(s) with unreachable shared objects' "$tmp/log"
test "$(git -C "$dest/git2/example.git" rev-parse HEAD)" = "$head"

# Entries that cannot be seeded are reported and left to BitBake.
git init -q --bare "$cache/git2/invalid.git"
printf 'not a repository\n' > "$dest/git2/invalid.git"
bash "$seed" "$cache" "$dest" > "$tmp/log" 2>&1
grep -q 'not a bare Git repository, left to BitBake' "$tmp/log"
test "$(cat "$dest/git2/invalid.git")" = 'not a repository'
rm "$dest/git2/invalid.git"
if [ "$(id -u)" != 0 ]; then
    git init -q --bare "$cache/git2/private.git"
    chmod 000 "$cache/git2/private.git"
    bash "$seed" "$cache" "$dest" > "$tmp/log" 2>&1
    grep -q "cannot read $cache/git2/private.git" "$tmp/log"
    test ! -e "$dest/git2/private.git"
    chmod 755 "$cache/git2/private.git"
fi

# Releasing a missing share drops only what depended on it.
ln -s "$tmp/elsewhere" "$dest/foreign.tar.gz"
bash "$seed" --release "$cache" "$dest" > "$tmp/log"
test ! -s "$tmp/log"
mv "$cache" "$tmp/moved"
bash "$seed" --release "$cache" "$dest" > "$tmp/log"
grep -q 'dropped 2 download link(s) and 2 Git mirror(s)' "$tmp/log"
test ! -e "$dest/source.tar.gz" && test ! -L "$dest/source.tar.gz"
test ! -e "$dest/source.tar.gz.done"
test ! -e "$dest/uninative/checksum/loader.tar.xz.done"
test ! -e "$dest/git2/example.git" && test ! -e "$dest/git2/example.git.done"
test "$(cat "$dest/existing.tar.gz")" = local
test -L "$dest/foreign.tar.gz"
mv "$tmp/moved" "$cache"

rmdir "$cache/sstate"
if bash "$seed" "$cache" "$dest" > "$tmp/log" 2>&1; then
    echo "error: incomplete shared cache was accepted" >&2
    exit 1
fi
grep -q 'shared cache is missing' "$tmp/log"
echo "i.MX91 cache seed tests passed"
