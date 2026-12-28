#!/bin/bash
# Runs a scenario with a fake Steam client. Only lifecycle_test.rs starts this, in a namespace
# without access to the processes, displays and files of the user.
# Usage: lifecycle.sh <directory of the programs> <scenario>
set -u
[ "$$" -le 3 ] && [ ! -e /run/dbus ] || { echo "This only runs in its own namespace"; exit 1; }

ID=3000000001 GAME_ID=12884901892328521728
T=/tmp/test
export HOME=$T/home XDG_RUNTIME_DIR=$T/run DISPLAY=:9 GAMESCOPE_WAYLAND_DISPLAY=gamescope-0 T ID GAME_ID
export PATH=$T/bin:$1:/usr/bin:/bin SCENARIO=$2 PROGRAM=$1/steam-session
STEAM=$HOME/.local/share/Steam
mkdir -p $T/bin $STEAM/logs $XDG_RUNTIME_DIR/openxmbui $HOME/.steam /tmp/.X11-unix
ln -s $STEAM $HOME/.steam/steam
ln -s $STEAM $HOME/.steam/root
touch $STEAM/logs/console_log.txt $T/requests $T/starts
mkfifo $T/fifo

# The process that Steam starts for each game, with its real arguments. It adopts all
# processes of the game and waits for them.
cp "$(realpath /usr/bin/python3)" $T/bin/reaper
cat > $T/SteamLaunch <<'EOF'
import ctypes, os, subprocess, sys
ctypes.CDLL(None).prctl(36, 1, 0, 0, 0)
game = subprocess.Popen(sys.argv[3:])
try:
    while True:
        os.wait()
except ChildProcessError:
    pass
EOF

cat > $T/bin/steam <<'EOF'
#!/bin/bash
[ "$1" != -silent ] || { env > $T/environment; exit; }
echo "$1" > $T/fifo
EOF
# The one of the system needs a service
printf '#!/bin/bash\nshift\nexec "$@"\n' > $T/bin/switcherooctl

# DELAY, FAIL and STUBBORN are files, so that scenarios can change them
cat > $STEAM/steam <<'EOF'
#!/bin/bash
cd $T
say() { echo "[2026-01-01 00:00:00] GameAction [AppID $ID, ActionID $action] : LaunchApp $*" >> $HOME/.steam/steam/logs/console_log.txt; }
launch() {
	say 'changed task to ProcessingShaderCache with ""'
	say 'waiting for user response to ProcessingShaderCache ""'
	sleep "$(cat DELAY 2>/dev/null || echo 0.5)"
	[ ! -e FAIL ] || { say 'failed with AppError_53 with ""'; return; }
	say 'changed task to CreatingProcess with ""'
	reaper SteamLaunch AppId=$ID -- game child &
	say 'changed task to Completed with ""'
	wait
}
action=0
while true; do
	read -r request < fifo
	echo "$request" >> requests
	action=$((action + 1))
	launch &
done
EOF

