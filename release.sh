#!/bin/zsh
# Makes build/release/Ragstone-<version>.zip, to put on GitHub: ./release.sh 0.1.0-alpha.1
# It is signed without a name, so that nothing in it says who built it, and checked before it is packed. Uses no network.
set -euo pipefail
cd "${0:A:h}"
fail() { print "FAIL: $1"; exit 1 }
version=${1:?which version, such as 0.1.0-alpha.1}
[[ $(plutil -extract CFBundleShortVersionString raw Resources/Info.plist) == ${version%%-*} ]] || fail "Info.plist has another version"
[[ -z $(git status --porcelain) ]] || fail "there are changes that are not committed"

SIGN_ID=- ./build.sh
out=build/release name=Ragstone-$version
rm -rf $out && mkdir -p $out/check
cp -R build/Ragstone.app $out/
app=$out/Ragstone.app

signed=$(codesign -dvv $app 2>&1)
[[ $signed == *"Signature=adhoc"* && $signed == *"TeamIdentifier=not set"* && $signed != *Authority* ]] || fail "signed with a name"
! grep -raqiE "/Users/|$(id -un)" $app || fail "names whoever built it"

# Without the attributes macOS adds to files, which can say where they came from.
ditto -c -k --norsrc --noextattr --keepParent $app $out/$name.zip
ditto -x -k $out/$name.zip $out/check
codesign --verify --deep --strict $out/check/Ragstone.app || fail "does not survive being packed"
diff -r $app $out/check/Ragstone.app || fail "unpacks differently"
rm -rf $out/check
(cd $out && shasum -a 256 $name.zip | tee $name.zip.sha256)
