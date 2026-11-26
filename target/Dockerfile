# The "somewhere else" machine: Rundeck connects here over SSH and runs the job steps.
# nginx serves a status page that shows every request APEX sent.
FROM debian:bookworm-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends openssh-server nginx curl ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --create-home --shell /bin/bash rundeck \
 && mkdir -p /run/sshd /srv/status /etc/target \
 && chown rundeck:rundeck /srv/status \
 && rm -f /etc/nginx/sites-enabled/default

COPY sshd_config /etc/ssh/sshd_config.d/10-target.conf
COPY nginx-status.conf /etc/nginx/conf.d/status.conf
COPY record-request report-status /usr/local/bin/
COPY entrypoint.sh /entrypoint.sh
RUN chmod 755 /usr/local/bin/record-request /usr/local/bin/report-status /entrypoint.sh

EXPOSE 22 80
ENTRYPOINT ["/entrypoint.sh"]
