#!/bin/bash
set -euo pipefail

# Rundeck's public key -> rundeck user's authorized_keys
install -d -m 700 -o rundeck -g rundeck /home/rundeck/.ssh
install -m 600 -o rundeck -g rundeck /etc/ssh/rundeck_authorized_key.pub /home/rundeck/.ssh/authorized_keys

# SSH sessions don't see container env vars, so hand the callback settings over in a file
# readable only by root and the rundeck user.
umask 027
printf 'CALLBACK_URL_BASE=%q\nCALLBACK_SECRET=%q\n' "${CALLBACK_URL_BASE:?}" "${CALLBACK_SECRET:?}" > /etc/target/callback.env
chown root:rundeck /etc/target/callback.env
umask 022

ssh-keygen -A >/dev/null
[ -f /srv/status/index.html ] || su rundeck -c '/usr/local/bin/record-request --render'

/usr/sbin/sshd
exec nginx -g 'daemon off;'
