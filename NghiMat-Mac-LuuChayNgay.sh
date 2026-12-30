#!/bin/bash
# Nghỉ Mắt 6.3.0 · macOS
set -euo pipefail
umask 077
cd "$(dirname "$0")"
src="$PWD/Mac/NghiMat.app"
version=6.3.0
label=vn.cagao.nghimat
support="$HOME/Library/Application Support"
dir="$support/NghiMatMac"
plist="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"
job="$domain/$label"
app="$dir/NghiMat.app"
[[ $(uname -s) == Darwin && -n "$HOME" && "$HOME" != / ]] || exit 1
fail() { echo "$*" >&2; exit 1; }
loaded() { launchctl print "$job" >/dev/null 2>&1; }
running() { launchctl print "$job" 2>/dev/null | grep -E '^[[:space:]]*state = running$' >/dev/null; }
alive() {
  local pid
  [[ -f "$dir/ready" ]] || return 1
  pid=$(awk '$1 ~ /^[0-9]+[.][0-9]+([.][0-9]+)?$/ {print $2}' "$dir/ready")
  [[ $pid =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null
}
# A live app must flush even if its worker has disappeared. A crashed app may
# have left a dead ready PID while the old worker sleeps between retries.
waiting_worker() {
  local pid
  pid=$(launchctl print "$job" 2>/dev/null | awk '/^[[:space:]]*pid = [0-9]+$/ {print $3; exit}') || return 1
  [[ $pid =~ ^[1-9][0-9]*$ ]] && pgrep -P "$pid" -x sleep >/dev/null 2>&1 && ! alive
}
flush() {
  local i
  if running || alive; then
    if waiting_worker; then return 0; fi
    touch "$dir/flush.request"
    for ((i=0;i<160;i++)); do
      # Acknowledgement precedes NSApplication termination. Do not mistake a
      # still-live, exiting PID for the restored app if bootout fails.
      if [[ ! -e "$dir/flush.request" ]] && ! alive; then return 0; fi
      if ! alive && { ! running || waiting_worker; }; then
        rm -f "$dir/flush.request"
        return 0
      fi
      sleep .25
    done
    rm -f "$dir/flush.request" "$dir/upgrade.request"
    echo "Chưa chốt được phiên. Giữ nguyên bản đang chạy." >&2
    return 1
  fi
}
unload() {
  local i
  if loaded; then launchctl bootout "$job" || return 1; fi
  for ((i=0;i<40;i++)); do
    if ! loaded && ! alive; then return 0; fi
    sleep .25
  done
  return 1
}
ready() {
  local i limit=60
  if waiting_worker; then limit=160; fi
  for ((i=0;i<limit;i++)); do
    if alive && { [[ ${2:-} == standalone ]] || running; } && [[ -s "$dir/status.txt" ]]; then
      if [[ -z ${1:-} || $(awk '{print $1}' "$dir/ready") == "$1" ]]; then return 0; fi
      echo "Phiên bản đang chạy không khớp bộ cài." >&2
      return 1
    fi
    sleep .25
  done
  echo "Chưa nhận được xác nhận sẵn sàng của Nghỉ Mắt." >&2
  return 1
}
# Keep an explicit login-off flag for the worker and the settings switch.
# A previous release may also have used launchctl disable.
disabled=no
was=no
registered=no
oldversion=
remember_service() {
  local states
  states=$(launchctl print-disabled "$domain") || fail "Không đọc được trạng thái tự khởi động."
  if awk -v name="\"$label\"" '$1 == name && $2 == "=>" && ($3 == "disabled" || $3 == "true") {off=1} END {exit !off}' <<<"$states"; then
    disabled=yes
  fi
  if loaded; then registered=yes; fi
  if running || alive; then was=yes; fi
  if [[ -f "$dir/ready" ]] && alive; then
    oldversion=$(awk '{print $1}' "$dir/ready")
  elif [[ -f "$app/Contents/Info.plist" ]]; then
    oldversion=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
  fi
}
restore_service() {
  # With login disabled, the one-time launch flag must precede bootstrap.
  # Never start two instances and never convert a stopped job into a running one.
  local rc=0 i
  if [[ "$was" == yes ]] && ! alive; then
    if [[ -f "$plist" ]]; then
      # A worker can briefly still be running after its child acknowledges.
      # kickstart without -k would succeed without actually starting a job.
      for ((i=0;i<20;i++)); do
        if ! running || waiting_worker; then break; fi
        sleep .25
      done
      launchctl enable "$job" || return 1
      touch "$dir/start.once" || return 1
      if loaded; then
        launchctl kickstart "$job" || rc=1
      else
        launchctl bootstrap "$domain" "$plist" || rc=1
      fi
      if (( rc == 0 )); then ready "$oldversion" || rc=1; fi
      rm -f "$dir/start.once"
    elif [[ -x "$app/Contents/MacOS/NghiMat" ]]; then
      open "$app" && ready "$oldversion" standalone || rc=1
    else
      rc=1
    fi
  elif [[ "$was" == no && "$registered" == yes && -f "$plist" && -f "$dir/login-off" ]] && ! loaded; then
    launchctl enable "$job" && launchctl bootstrap "$domain" "$plist" || rc=1
  fi
  if [[ "$disabled" == yes ]]; then launchctl disable "$job" || rc=1; fi
  return "$rc"
}
# Build the candidate from *after* the old app's last flush. Never overwrite
# a backup or use a partially copied candidate for rollback.
stage=
backup=
quiescing=no
switched=no
commit=no
lock="$support/.NghiMatMac-installer.lock"
guard="$support/.NghiMatMac-installer.guard"
identity() { stat -f '%d:%i' "$1"; }
exchange() {
  "$src/Contents/MacOS/NghiMat" --installer-exchange "$(basename "$backup")" "$1" "$2" "$3"
}
# Verify filesystem support on empty siblings before the live app is told to
# stop. A failed or unsupported exchange must never fall back to two moves.
check_exchange() {
  local a="$backup/.probe-active" b="$backup/.probe-backup" old new
  mkdir "$a" "$b"
  old=$(identity "$a")
  new=$(identity "$b")
  exchange probe "$old" "$new" && [[ $(identity "$a") == "$new" && $(identity "$b") == "$old" ]] ||
    fail "Không thể hoán đổi thư mục an toàn. Giữ nguyên bản đang chạy."
  rmdir "$a" "$b"
}
snapshot_data() {
  local f name
  shopt -s dotglob nullglob
  for f in "$dir"/*; do
    name=${f##*/}
    case $name in
      NghiMat.app|worker.sh|ready|status.txt|install-warning.txt|flush.request|upgrade.request|instance.lock|*.once) continue;;
    esac
    [[ ! -L "$f" ]] || fail "Không thể chuyển dữ liệu là liên kết tượng trưng ($name)."
    if [[ -d "$f" ]]; then
      ditto "$f" "$next/$name"
      diff -qr "$f" "$next/$name" >/dev/null
    elif [[ -f "$f" ]]; then
      cp -p "$f" "$next/$name"
      cmp -s "$f" "$next/$name" || fail "Bản sao $name chưa đầy đủ."
    else
      fail "Loại dữ liệu chưa được hỗ trợ ($name)."
    fi
  done
  shopt -u dotglob nullglob
}
rollback() {
  # A signal may have arrived before or after exchange returned. Inspect
  # both inode IDs rather than assuming which side contains the original.
  local safe=yes active parked
  if [[ "$switched" == yes ]]; then
    active=$(identity "$dir") || return 1
    parked=$(identity "$backup/data") || return 1
    if [[ "$active" == "$new_id" && "$parked" == "$old_id" ]]; then
      if ! unload; then
        echo "Chưa dừng được bản mới. Không thay dữ liệu của ứng dụng còn chạy." >&2
        return 1
      fi
      exchange swap "$new_id" "$old_id" || return 1
      [[ $(identity "$dir") == "$old_id" && $(identity "$backup/data") == "$new_id" ]] || return 1
    elif [[ "$active" != "$old_id" || "$parked" != "$new_id" ]]; then
      echo "Thư mục đã thay đổi ngoài bộ cài. Giữ nguyên để kiểm tra." >&2
      return 1
    fi
    # Never replace a plist changed independently after our preflight.
    if [[ -L "$plist" ]]; then return 1; fi
    if [[ -f "$plist" ]] && cmp -s "$stage/expected.plist" "$plist"; then
      if [[ "$had_plist" == yes ]]; then
        mv -f "$backup/launch.plist" "$plist" || return 1
      else
        rm -f "$plist" || return 1
      fi
    elif [[ "$had_plist" == yes ]]; then
      cmp -s "$backup/launch.plist" "$plist" || return 1
    elif [[ -e "$plist" ]]; then
      return 1
    fi
    # Preserve any data the candidate created while starting. Its protected
    # directory is never eligible for automatic Trash cleanup.
    echo "Đã giữ riêng dữ liệu của lần cài chưa thành công tại $backup" >&2
  fi
  if [[ "$quiescing" == yes ]]; then
    rm -f "$dir/flush.request" "$dir/upgrade.request"
    restore_service || safe=no
  fi
  [[ "$safe" == yes ]]
}
finish() {
  local status=$? keep=no
  trap - EXIT
  trap '' HUP TERM INT
  set +e
  if (( status != 0 )) && [[ "$commit" == no ]]; then
    if ! rollback; then
      keep=yes
      echo "Chưa xác minh được việc khôi phục. Giữ lại $backup $stage" >&2
    elif [[ "$quiescing" == yes ]]; then
      echo "Đã giữ dữ liệu vừa chốt và khôi phục trạng thái chạy cũ." >&2
    fi
    if [[ -n "$backup" && "$keep" == no && ! -e "$backup/data" ]]; then rm -rf "$backup"; fi
  fi
  if [[ -n "$stage" && "$keep" == no ]]; then rm -rf "$stage"; fi
  if [[ -f "$lock" && ! -L "$lock" && $(cat "$lock") == "$$" ]]; then rm -f "$lock"; fi
  exit "$status"
}
take_lock() {
  mkdir -p "$support"
  [[ ! -L "$dir" && ! -L "$plist" ]] || fail "Thư mục ứng dụng hoặc mục đăng nhập là liên kết tượng trưng."
  for f in "$lock" "$guard"; do
    [[ ! -L "$f" && ( ! -e "$f" || ( -f "$f" && -O "$f" ) ) ]] || fail "Không thể xác minh tệp khóa."
  done
  # The kernel releases the real lock when the process dies, even on SIGKILL.
  # The PID lock remains for compatibility with the 5.0.0 installer.
  exec 9>>"$guard"
  lockf -s -t 0 9 || fail "Bộ cài Nghỉ Mắt khác đang hoạt động."
  if [[ -f "$lock" ]]; then
    local prior holder
    prior=$(identity "$lock")
    holder=$(cat "$lock")
    [[ $holder =~ ^[1-9][0-9]{0,8}$ && $(stat -f '%z' "$lock") -eq $((${#holder}+1)) ]] ||
      fail "Tệp khóa cũ không đúng định dạng. Đã giữ nguyên để kiểm tra."
    if shlock -f "$lock"; then fail "Một bộ cài cũ vẫn đang chạy."; fi
    # shlock refuses to retire even a dead PID lock created within this second.
    sleep 1.1
    [[ ! -L "$lock" && $(identity "$lock") == "$prior" && $(cat "$lock") == "$holder" ]] ||
      fail "Tệp khóa vừa thay đổi. Đã dừng để tránh xung đột."
  fi
  shlock -p "$$" -f "$lock" || fail "Không khóa được thư mục. Kiểm tra xem bộ cài khác có đang hoạt động không."
  trap finish EXIT
  trap 'exit 130' HUP TERM INT
}
# Never empty the Trash or touch other projects. Only backups marked as
# verified by a previous successful install are eligible. Moving may be denied by
# macOS, which must not turn a verified install into a rollback.
cleanup_backups() {
  local item name target
  [[ -d "$HOME/.Trash" && ! -L "$HOME/.Trash" ]] || { echo "Không mở được Thùng rác. Giữ các bản sao." >&2; return 0; }
  for item in "$support"/NghiMatMac-backup.??????; do
    name=${item##*/}
    [[ $name =~ ^NghiMatMac-backup\.[a-zA-Z0-9]{6}$ ]] || continue
    [[ -d "$item/data" && -O "$item" && ! -L "$item" && ! -L "$item/data" ]] || continue
    [[ ! -e "$item/.protected-nghimat" && ! -L "$item/.protected-nghimat" ]] || continue
    [[ -f "$item/.verified-nghimat" && ! -L "$item/.verified-nghimat" && -O "$item/.verified-nghimat" ]] || continue
    [[ $(cat "$item/.verified-nghimat") == "$label" ]] || continue
    target="$HOME/.Trash/$name-$(uuidgen)"
    if mv -n "$item" "$target" && [[ ! -e "$item" ]]; then echo "Đã chuyển $name vào Thùng rác."
    else echo "Không chuyển được $name vào Thùng rác." >&2; fi
  done
}
case ${1:-} in
install)
  shift
  reset=no
  cleanup=no
  if_needed=no
  for opt in "$@"; do
    case "$opt" in
      --new) reset=yes;;
      --cleanup) cleanup=yes;;
      --if-needed) if_needed=yes;;
      *) echo "Tùy chọn không hợp lệ $opt" >&2; exit 2;;
    esac
  done
  take_lock
  if [[ ! -x "$src/Contents/MacOS/NghiMat" ]]; then
    [[ -f Mac/build.sh ]] || fail "Thiếu ứng dụng trong bộ cài. Hãy giải nén toàn bộ gói."
    bash Mac/build.sh
  fi
  codesign --verify --strict "$src"
  [[ $(plutil -extract CFBundleShortVersionString raw "$src/Contents/Info.plist") == "$version" &&
     $(plutil -extract CFBundleIdentifier raw "$src/Contents/Info.plist") == "$label" ]] ||
    fail "Sai phiên bản hoặc định danh ứng dụng. Hãy dùng bộ cài đầy đủ."
  if ! result=$("$src/Contents/MacOS/NghiMat" --check 2>&1); then
    tail -n 5 <<<"$result" >&2
    fail "Bản mới chưa qua kiểm tra. Giữ nguyên bản đã cài."
  fi
  if [[ ! -e "$dir" ]]; then
    for item in "$support"/NghiMatMac-backup.??????; do
      if [[ -e "$item/.protected-nghimat" && -d "$item/data" ]]; then
        fail "Thiếu thư mục hiện hành sau lần cài trước. Giữ dữ liệu để kiểm tra tại $item/data."
      fi
    done
  fi
  mkdir -p "$dir" "$HOME/Library/LaunchAgents"
  stage=$(mktemp -d "$support/.NghiMatMac-stage.XXXXXX")
  next="$stage/next"
  mkdir "$next"
  ditto "$src" "$next/NghiMat.app"
  codesign --verify --strict "$next/NghiMat.app"
  cat >"$next/worker.sh" <<'WORKER'
#!/bin/bash
umask 077
cd "$HOME/Library/Application Support/NghiMatMac" || exit 1
if [[ -e login-off && ! -e start.once ]]; then exit 0; fi
rm -f start.once
attempt=0
while (( attempt <= 3 )); do
  start=$(date +%s)
  ./NghiMat.app/Contents/MacOS/NghiMat 2>>last-error.log && exit 0
  echo "$(date) · Lỗi tiến trình, lượt $attempt" >>last-error.log
  if (( $(date +%s)-start > 600 )); then attempt=0; fi
  if (( attempt < 3 )); then sleep 30; fi
  attempt=$((attempt+1))
done
exit 1
WORKER
  plutil -create xml1 "$stage/new.plist"
  plutil -insert Label -string "$label" "$stage/new.plist"
  plutil -insert ProgramArguments -array "$stage/new.plist"
  plutil -insert ProgramArguments.0 -string /bin/bash "$stage/new.plist"
  plutil -insert ProgramArguments.1 -string "$dir/worker.sh" "$stage/new.plist"
  plutil -insert RunAtLoad -bool YES "$stage/new.plist"
  plutil -insert LimitLoadToSessionType -string Aqua "$stage/new.plist"
  plutil -lint "$stage/new.plist"
  cp -p "$stage/new.plist" "$stage/expected.plist"
  cmp -s "$stage/new.plist" "$stage/expected.plist"
  bash -n "$next/worker.sh"
  remember_service
  # Double-clicking the same release should not close or split a live work session.
  # Compare all deployed components, not just the version in the ready file.
  if [[ "$if_needed" == yes && "$reset" == no && "$oldversion" == "$version" &&
        "$disabled" == no && -s "$dir/status.txt" && ! -L "$app" && -d "$app" &&
        -f "$dir/worker.sh" && ! -L "$dir/worker.sh" &&
        ! -e "$dir/flush.request" && ! -e "$dir/upgrade.request" &&
        ! -e "$dir/install-warning.txt" && ! -L "$dir/install-warning.txt" ]] &&
     running && alive && cmp -s "$stage/expected.plist" "$plist" &&
     cmp -s "$next/worker.sh" "$dir/worker.sh" &&
     codesign --verify --strict "$app" && diff -qr "$next/NghiMat.app" "$app" >/dev/null &&
     running && alive && [[ $(awk '{print $1}' "$dir/ready") == "$version" ]]; then
    echo "Nghỉ Mắt $version đang chạy đúng bản. Giữ nguyên phiên hiện tại."
    if [[ "$cleanup" == yes ]]; then cleanup_backups; fi
    exit 0
  fi
  had_plist=no
  if [[ -f "$plist" ]]; then had_plist=yes; fi
  # Pre-flight copy is never restored over a later flush.
  ditto "$dir" "$stage/before"
  backup=$(mktemp -d "$support/NghiMatMac-backup.XXXXXX")
  touch "$backup/.protected-nghimat"
  check_exchange
  if [[ "$had_plist" == yes ]]; then
    cp -p "$plist" "$backup/launch.plist"
    cmp -s "$plist" "$backup/launch.plist"
  fi
  quiescing=yes
  if [[ "$reset" != yes ]]; then touch "$dir/upgrade.request"; fi
  flush
  unload
  rm -f "$dir/upgrade.request"
  old_id=$(identity "$dir")
  old_warning=no
  if [[ -e "$dir/install-warning.txt" || -L "$dir/install-warning.txt" ]]; then old_warning=yes; fi
  snapshot_data
  if [[ "$reset" == yes ]]; then
    printf '%s\n' '{"work":20,"far":30,"closed":0,"medium":60,"mediumMin":5,"longer":120,"longMin":15,"notice":10,"midpoint":20}' >"$next/durations.json"
    rm -f "$next/rhythm.json" "$next/upgrade-session.json" "$next/session-v5.json" "$next/pending-session-v5.json" "$next/manual-wait.json" "$next/pause.txt" "$next/pause-until.txt" "$next/pause-durations.json"
  fi
  if [[ "$disabled" == yes ]]; then touch "$next/login-off"; fi
  touch "$next/start.once"
  # Default to retaining every backup. A healthy app explicitly clears this
  # file before acknowledging readiness. Failed or partial writes stay safe.
  echo 'Chưa xác nhận chuyển dữ liệu.' >"$next/install-warning.txt"
  new_id=$(identity "$next")
  mv "$next" "$backup/data"
  if [[ "$had_plist" == yes ]]; then
    cmp -s "$backup/launch.plist" "$plist" || fail "Mục đăng nhập vừa thay đổi. Đã dừng cập nhật."
  else
    [[ ! -e "$plist" && ! -L "$plist" ]] || fail "Mục đăng nhập vừa được tạo ngoài bộ cài."
  fi
  # The single exchange leaves a complete directory at the active path even
  # if the process is killed mid-update. The displaced original is protected.
  switched=yes
  exchange swap "$old_id" "$new_id"
  [[ $(identity "$dir") == "$new_id" && $(identity "$backup/data") == "$old_id" ]] ||
    fail "Không xác minh được thư mục sau khi hoán đổi."
  mv -f "$stage/new.plist" "$plist"
  launchctl enable "$job"
  launchctl bootstrap "$domain" "$plist"
  ready "$version"
  commit=yes
  echo "Nghỉ Mắt $version đã sẵn sàng."
  echo "Sao lưu tại $backup"
  cat "$dir/status.txt"
  if [[ "$old_warning" == yes || -e "$dir/install-warning.txt" || -L "$dir/install-warning.txt" ]]; then
    echo "Ứng dụng báo cần kiểm tra dữ liệu. Đã giữ toàn bộ bản sao." >&2
    if [[ -f "$dir/install-warning.txt" && ! -L "$dir/install-warning.txt" ]]; then
      cat "$dir/install-warning.txt" >&2 || true
    fi
  elif printf '%s\n' "$label" >"$backup/.verified-nghimat" && rm -f "$backup/.protected-nghimat"; then
    if [[ "$cleanup" == yes ]]; then cleanup_backups; fi
  else
    echo "Không ghi được dấu xác nhận. Giữ bản sao." >&2
  fi
  ;;
start)
  take_lock
  [[ -f "$plist" && -f "$dir/worker.sh" ]] || fail "Chưa cài."
  launchctl enable "$job"
  rm -f "$dir/login-off"
  if ! alive; then
    if ! loaded; then launchctl bootstrap "$domain" "$plist"
    elif ! running; then launchctl kickstart "$job"; fi
    ready
  fi
  ;;
