#!/bin/zsh
# Tries what a push sets off, and an update by hand, with made-up apps, a made-up GitHub and nothing installed.  ./hooks/test.sh
set -eu
here=${0:A:h:h} W=$(mktemp -d); W=${W:A}; trap 'rm -rf $W' EXIT
export HOME=$W/home GIT_AUTHOR_NAME=T GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=T GIT_COMMITTER_EMAIL=t@t PATH=$W/bin:$PATH OUT=$W/out FAIL=
mkdir -p $W/bin $HOME/Library/Logs "$HOME/Library/Application Support/AppRenew" $W/redserver/redserver/scripts $W/hub; : > $OUT
stub() { mkdir -p ${1:h}; print -r -- "#!/bin/zsh"$'\n'"$2" > $1; chmod +x $1 }
stub $W/bin/osascript 'print -r -- "told: ${@[-1]}" >> $OUT'
stub $W/bin/swift ''; stub $W/bin/xcodebuild ''; stub $W/bin/pgrep 'exit 1'
stub "$HOME/Library/Application Support/AppRenew/renew" '[[ $FAIL == *${1}* ]] && exit 1; print -r -- "renew $*" >> $OUT'
stub $W/redserver/redserver/scripts/release.sh 'cd $1; [[ -z $(git status --porcelain) ]] || exit 1; git push -q origin HEAD; print -r -- "release ${1:t} $2" >> $OUT'
project() { # folder, its files
  git -C $1 init -q -b main; git -C $1 add -A; git -C $1 commit -qm one; git init -q --bare $W/hub/${1:t}; git -C $1 remote add origin $W/hub/${1:t}; git -C $1 push -q origin main 2>/dev/null; git -C $1 fetch -q; }
android() { mkdir -p $1/app/build/outputs/apk/release; print 'build' > $1/.gitignore; print "  versionCode = 7\n  versionName = \"$2\"" > $1/app/build.gradle.kts; : > $1/app/build/outputs/apk/release/app-release.apk; stub $1/gradlew '[[ $FAIL != edit ]] || print mine >> ../CHANGELOG.md; [[ -z $FAIL || $FAIL == ipad ]]' }
log() { print "# Changelog\n\n## [Unreleased]\n\n### Fixed\n- Waiting line\n\n## [$2] - 2026-01-01\n- Old" > $1/CHANGELOG.md }
A=$W/apps E=$W/apps/KikuEngine
mkdir -p $E/ios/Sources $E/ios/Tests $E/android $E/hooks; cp $here/rebuild.sh $E; cp $here/hooks/reference-transaction $E/hooks; : > $E/Package.swift; : > $E/ios/Tests/run.sh; stub $E/android/gradlew ''; print 'let version = "1.0.0"' > $E/ios/Sources/Version.swift; project $E
android $A/RedHUD/android 2.6-native; log $A/RedHUD 2.6-native; stub $A/RedHUD/publish.sh 'print "publish RedHUD" >> $OUT'; project $A/RedHUD
android $A/Kiku/android 2.11.1; log $A/Kiku 2.11.3; print '\n## [2.11.1]' >> $A/Kiku/CHANGELOG.md; mkdir -p $A/Kiku/ios/Kiku.xcodeproj; print 'MARKETING_VERSION = 2.11.3;' > $A/Kiku/ios/Kiku.xcodeproj/project.pbxproj; project $A/Kiku
mkdir -p $A/RedTV/{ios,mac}/RedTV.xcodeproj; for d in ios mac; do print 'MARKETING_VERSION = 1.4.0;' > $A/RedTV/$d/RedTV.xcodeproj/project.pbxproj; done; project $A/RedTV
android $W/tv/JellyTV 1.6.0; log $W/tv/JellyTV 1.6.0; project $W/tv/JellyTV; mkdir -p $W/tv/ReD-TV; log $W/tv/ReD-TV 1.6.0; project $W/tv/ReD-TV
sed -i '' "/redtv-mac /d" $E/rebuild.sh; git -C $E commit -qam 'no Mac app here'
cd $E; git config core.hooksPath hooks
waited() { local n=0; until [[ -f $DONE ]] && grep -q "$1" $OUT || (( n++ > 100 )); do sleep .1; done; grep -q "$1" $OUT || fail "never heard: $1" }
fail() { echo "FAILED: $1"; cat $OUT $HOME/Library/Logs/KikuEngine.log; exit 1 }
is() { [[ $1 == $2 ]] || fail "$3: '$1' instead of '$2'" }
DONE=$OUT

