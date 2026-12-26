#!/bin/zsh
# Drives a running Debug build. Usage: Tools/tell.sh <command>
if [[ -z "$1" ]]; then
  cat <<'HELP'
open:home|tray|timer|controls|mirror   open a page
close                                  close the island
demo, rest                             play a made-up song, let it rest
timer:90, timer-cancel                 start a 90-second timer, cancel it
charging, device, volume:0.6, unlock   show an alert
hover:1|0, drop:1|0, quiet:1|0         pretend to hover, to drag a file, to be in full screen
window:general|activities|today|permissions|about|welcome   open a window
HELP
  exit
fi
exec osascript -l JavaScript -e 'ObjC.import("Foundation"); function run(words) { $.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately("app.animo.debug", words[0], $(), true); }' "$1"
