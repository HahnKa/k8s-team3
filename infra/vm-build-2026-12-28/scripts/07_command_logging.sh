set -e
sudo tee /etc/profile.d/cmdlog.sh >/dev/null <<'P'
# Record every interactive bash command (history + /var/log/commands.log)
if [ -n "$BASH_VERSION" ] && [ -z "$__CMDLOG_LOADED" ]; then
  case $- in *i*)
    __CMDLOG_LOADED=1
    export HISTTIMEFORMAT='%F %T '
    shopt -s histappend
    __cmdlog() {
      local rc=$? c
      HISTSIZE=-1; HISTFILESIZE=-1; HISTCONTROL=
      history -a
      c=$(HISTTIMEFORMAT= history 1)
      if [ -n "$__CMDLOG_INIT" ] && [ "$c" != "$__CMDLOG_LAST" ]; then
        logger -p local6.info -t cmdlog -- "user=$(id -un) from=${SUDO_USER:-$(id -un)} tty=$(tty 2>/dev/null) pwd=$PWD rc=$rc cmd=$(printf '%s' "$c" | sed 's/^ *[0-9]* *//')"
      fi
      __CMDLOG_INIT=1; __CMDLOG_LAST=$c
      history -n
    }
    PROMPT_COMMAND="__cmdlog${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
  ;; esac
fi
P
grep -q cmdlog.sh /etc/bash.bashrc || echo '[ -r /etc/profile.d/cmdlog.sh ] && . /etc/profile.d/cmdlog.sh' | sudo tee -a /etc/bash.bashrc >/dev/null
sudo tee /etc/rsyslog.d/30-cmdlog.conf >/dev/null <<'R'
local6.*    /var/log/commands.log
& stop
R
sudo touch /var/log/commands.log; sudo chown syslog:adm /var/log/commands.log; sudo chmod 640 /var/log/commands.log
sudo tee /etc/logrotate.d/cmdlog >/dev/null <<'L'
/var/log/commands.log {
    su root syslog
    weekly
    rotate 12
    compress
    delaycompress
    missingok
    notifempty
    create 640 syslog adm
    postrotate
        /usr/lib/rsyslog/rsyslog-rotate
    endscript
}
L
sudo systemctl restart rsyslog
sudo logrotate -d /etc/logrotate.d/cmdlog >/dev/null 2>&1 && echo "CMDLOG_OK $(hostname)"
