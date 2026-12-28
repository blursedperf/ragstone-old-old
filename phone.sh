#!/bin/zsh
# The iPhone app in a simulator of its own, called "Ragstone tests". Uses no network.
#   ./phone.sh test    builds it with its tests and runs them; pictures go to build/phone/shots
#   ./phone.sh run     builds it as it will be, and opens it in the Simulator
#   ./phone.sh touch   scrolls and taps in it with real touches, through Xcode
# To put it on a phone, open Phone/Ragstone.xcodeproj.
set -euo pipefail
cd "${0:A:h}"
what=${1:-test}
out=$PWD/build/phone; app=$out/$what/Ragstone.app; id=local.ragstone.$what

device=$(xcrun simctl list devices available | awk -F '[()]' '/^ *Ragstone tests \(/ {print $2; exit}')
[[ -n $device ]] || device=$(xcrun simctl create "Ragstone tests" "iPhone 17 Pro")
if [[ $what == touch ]]; then
  xcodebuild test -project Phone/Ragstone.xcodeproj -scheme Touch -destination id=$device -derivedDataPath build/xcode 2>&1 | grep -E "error:|Test Case|TEST"
  exit
fi

rm -rf $app $out/shots; mkdir -p $app $out/shots
own=(); [[ $what == test ]] && own=(-D TESTS Tests/check.swift Tests/phone/*.swift)

xcrun swiftc -O -wmo -num-threads 4 -swift-version 5 -module-name Ragstone \
  -sdk $(xcrun --sdk iphonesimulator --show-sdk-path) -target $(uname -m)-apple-ios18.0-simulator \
  $own Sources/Core/*.swift Sources/Shared/*.swift Sources/Phone/*.swift -o $app/Ragstone
sed "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/$id/" Phone/Info.plist > $app/Info.plist
cp -R Resources/Themes $app/
codesign --force --sign - --timestamp=none $app 2>/dev/null

xcrun simctl bootstatus $device -b > /dev/null
xcrun simctl install $device $app
if [[ $what == run ]]; then
  open -a Simulator --args -CurrentDeviceUDID $device
  xcrun simctl launch $device $id
  exit
fi

net=$(nm -u $app/Ragstone | grep -E 'NSURLSession|NSURLConnection|WKWebView|_nw_|CFNetwork|_socket$|_connect$|getaddrinfo|SFSafari' || true)
[[ -z $net ]] || { print "FAIL: uses network code: $net"; exit 1 }

# The app asks for a picture by making a file with its name, and waits for the file to go.
( while true; do
    for want in $out/shots/*.want(N); do
      xcrun simctl io $device screenshot --type=png ${want%.want}.png > /dev/null 2>&1; rm -f $want
    done
    sleep 0.1
  done ) & shots=$!
trap "kill $shots 2>/dev/null" EXIT
SIMCTL_CHILD_OUT=$out/shots xcrun simctl launch --console-pty --terminate-running-process $device $id 2>&1 | grep -E "FAIL|passed|failed|rror" > $out/log & run=$!
( sleep 100; kill $run 2>/dev/null ) & limit=$!
wait $run || true
kill $limit 2>/dev/null || true
xcrun simctl terminate $device $id 2>/dev/null || true
cat $out/log
grep -q "all passed" $out/log
