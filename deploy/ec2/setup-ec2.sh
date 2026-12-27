#!/bin/bash
# One-time server setup for Ubuntu Server 24.04 on EC2.
# Paste this whole file into "Advanced details > User data" when you launch the instance;
# it runs once, as root, on first boot. Progress log: /var/log/cloud-init-output.log
set -euxo pipefail

export DEBIAN_FRONTEND=noninteractive

# 1. Security updates now; Ubuntu's unattended-upgrades keeps installing them daily after this.
apt-get update
apt-get -y upgrade
apt-get install -y ca-certificates curl git unzip cron

# 2. Docker Engine + Compose + Buildx from Docker's official apt repository
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
. /etc/os-release
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
  > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker

# 3. AWS CLI v2 (used by the S3 backup script; credentials come from the instance's IAM role)
snap install aws-cli --classic

# 4. 2 GB swap: building the Java and React images needs more than the 2 GB of RAM a t3.small has
if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# 5. Folder for the app (you clone the repo into it after connecting with Session Manager)
mkdir -p /opt/taskflow
