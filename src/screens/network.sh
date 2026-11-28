# shellcheck shell=bash
# network.sh — network group screens.

# Same two commands on every macOS from 10.15 to 26 (27 not yet confirmed).
screen_dns() {
    local rc r

    act_open "$(t K_dns_body)"
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }

    task_run "$(t K_dns_s1)" sudo -n dscacheutil -flushcache
    rc=$?
    task_run "$(t K_dns_s2)" sudo -n killall -HUP mDNSResponder
    r=$?
    (( rc == 0 )) && rc=$r

    act_result "$rc" K_act_run "$(t K_dns_ok)"
}
