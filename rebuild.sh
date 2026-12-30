#!/bin/zsh
# Tests the engine and rebuilds every app that uses it. Stops at the first failure.
#   rebuild.sh [app...]                      test and build only: nothing is published or installed
#   rebuild.sh --update [app...]             say what will be published and installed, ask, build all, then do it
#   rebuild.sh --update --dry-run [app...]   only say it, and what is still in the way
set -u
setopt pipe_fail

# One line per app: name | folder, seen from apps/ | how it is updated (publish, release, branded, iphone, ipad or mac; see `update`).
# redtv-tv is JellyTV with the branding folder, versions and releases of its own project.
# RedHUD is first: its publish script stops if it can't get the feed token, before anything else has gone out.
APPS=(
  'redhud       | RedHUD/android | publish'
  'kiku-android | Kiku/android   | release'
  'kiku-iphone  | Kiku/ios       | iphone'
  'redtv-ipad   | RedTV/ios      | ipad'
  'redtv-mac    | RedTV/mac      | mac'
  'jellytv      | ../tv/JellyTV  | release'
  'redtv-tv     | ../tv/JellyTV  | branded'
)

HERE=${0:A:h} ROOT=${0:A:h:h}
RELEASE=$ROOT/../redserver/redserver/scripts/release.sh
RENEW="$HOME/Library/Application Support/AppRenew"
MAC="/Applications/ReD TV.app"
BRANDED=$ROOT/../tv/ReD-TV
export JAVA_HOME=${JAVA_HOME:-"/Applications/Android Studio.app/Contents/jbr/Contents/Home"}
export ANDROID_HOME=${ANDROID_HOME:-$HOME/Library/Android/sdk}