settings|test|loop-test)
  alive || fail "Dùng start trước."
  if [[ $1 == settings ]]; then touch "$dir/settings.once"
  else
    rm -f "$dir/loop.once"
    if [[ $1 == loop-test ]]; then touch "$dir/loop.once"; fi
    touch "$dir/test.once"
  fi
  ;;
status)
  alive || fail "Chưa xác nhận được tiến trình Nghỉ Mắt."
  cat "$dir/ready"; echo; cat "$dir/status.txt"
  ;;
diagnose)
  cat "$dir/status.txt"
  plutil -p "$dir/detection-log.json" | tail -100
  ;;
log) cat "$dir/last-error.log" ;;
stop|uninstall)
  take_lock
  [[ -d "$dir" ]] || fail "Chưa cài."
  remember_service
  quiescing=yes
  flush
  unload
  if [[ $1 == uninstall ]]; then
    rm -f "$plist" "$dir/worker.sh" "$dir/countdown.js" "$dir/ready"
    rm -rf "$app"
    echo "Đã gỡ ứng dụng, giữ lịch sử và tùy chọn."
  else
    # Keep the service eligible at next login. worker.sh reads the same
    # login-off file as the settings switch and the start command.
    launchctl enable "$job"
    touch "$dir/login-off"
    rm -f "$dir/start.once"
    echo "Đã dừng và tắt tự chạy."
  fi
  ;;
*) echo "bash $0 install [--new] [--cleanup] [--if-needed] | start | settings | status | diagnose | log | test | loop-test | stop | uninstall" ;;
esac

