#!/bin/zsh
# Runs every check, or only the parts named: core, ui, app, phone. Parts run side by side.
# Pictures of the window go to build/test/ui-*.
set -euo pipefail
cd "${0:A:h}"
out=$PWD/build/test
mkdir -p $out
flags=(-swift-version 5 -target $(uname -m)-apple-macos15.0)
fail() { print "FAIL: $1"; exit 1 }

core() {
xcrun swiftc -O $flags Tests/check.swift Tests/core/*.swift Sources/Core/*.swift -o $out/core
$out/core $out
}

ui() {
xcrun swiftc -O -wmo -num-threads 4 $flags Tests/check.swift Tests/samples.swift Tests/ui/*.swift Sources/Core/*.swift Sources/Shared/*.swift Sources/App/*.swift -o $out/ui-tests
local names=(notes media tabs tabkeys coffers links renames themes shortcuts drawbridge slabs propertyslab tasks daily planner month tables marks slash properties templates pointer looseleaf database board bases menus dialogs citations footnotes window panes) running=() bad=0 i
for i in $names; do $out/ui-tests $out $i & running+=($!); done
for i in {1..$#names}; do wait $running[i] || { print "FAIL: ui $names[i]"; bad=1 }; done
return $bad
}

app() {
./build.sh
local app=build/Ragstone.app; local bin=$app/Contents/MacOS/Ragstone

# The same entitlements on a program that tries to break out.
cat > $out/probe.plist <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.ragstone.probe</string><key>CFBundleName</key><string>probe</string></dict></plist>
P
xcrun swiftc $flags Tests/check.swift Tests/samples.swift Tests/probe/main.swift Sources/Core/*.swift -o $out/probe \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker $out/probe.plist
codesign --force --options runtime --timestamp=none --entitlements Resources/Ragstone.entitlements \
  --sign "$(security find-identity -v -p codesigning | awk '/^ *1\)/ {print $2}' | grep . || print -- -)" $out/probe 2>/dev/null
$out/probe

# The app that ships.
ents=$(codesign -d --entitlements - --xml $app 2>/dev/null | plutil -convert json -o - -)
[[ $ents == *'"com.apple.security.app-sandbox":true'* ]] || fail "not sandboxed"
[[ $ents != *security.network* ]] || fail "has a network entitlement"
[[ $ents != *get-task-allow* && $ents != *security.cs.* ]] || fail "hardened runtime is weakened"
[[ $(codesign -dv $app 2>&1) == *runtime* ]] || fail "no hardened runtime"
other=$(otool -L $bin | tail -n +2 | awk '{print $1}' | grep -vE '^(/usr/lib/|/System/Library/)' || true)
[[ -z $other ]] || fail "links non-system code: $other"
net=$(nm -u $bin | grep -E 'NSURLSession|NSURLConnection|WKWebView|_nw_|CFNetwork|_socket$|_connect$|getaddrinfo' || true)
[[ -z $net ]] || fail "uses network code: $net"
print "app bundle: all passed"
}

phone() { ./phone.sh test 2>&1 | grep -E "FAIL|passed|failed"; }

# Files stay short enough to read in one sitting. Split one by what its parts do.
long=$(wc -l Sources/**/*.swift Tests/**/*.swift | awk '$2 != "total" && $1 > 300')
[[ -z $long ]] || fail "over 300 lines: $long"

parts=($@)
(( $# )) || parts=(core ui app phone)
pids=()
for part in $parts; do
  [[ $part == (core|ui|app|phone) ]] || fail "no such part: $part"
  ( set -e; $part ) & pids+=($!)
done
bad=0
for pid in $pids; do wait $pid || bad=1; done
exit $bad