# A tag that says nothing: nothing goes out.
git tag v1.0.0; git push -q origin main v1.0.0; waited 'told: Nothing was updated'; is "$(grep -vc told $OUT || true)" 0 'no update without words'
# A failing build: nothing goes out, and the versions are as they were.
release() { : > $OUT; print "let version = \"$1\"" > ios/Sources/Version.swift; git commit -qam "$1"; git tag -a v$1 -m "- It sings"; git push -q origin main v$1 }
FAIL=build; release 1.1.0; waited 'build or test failed'; is "$(grep -vc told $OUT || true)" 0 'no update after a failure'
for r in $A/{RedHUD,Kiku} $W/tv/{JellyTV,ReD-TV}; do is "$(git -C $r status --porcelain)" '' "$r is clean"; done
# Someone who edits an app while it is being built keeps their work.
FAIL=edit; release 1.1.1; waited 'build or test failed'; grep -q mine $A/RedHUD/CHANGELOG.md || fail 'an edit was thrown away'; git -C $A/RedHUD checkout -q .
# A good one, with the iPad asleep and work in Kiku that isn't pushed.
git -C $A/Kiku commit -q --allow-empty -m 'not yet'; FAIL=ipad; release 1.2.0; waited 'told: Updated'
is "$(grep -v told $OUT | tr '\n' ';')" 'publish RedHUD;release JellyTV 1.6.1;release ReD-TV 1.6.1;' 'what went out'
grep -q 'redtv-ipad: the update failed' $OUT && grep -q 'kiku-android: Kiku has commits' $OUT || fail 'what is left is not told'
is "$(git -C $A/Kiku rev-parse HEAD)" "$(git -C $A/Kiku log --format=%H -1 --grep='not yet')" 'Kiku is left alone'
is "$(sed -n 's/.*versionName = //p' $A/RedHUD/android/app/build.gradle.kts)" '"2.6.1-native"' 'RedHUD version'; grep -q 'versionCode = 8' $W/tv/JellyTV/app/build.gradle.kts || fail versionCode
is "$(sed -n 3,12p $W/tv/ReD-TV/CHANGELOG.md | sed 's/ - 2.*//')" $'## [Unreleased]\n\n## [1.6.1]\n### Changed\n- Music engine 1.2.0\n- It sings\n\n### Fixed\n- Waiting line' 'ReD TV changelog'
is "$(git -C $W/hub/JellyTV log --format=%s main | tr '\n' ';')" 'Merge feature/engine;Music engine 1.2.0;one;' 'JellyTV history'
for r in $A/RedHUD $W/tv/{JellyTV,ReD-TV}; do is "$(git -C $r status --porcelain)$(git -C $r rev-list origin/main..main)" '' "$r is clean and pushed"; done
# Once the rest is ready, any push brings only what was left.
git -C $A/Kiku push -q origin main; : > $OUT; FAIL=; git commit -q --allow-empty -m words; git push -q origin main; waited 'told: Updated'
is "$(grep -v told $OUT | sed 's#/.*##' | tr '\n' ';')" 'release Kiku 2.11.4;renew install Kiku ;renew ipad install RedTV ;' 'the rest'
# By hand: only what is out already gets a higher version, and ReD TV, which shares JellyTV's, follows.
git -C $W/hub/JellyTV tag v1.6.1 main; : > $OUT
hand() { expect -c 'set timeout 30' -c "spawn ./rebuild.sh --update redhud jellytv redtv-tv" -c "expect {Go ahead?} {send $1} eof {}" -c 'expect eof' > $W/hand }
hand n; is "$(cat $OUT)" '' 'no is no'; is "$(git -C $W/tv/JellyTV status --porcelain)" '' 'nothing raised after a no'
grep -q 'jellytv 1.6.1 > 1.6.2' $W/hand && grep -q 'redhud 2.6.1-native:' $W/hand || { cat $W/hand; fail 'what it says first' }
FAIL=build; hand y; is "$(cat $OUT)$(git -C $W/tv/JellyTV status --porcelain)" '' 'a failed build by hand leaves nothing'
FAIL=; hand y; is "$(tr '\n' ';' < $OUT)" 'publish RedHUD;release JellyTV 1.6.2;release ReD-TV 1.6.2;' 'by hand'
for r in $A/RedHUD $W/tv/{JellyTV,ReD-TV}; do is "$(git -C $r status --porcelain)" '' "$r is clean"; done
sed -i '' 's/^## .Unreleased.$/&\n\n### Fixed\n- New line/' $A/RedHUD/CHANGELOG.md; git -C $A/RedHUD commit -qam line; hand n; grep -q 'redhud 2.6.1-native > 2.6.2-native' $W/hand || { cat $W/hand; fail 'a waiting line needs a version' }
echo 'All good.'
