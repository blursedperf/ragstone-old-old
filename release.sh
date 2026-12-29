#!/bin/zsh
# Makes build/release/Ragstone-<version>-Mac.dmg, to put on GitHub: ./release.sh 0.1.0-alpha.1
# It is signed without a name, so that nothing in it says who built it, and checked before it is packed. Uses no network.
set -euo pipefail
cd "${0:A:h}"
fail() { print "FAIL: $1"; exit 1 }
version=${1:?which version, such as 0.1.0-alpha.1}
[[ $(plutil -extract CFBundleShortVersionString raw Resources/Info.plist) == ${version%%-*} ]] || fail "Info.plist has another version"
[[ -z $(git status --porcelain) ]] || fail "there are changes that are not committed"

SIGN_ID=- ./build.sh
out=build/release name=Ragstone-$version-Mac
rm -rf $out && mkdir -p $out/check
cp -R build/Ragstone.app $out/
app=$out/Ragstone.app

signed=$(codesign -dvv $app 2>&1)
[[ $signed == *"Signature=adhoc"* && $signed == *"TeamIdentifier=not set"* && $signed != *Authority* ]] || fail "signed with a name"
! grep -raqiE "/Users/|$(id -un)" $app || fail "names whoever built it"

# A disk image, with Applications beside the app to drag it to.
mkdir $out/disk
ditto --norsrc --noextattr $app $out/disk/Ragstone.app
ln -s /Applications $out/disk/Applications
hdiutil create -quiet -volname Ragstone -fs HFS+ -format UDZO -srcfolder $out/disk $out/$name.dmg

# What people will get out of it is what was put in.
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint $out/check $out/$name.dmg
trap 'hdiutil detach -quiet $out/check || true' EXIT
codesign --verify --deep --strict $out/check/Ragstone.app || fail "does not survive being packed"
diff -r $app $out/check/Ragstone.app || fail "unpacks differently"
[[ $(readlink $out/check/Applications) == /Applications ]] || fail "nowhere to drag it to"
! grep -raqiE "/Users/|$(id -un)" $out/check --exclude-dir=Applications || fail "names whoever built it"
hdiutil detach -quiet $out/check
trap - EXIT
rm -rf $out/check $out/disk
(cd $out && shasum -a 256 $name.dmg | tee $name.dmg.sha256)
