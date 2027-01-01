#!/bin/zsh
# Tests the engine and rebuilds every app that uses it. Stops at the first failure.
#   rebuild.sh [app...]                      test and build only: nothing is published or installed
#   rebuild.sh --update [app...]             say what will be published and installed, ask, build all, then do it. Raises the version of an Android app that needs it
#   rebuild.sh --update --dry-run [app...]   only say it, and what is still in the way
#   rebuild.sh --auto [--dry-run] [app...]   what runs after a push (see hooks/reference-transaction): the same without the question, for the
#                                            apps that don't have this engine yet. It leaves out an app with something in the way
#   rebuild.sh --release                     publish what that run held back, because its GitHub project is public. Asks first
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

update= dry= auto= release=; typeset -a names picked; typeset -A folder way state
for a in "$@"; do case $a in --update) update=1 ;; --dry-run) dry=1 ;; --auto) update=1 auto=1 ;; --release) release=1 ;; -*) sed -n '2,8p' "$0"; exit 1 ;; *) picked+=$a ;; esac; done
[[ -n $dry && -z $update ]] && { echo "--dry-run goes with --update or --auto."; exit 1 }
[[ -n $release ]] && (( $# > 1 )) && { echo "--release goes alone: it publishes everything that waits."; exit 1 }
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

# What a push brings to an app is noted here, so the next one only does the apps that are behind.
DONE=$HERE/.git/updated
# What is public waits here for --release: the app as it was built, its version and its commit.
HELD=$DONE/held
# Unless GitHub says it is private.
public() { [[ $(cd $(repo $1) && gh repo view --json visibility --jq .visibility 2>/dev/null) != PRIVATE ]] }
hold() {
  local d=$HELD/$1; rm -rf $d; mkdir -p $d || return 1
  [[ $way[$1] == publish ]] || cp $LOGS/$1.apk $d/ || return 1
  version $1 > $d/version && git -C $(repo $1) rev-parse main > $d/commit
}
# Whether the commits of this project that aren't pushed are only what waits there.
held() { cat $HELD/*/commit(N) /dev/null | grep -qx "$(git -C $1 rev-parse main)" }
behind() { [[ $(cat $DONE/$1 2>/dev/null) != $engine ]] }
# An Android app is only offered as an update with a higher version. This gives the next one, above everything in its changelog: 1.6.0 > 1.6.1, 2.6-native > 2.6.1-native.
# JellyTV and ReD TV have one version, so the second keeps what the first was raised to.
next() {
  local v=$(version $1) log=$(repo $1)/CHANGELOG.md top end; local -a n
  grep -qF "## [$v]" $log || { print -r -- $v; return }
  [[ $v == *-* ]] && end=-${v#*-}
  top=$({ print -r -- ${v%%-*}; sed -n 's/^## \[\([0-9][0-9.]*\).*/\1/p' $log } | sort -V | tail -1)
  n=(${(s:.:)top}); if (( $#n < 3 )); then n+=1; else (( n[3]++ )); fi
  print -r -- ${(j:.:)n}$end
}
released() { git -C $(repo $1) ls-remote --exit-code --tags origin refs/tags/v$(version $1) >/dev/null 2>&1 }
waiting() { sed -n '/^## \[Unreleased\]/,/^## \[[0-9]/p' $(repo $1)/CHANGELOG.md | grep -qv -e '^## ' -e '^$' }
# Whether an app needs a higher version: after a push always, so its changelog names the engine. By hand only if this version is out already, has no section yet, or lines wait under Unreleased.
due() { if [[ $way[$1] == (iphone|ipad|mac) ]]; then false; elif [[ -n $auto ]]; then ! raised $1; else ! grep -qF "## [$(version $1)]" $(repo $1)/CHANGELOG.md || waiting $1 || released $1; fi }
raised() { [[ $way[$1] == (iphone|ipad|mac) ]] || grep -qF -- "- Music engine $engine" $(repo $1)/CHANGELOG.md }
# What changed, in the words of the engine's tag.
notes() { [[ $(git -C $HERE cat-file -t v$engine 2>/dev/null) == tag ]] && git -C $HERE tag -l --format='%(contents)' v$engine | sed '/^$/d; s/^- //; s/^/- /' }
typeset -A wrote   # each file `raise` changed, and how it left it: nothing else in those projects is touched, as someone may be working there
raise() {
  local v=$(next $1) old=$(version $1) log=$(repo $1)/CHANGELOG.md gradle=$ROOT/$folder[$1]/app/build.gradle.kts
  # Lines waiting under Unreleased are in this build, so they come after these and belong to the new version.
  NEW="## [$v] - $(date +%F)"$'\n### Changed\n'"- Music engine $engine"$'\n'"$(notes)" perl -0pi -e 's/^## \[Unreleased\]\n/$&\n$ENV{NEW}\n/m' $log && raised $1 || return 1
  [[ $v == $old ]] || V=$v perl -pi -e 's/(versionCode = )(\d+)/$1.($2+1)/e; s/(versionName = ").*?"/$1$ENV{V}"/' $gradle
  local f; for f in ${log:A} ${gradle:A}; do git -C ${f:h} diff --quiet -- $f || wrote[$f]=$(cksum < $f); done
  [[ $(version $1) == $v ]]
}
back() { local f; for f in ${(k)wrote}; do [[ $(cksum < $f) == $wrote[$f] ]] && git -C ${f:h} checkout -q -- $f || echo "Left as it is, because it was edited meanwhile: $f"; done }
# Commits what `raise` changed: on feature/engine, merged into main. Without checking anything out, so the files stay as they were built.
keep() {
  local r t f p index; local -a files; for r in $(git -C $ROOT/$folder[$1] rev-parse --show-toplevel) $(repo $1); do
    files=(${(M)${(k)wrote}:#${r:A}/*}); (( $#files )) || continue
    p=$(git -C $r rev-parse main) index=$LOGS/index; [[ $(git -C $r symbolic-ref HEAD) == refs/heads/main ]] || return 1
    t=$(export GIT_INDEX_FILE=$index; git -C $r read-tree main && git -C $r add -- $files && git -C $r write-tree) || return 1
    f=$(git -C $r commit-tree $t -p $p -m "Music engine $engine") || return 1
    # A branch with work that isn't in main yet is left alone.
    if ! git -C $r show-ref -q --verify refs/heads/feature/engine || git -C $r merge-base --is-ancestor feature/engine main; then
      git -C $r update-ref refs/heads/feature/engine $f && f=$(git -C $r commit-tree $t -p $p -p $f -m "Merge feature/engine") || return 1
    fi
    git -C $r update-ref refs/heads/main $f $p && git -C $r add -- $files || return 1
    for f in $files; do unset "wrote[$f]"; done
  done
}

# What is in the way of updating an app.
inway() {
  local a=$1 v=$(version $1) repo=$(repo $1) r
  [[ $way[$a] != mac ]] || ! pgrep -qf "$MAC/" || echo "$a: ReD TV is open on this Mac; close it."
  [[ -z $(git -C $repo status --porcelain) ]] || echo "$a: ${repo:t} has uncommitted changes."
  [[ $(git -C $repo branch --show-current) == main ]] || echo "$a: ${repo:t} is not on main."
  [[ $way[$a] != branded || -z $(git -C $ROOT/$folder[$a] status --porcelain) ]] || echo "$a: JellyTV, which it is built from, has uncommitted changes."
  if [[ -n $auto ]]; then
    # Work that waits for a yes must not go out along with the engine.
    local -aU both; both=($repo $(git -C $ROOT/$folder[$a] rev-parse --show-toplevel))
    for r in $both; do
      git -C $r merge-base --is-ancestor main origin/main || held $r || echo "$a: ${r:t} has commits that aren't pushed yet, and they would go out too."
    done
    return
  fi
  if [[ $way[$a] == (publish|release|branded) ]]; then
    released $a; (( $? == 0 || $? == 2 )) || echo "$a: can't ask GitHub which versions are released."
  fi
}
plan() {
  local a v repo; local -a problems stop ok its
  [[ $(git -C $HERE branch --show-current) == main ]] || stop+="The engine is not on main."
  tagged || stop+="The engine is not the tagged $engine: raise the version in ios/Sources/Version.swift, commit, and run git tag -a v<version>."
  if [[ -n $auto ]]; then
    [[ $(git -C $HERE rev-parse HEAD) == $(git -C $HERE rev-parse origin/main) ]] || stop+="The engine has commits that aren't pushed."
  fi
  if [[ -n $auto ]] || { for a in $picked; do due $a && break; done }; then
    [[ -n $(notes) ]] || stop+="The tag v$engine doesn't say what changed: make it with git tag -a v$engine -m '...', in words for the people who use the apps."
  fi
  for a in $picked; do its=("${(@f)$(inway $a)}"); its=($its); problems+=($its); (( $#its )) || ok+=$a; done
  [[ -z $auto ]] || picked=($ok)
  echo "With engine $engine, this will:"
  for a in $picked; do
    v=$(version $a) repo=$(repo $a); ! due $a || v="$v > $(next $a)"
    case $way[$a] in
      publish) echo "- $a $v: publish to the home server for the tablet's own updater, and install on the tablet if it is connected" ;;
      release|branded) if [[ -n $auto ]] && public $a; then echo "- $a $v: build it, and keep it until you run ./rebuild.sh --release, because ${repo:t} is public"
        else echo "- $a $v: push ${repo:t} to GitHub, make release v${v##* } there with the APK, and publish it where the app looks for updates"; fi ;;
      iphone|ipad) echo "- $a $v: install on the $way[$a] with renew, which keeps its own copy of the app and of the engine" ;;
      mac) echo "- $a $v: replace $MAC" ;;
    esac
  done
  (( $#picked )) || echo "- nothing"
  problems=($stop $problems); left=($problems)
  (( ! $#problems )) || { echo "\nIn the way:"; print -rl -- "- "$^problems }
  if [[ -n $auto ]]; then (( ! $#stop )); else (( ! $#problems )); fi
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
  # The list of explicit songs is kept in RedTV, and is a link in the other apps. Kiku for iPhone needs a copy, because renew builds it again elsewhere.
  [[ $1 != kiku-iphone || ! -f $ROOT/RedTV/ios/Brand/explicit.txt ]] || cp $ROOT/RedTV/ios/Brand/explicit.txt Kiku/ || return 1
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
    publish) $repo/publish.sh && { [[ -z $auto ]] || if public $1; then hold $1; else git -C $repo push -q origin main && rm -rf $HELD/$1; fi } ;;
    release|branded) if [[ -n $auto ]] && public $1; then hold $1; else $RELEASE $repo $(version $1) $LOGS/$1.apk && rm -rf $HELD/$1; fi ;;
    iphone|ipad) renewed $1 ;;
    mac) mac $1 ;;
  esac
}

typeset -a left waits
tell() { osascript -e 'on run a' -e 'display notification (item 2 of a) with title (item 1 of a)' -e 'end run' "Music engine $engine" "$1" >/dev/null 2>&1 }
# Another push while this runs waits its turn, and then finds what is left.
if [[ -n $auto$release ]]; then mkdir -p $DONE; : >> $DONE/lock; zmodload zsh/system; [[ -n $dry ]] || zsystem flock $DONE/lock; fi
if [[ -n $release ]]; then
  picked=($HELD/*(N/:t)); (( $#picked )) || { echo "Nothing is waiting."; exit }
  echo "This will, for everyone to see:"
  for a in $picked; do
    repo=$(repo $a) v=$(<$HELD/$a/version)
    if [[ $way[$a] == publish ]]; then echo "- $a $v: push ${repo:t} to GitHub"; else echo "- $a $v: push ${repo:t} to GitHub and make release v$v there with the APK"; fi
    [[ -z $(git -C $repo status --porcelain) ]] || left+="$a: ${repo:t} has uncommitted changes."
    [[ $(git -C $repo symbolic-ref HEAD) == refs/heads/main && $(git -C $repo rev-parse main) == $(<$HELD/$a/commit) ]] || left+="$a: ${repo:t} has changed since this was built. Build it again and publish it with ./rebuild.sh --update $a"
  done
  (( ! $#left )) || { echo "\nIn the way:"; print -rl -- "- "$^left; exit 1 }
  read -q "?Go ahead? [y/N] " || { echo "\nNothing was done."; exit 1 }; echo
  for a in $picked; do
    repo=$(repo $a) v=$(<$HELD/$a/version)
    if [[ $way[$a] == publish ]]; then git -C $repo push -q origin main; else $RELEASE $repo $v $HELD/$a/$a.apk; fi || { echo "STOPPED: $a still waits. Run this again."; exit 1 }
    rm -rf $HELD/$a; echo "$a $v is out."
  done
  exit
fi
if [[ -n $auto ]]; then
  typeset -a new; for a in $picked; do behind $a && new+=$a; done; picked=($new)
  (( $#picked )) || { echo "Every app has engine $engine."; exit }
  echo "\n$(date '+%F %T')"
fi
if [[ -n $update ]]; then
  plan || { [[ -z $auto || -n $dry ]] || tell "Nothing was updated. $left[1]"; exit 1 }
  [[ -z $dry ]] || { echo "\nDry run: nothing was built, published or installed."; exit }
  [[ -n $auto ]] || { read -q "?Go ahead? [y/N] " || { echo "\nNothing was done."; exit 1 }; echo }
  (( $#picked )) || { tell "Nothing was updated. $left[1]"; exit 1 }
fi

LOGS=$(mktemp -d)
for a in $picked; do state[$a]='not built'; done
raising=
finish() { [[ -z $raising ]] || { back; [[ -z $auto ]] || tell "A build or test failed, so nothing was updated. See the log." }; summary }
trap finish EXIT
if [[ -n $update ]]; then raising=1; for a in $picked; do ! due $a || raise $a || { echo "Couldn't raise the version of $a."; exit 1 }; done; fi
step "Engine tests Android" engine_android
step "Engine tests Apple" engine_apple
for a in $picked; do state[$a]=FAILED; step "Build $a" build $a; state[$a]=built; done
[[ -n $update ]] || exit 0
raising=
for a in $picked; do keep $a || { echo "Couldn't commit the new version of $a."; [[ -z $auto ]] || tell "Couldn't commit the new version of $a."; exit 1 }; done
mkdir -p $DONE
for a in $picked; do
  state[$a]="built, update FAILED"
  # After a push nobody is watching: one device that is asleep doesn't hold up the others.
  if [[ -n $auto ]]; then ( step "Update $a" update $a ) || { left+="$a: the update failed."; continue }; else step "Update $a" update $a; fi
  if [[ -n $auto && -d $HELD/$a ]]; then state[$a]='waits for --release'; else tail -1 $LOGS/Update-$a.log; state[$a]=updated; fi; print -r -- $engine > $DONE/$a
done
if [[ -n $auto ]]; then
  ok=(${(k)state[(R)updated]}); for a in $HELD/*(N/:t); do waits+="$a $(<$HELD/$a/version)"; done
  tell "Updated: ${(j:, :)ok:-nothing}.${waits:+ Waiting for you: ${(j:, :)waits}. To publish: ./rebuild.sh --release.}${left:+ Left: ${(j: :)left}}"
  (( ! $#left )) || { echo "\nLeft:"; print -rl -- "- "$^left; echo "For those: ./rebuild.sh --update <app>"; exit 1 }
fi
