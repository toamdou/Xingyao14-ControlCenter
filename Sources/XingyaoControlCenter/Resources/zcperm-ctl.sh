#!/bin/bash
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
G=/Users/Shared/gpu
job=system/local.xingyao.zcperm
case ${1:-} in
 enable)
  [[ -x $G/zcperm.sh && ! -e /var/run/xy101.trial && ! -e /var/db/phxboot.pending && ! -e /var/db/vcnboot.pending && ! -e $G/phxboot-off ]]
  [[ $(sysctl -n debug.phxfb_zc_faults) == 0 && $(sysctl -n debug.phx_hang_kills) == 0 ]]
  launchctl print "$job" >/dev/null
  rm -f "$G/zcperm-disable"
  if ! launchctl kickstart "$job"; then touch "$G/zcperm-disable"; exit 1; fi
  for i in {1..10};do
    if [[ $(sysctl -n debug.phxfb_zerocopy) == 1 ]] && grep -q '^on ' "$G/zcperm-status";then exit 0;fi
    sleep 1
  done
  touch "$G/zcperm-disable"; launchctl kill SIGTERM "$job" || :
  sysctl -w debug.phxfb_zerocopy=0; exit 1;;
 disable)
  touch "$G/zcperm-disable"
  launchctl kill SIGTERM "$job" 2>/dev/null || :
  sysctl -w debug.phxfb_zerocopy=0
  [[ $(sysctl -n debug.phxfb_zerocopy) == 0 ]];;
 *) exit 2;;
esac