update= dry=; typeset -a names picked; typeset -A folder way state
for a in "$@"; do case $a in --update) update=1 ;; --dry-run) dry=1 ;; -*) sed -n '2,5p' "$0"; exit 1 ;; *) picked+=$a ;; esac; done
[[ -n $dry && -z $update ]] && { echo "--dry-run goes with --update."; exit 1 }
for line in $APPS; do
  parts=(${(s:|:)${line// /}}); names+=$parts[1]; folder[$parts[1]]=$parts[2]; way[$parts[1]]=$parts[3]
done
for a in $picked; do [[ -n ${folder[$a]:-} ]] || { echo "No app called $a. There are: $names"; exit 1 }; done
(( $#picked )) || picked=($names)

# The git project an app is released from.
repo() { if [[ $way[$1] == branded ]]; then print -r -- ${BRANDED:A}; else git -C $ROOT/$folder[$1] rev-parse --show-toplevel; fi }
project() { print -r -- $ROOT/$folder[$1]/*.xcodeproj(:t:r) }
version() {
  if [[ -f $ROOT/$folder[$1]/gradlew ]]; then sed -n 's/.*versionName = "\(.*\)"/\1/p' $ROOT/$folder[$1]/app/build.gradle.kts
  else grep -o 'MARKETING_VERSION = [^;]*' $ROOT/$folder[$1]/*.xcodeproj/project.pbxproj | head -1 | sed 's/.* = //'; fi
}
engine=$(sed -n 's/.*version = "\(.*\)"/\1/p' $HERE/ios/Sources/Version.swift)
[[ -n $engine ]] || { echo "No version in ios/Sources/Version.swift."; exit 1 }
# Whether the engine is exactly the one tagged with its version. Texts and this script may differ.
tagged() { git -C $HERE diff --quiet v$engine -- Package.swift ios android 2>/dev/null && [[ -z $(git -C $HERE status --porcelain) ]] }

plan() {
  local a v repo; problems=()
  [[ $(git -C $HERE branch --show-current) == main ]] || problems+="The engine is not on main."
  tagged || problems+="The engine is not the tagged $engine: raise the version in ios/Sources/Version.swift, commit, and run git tag v<version>."
  echo "With engine $engine, this will:"
  for a in $picked; do
    v=$(version $a) repo=$(repo $a)
    case $way[$a] in
      publish) echo "- $a $v: publish to the home server for the tablet's own updater, and install on the tablet if it is connected" ;;
      release|branded) echo "- $a $v: push ${repo:t} to GitHub, make release v$v there with the APK, and publish it where the app looks for updates" ;;
      iphone|ipad) echo "- $a $v: install on the $way[$a] with renew, which keeps its own copy of the app and of the engine" ;;
      mac) echo "- $a $v: replace $MAC"; pgrep -qf "$MAC/" && problems+="$a: ReD TV is open on this Mac; close it." ;;
    esac
    [[ -z $(git -C $repo status --porcelain) ]] || problems+="$a: ${repo:t} has uncommitted changes."
    [[ $(git -C $repo branch --show-current) == main ]] || problems+="$a: ${repo:t} is not on main."
    [[ $way[$a] != branded || -z $(git -C $ROOT/$folder[$a] status --porcelain) ]] || problems+="$a: JellyTV, which it is built from, has uncommitted changes."
    if [[ $way[$a] == (publish|release|branded) ]]; then
      grep -qF "## [$v]" $repo/CHANGELOG.md || problems+="$a: CHANGELOG.md has no section for $v."
      git -C $repo ls-remote --exit-code --tags origin refs/tags/v$v >/dev/null 2>&1
      case $? in 0) problems+="$a: $v is already released, so nobody would be offered this build. Raise its version." ;; 2) ;; *) problems+="$a: can't ask GitHub which versions are released." ;; esac
    fi
  done
  (( ! $#problems )) || { echo "\nIn the way:"; print -rl -- "- "$^problems; return 1 }
}

summary() { echo "\nEngine $engine$(tagged || echo ' (changed since its tag)')"; for a in $picked; do printf '  %-13s %-11s %s\n' $a "$(version $a)" "$state[$a]"; done }
# Runs a step quietly. If it fails, shows why and stops everything.
step() {
  local what=$1 log=$LOGS/${1// /-}.log; shift
  echo "$what..."
  "$@" > $log 2>&1 && return
  echo "\nSTOPPED: $what failed. Full log: $log"
  grep -E 'error:|^e: |FAILED|Error|failed' $log | head -15 || tail -15 $log
  exit 1
}

engine_android() { cd $HERE/android && ./gradlew -q testDebugUnitTest }
engine_apple() { sh $HERE/ios/Tests/run.sh && cd $HERE && swift test }
build() {
  cd $ROOT/$folder[$1] || return 1
  if [[ -f gradlew ]]; then
    # Kept apart, because JellyTV and ReD TV are built in the same place and ReD TV's private addresses must never be in JellyTV's release.
    ./gradlew -q assembleRelease ${${(M)way[$1]:#branded}:+-Pbranding=$BRANDED/branding} && cp app/build/outputs/apk/release/app-release.apk $LOGS/$1.apk; return
  fi
  local to='generic/platform=iOS Simulator'; [[ $way[$1] == mac ]] && to='generic/platform=macOS'
  xcodebuild -quiet -project $(project $1).xcodeproj -scheme $(project $1) -configuration Release -destination $to CODE_SIGNING_ALLOWED=NO build
}

# renew builds from its own copy of the app, which looks for the engine beside it. If the install fails, the engine that belongs to the installed app goes back.
renewed() {
  local root=$RENEW app=$(project $1); local -a on; [[ $way[$1] == ipad ]] && { root+=/ipad; on=(ipad) }
  local copy=$root/apps/KikuEngine
  rm -rf $copy.old; [[ ! -d $copy ]] || mv $copy $copy.old || return 1
  rsync -a --exclude .git --exclude .build --exclude android $HERE/ $copy/ && $RENEW/renew $on install $app $ROOT/$folder[$1] && { rm -rf $copy.old; return }
  rm -rf $copy; [[ ! -d $copy.old ]] || mv $copy.old $copy
  return 1
}
# Signed, and built from a copy outside Downloads: signing fails on the marks macOS puts on files in there.
mac() {
  local at=$LOGS/mac app=$(project $1); mkdir -p $at
  rsync -a --exclude .git --exclude .build --exclude android $HERE $ROOT/${folder[$1]%%/*} $at/ &&
    xcodebuild -quiet -project $at/$folder[$1]/$app.xcodeproj -scheme $app -configuration Release -derivedDataPath $at/out -allowProvisioningUpdates build && ! pgrep -qf "$MAC/" &&
    ditto "$at/out/Build/Products/Release/${MAC:t}" $MAC.new && rm -rf $MAC && mv $MAC.new $MAC && rm -rf $at
}
update() {
  local repo=$(repo $1)
  case $way[$1] in
    publish) $repo/publish.sh ;;
    release|branded) $RELEASE $repo $(version $1) $LOGS/$1.apk ;;
    iphone|ipad) renewed $1 ;;
    mac) mac $1 ;;
  esac
}

if [[ -n $update ]]; then
  plan || exit 1
  [[ -z $dry ]] || { echo "\nDry run: nothing was built, published or installed."; exit }
  read -q "?Go ahead? [y/N] " || { echo "\nNothing was done."; exit 1 }; echo
fi

LOGS=$(mktemp -d)
for a in $picked; do state[$a]='not built'; done
trap summary EXIT
step "Engine tests Android" engine_android
step "Engine tests Apple" engine_apple
for a in $picked; do state[$a]=FAILED; step "Build $a" build $a; state[$a]=built; done
[[ -n $update ]] || exit 0
for a in $picked; do state[$a]="built, update FAILED"; step "Update $a" update $a; tail -1 $LOGS/Update-$a.log; state[$a]=updated; done
