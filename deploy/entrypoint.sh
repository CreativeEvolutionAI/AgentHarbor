#!/bin/sh
set -eu
test -f /keys/authorized_keys && test -s /keys/authorized_keys || { echo 'Missing public key file'; exit 1; }
install -m 0644 -o root -g root /keys/authorized_keys /etc/ssh/dev_keys
ssh-keygen -l -f /etc/ssh/dev_keys >/dev/null
mkdir -p /run/sshd
chmod 700 /hostkeys
if [ ! -e /hostkeys/ed25519 ]; then
    ssh-keygen -q -t ed25519 -N '' -f /hostkeys/ed25519
fi
ssh-keygen -lf /hostkeys/ed25519.pub
# Linux OpenSSH treats a locked passwd entry as disabled even with public-key auth.
printf 'dev:%s\n' "$(head -c 48 /dev/urandom | base64)" | chpasswd
chown dev:dev /home/dev
chmod 700 /home/dev
su -s /bin/sh dev -c 'test -w /projects' || { echo 'Grant UID 1000 write access to the projects share'; exit 1; }
/usr/sbin/sshd -t
exec /usr/sbin/sshd -D -e
