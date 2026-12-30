#!/bin/sh
# Offline end-to-end test of the actual executable and the piped installer.
set -eu
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
export HOME="$home" PATH="$home/bin:$PATH"
mkdir -p "$home/bin" "$home/payload"
exe=$home/.local/bin/mose
version=$(awk -F '"' '/^    version:/ {print $2}' package.blood)
[ "$(./mose --version)" = "mose $version" ]
[ "$(./mose --version --json)" = "{\"version\":\"$version\"}" ]
case $(uname -sm) in
    'Darwin arm64') platform=macos-arm64 ;;
    'Linux x86_64') platform=linux-x86_64 ;;
    'Linux aarch64'|'Linux arm64') platform=linux-arm64 ;;
    *) exit 1 ;;
esac
asset=mose-$platform.tar.gz
export asset
cat > "$home/bin/curl" <<'SH'
#!/bin/sh
set -eu
out=''
while [ "$#" -gt 1 ]; do
    if [ "$1" = -o ]; then shift; out=$1; fi
    shift
done
base=https://github.com/moseoh/mose/releases
case $1 in
    "$base/latest") printf '%s/tag/v%s' "$base" "$wanted" ;;
    "$base/download/v$wanted/SHA256SUMS.txt") cp "$HOME/sums" "$out" ;;
    "$base/download/v$wanted/$asset") cp "$HOME/$asset" "$out" ;;
    *) exit 22 ;;
esac
SH
chmod +x "$home/bin/curl"
pack() {
    tar -czf "$home/$asset" -C "$home/payload" mose
    (cd "$home" && shasum -a 256 "$asset") > "$home/sums"
}
export wanted="$version"
cp ./mose "$home/payload/mose"
pack
sh < install.sh
cmp ./mose "$exe"
export wanted=999.10.0
"$exe" update --check --json | grep -F '"update_available":true'
if "$exe" update; then exit 1; fi # valid archive but wrong binary version
cmp ./mose "$exe"
printf '#!/bin/sh\necho "mose %s"\n' "$wanted" > "$home/payload/mose"
pack
printf 'bad  %s\n' "$asset" > "$home/sums"
if "$exe" update; then exit 1; fi
cmp ./mose "$exe"
if sh < install.sh; then exit 1; fi
cmp ./mose "$exe"
pack
"$exe" update --json | grep -F '"updated":true'
[ "$("$exe" --version)" = "mose $wanted" ]