cat > $T/bin/game <<'EOF'
#!/bin/bash
[ ! -e $T/STUBBORN ] || trap '' TERM
echo start >> $T/starts
[ $# = 0 ] || game &
for i in $(seq 600); do sleep 0.1; [ ! -e $T/EXIT ] || exit; done
EOF

cat > $T/bin/gamescope-wl <<'EOF'
#!/bin/bash
scenario
exit $?
EOF

cat > $T/bin/scenario <<'EOF'
#!/bin/bash
check() { eval "$1" || { echo "FAILED at line ${BASH_LINENO[0]} of the scenario: $1"; ls $XDG_RUNTIME_DIR/openxmbui; ps -eo pid,ppid,args; exit 1; }; }
until_true() { for i in $(seq $(($2 * 10))); do ! eval "$1" || return 0; sleep 0.1; done; check "$1"; }
game() { [ -n "$($PROGRAM pids $ID)" ]; }
run() { $PROGRAM run $ID $GAME_ID & run=$!; }
cancel() { $PROGRAM cancel $ID & cancel=$!; }
is_alive() { kill -0 $1 2>/dev/null; }
has_no_record() { [ -z "$(ls $XDG_RUNTIME_DIR/openxmbui | grep steam-launch)" ]; }
requests() { grep -c . $T/requests; }

cd $T
if [ $SCENARIO = overlay ]; then
	export LD_PRELOAD= USER_VARIABLE=kept
	starts_with() {
		rm -f environment; env "${@:2}" $PROGRAM start; check '[ -s environment ]'
		check 'grep -qx USER_VARIABLE=kept environment'; check 'grep -qx LD_PRELOAD= environment'
		value=$(grep ^SUPPRESS_STEAM_OVERLAY environment); check "[ '$value' = '$1' ]"
	}
	starts_with SUPPRESS_STEAM_OVERLAY=1
	starts_with SUPPRESS_STEAM_OVERLAY=1 OPENXMBUI_STEAM_OVERLAY=0
	starts_with "" OPENXMBUI_STEAM_OVERLAY=1
	starts_with "" OPENXMBUI_STEAM_OVERLAY=1 SUPPRESS_STEAM_OVERLAY=1
	echo passed; exit
fi
Xvfb :9 -screen 0 640x480x24 -nolisten tcp -extension GLX > /dev/null 2>&1 &
until_true '[ -e /tmp/.X11-unix/X9 ]' 5
$HOME/.local/share/Steam/steam & steam=$!
until_true '[ "$($PROGRAM owner)" = "session $steam" ]' 5
# Something else with the same name, and another game of Steam
command game & unrelated=$!
reaper SteamLaunch AppId=10 -- sleep 100 & other=$!
sleep 0.3; : > starts

quit_before_start() { run; until_true '[ "$(requests)" = 1 ]' 3; kill -TERM $run; until_true '! is_alive $run' 1; cancel; }

case $SCENARIO in
normal)
	run; until_true game 5
	until_true has_no_record 1
	touch EXIT; wait $run; check '[ $? = 0 ]'; rm EXIT
	command game & unrelated=$! ;;
late_start)
	# Longer than any time limit
	echo 25 > DELAY; quit_before_start
	sleep 23; check 'is_alive $cancel'; check '[ ! -s starts ]'
	until_true '[ -s starts ]' 5; until_true '! is_alive $cancel' 2
	check '! game'; check has_no_record ;;
killed_before_start)
	echo 2 > DELAY; run; until_true '[ "$(requests)" = 1 ]' 3; kill -KILL $run; cancel
	until_true '[ -s starts ]' 5; until_true '! is_alive $cancel' 2
	check '! game'; check has_no_record ;;
failed_launch)
	touch FAIL; echo 1 > DELAY; quit_before_start
	until_true '! is_alive $cancel' 3; check has_no_record
	rm FAIL; run; until_true game 5; sleep 2; check game; check '[ "$(requests)" = 2 ]' ;;
launch_again_while_pending)
	echo 4 > DELAY; quit_before_start; sleep 1
	run; until_true '! is_alive $cancel' 1
	until_true game 6; sleep 3; check game; check 'is_alive $run'
	check '[ "$(requests)" = 1 ]'; check has_no_record ;;
launch_again_after_cancel)
	echo 1 > DELAY; quit_before_start; until_true '! is_alive $cancel' 4
	run; until_true game 5; sleep 3; check game; check '[ "$(requests)" = 2 ]' ;;
launch_again_while_stopping)
	touch STUBBORN; echo 1 > DELAY; quit_before_start; until_true game 4; sleep 1
	run; sleep 1; check '[ "$(requests)" = 1 ]'
	$PROGRAM kill $ID; until_true '[ "$(requests)" = 2 ]' 3
	until_true game 5; sleep 3; check game; check 'is_alive $run'; check '! is_alive $cancel' ;;
client_ends)
	echo 20 > DELAY; quit_before_start; kill -KILL $steam
	until_true '! is_alive $cancel' 2; check has_no_record; exit ;;
stubborn)
	touch STUBBORN; run; until_true '[ "$(grep -c . starts)" = 2 ]' 5
	kill -TERM $run; sleep 0.5; kill -TERM $run; sleep 10; check game; check 'is_alive $run'
	# The order of the launcher, which does not wait for the first command
	$PROGRAM kill $ID & kill -KILL $run
	until_true '! game' 2; check '[ "$(pgrep -fc "bin/game child")" = 0 ]'
	$PROGRAM kill $ID; check '[ $? = 0 ]'
	cancel; wait $cancel; check '[ $? = 0 ]' ;;
*) echo "Unknown scenario"; exit 1 ;;
esac
check 'is_alive $steam'
check 'is_alive $unrelated'
check 'is_alive $other'
check '[ "$($PROGRAM owner)" = "session $steam" ]'
echo passed
EOF
chmod +x $T/bin/* $STEAM/steam
exec $T/bin/gamescope-wl
