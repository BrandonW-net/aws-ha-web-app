#!/bin/bash
# Project 1 HA web app - launch template user data
# Installs Apache and serves a plain page showing THIS instance's ID + Availability Zone.
# Refreshing the ALB should show different IDs/AZs = proof of load balancing across 2 AZs.

dnf update -y
dnf install -y httpd
systemctl enable --now httpd

# Amazon Linux 2023 requires IMDSv2 (token-based metadata)
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
INSTANCE_ID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/placement/availability-zone)
HOSTNAME=$(hostname)

cat > /var/www/html/index.html <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>HA Web App</title>
</head>
<body>
  <h1>Highly Available Web App</h1>
  <p>This request was served by:</p>
  <pre>
Instance ID:       $INSTANCE_ID
Availability Zone: $AZ
Hostname:          $HOSTNAME
  </pre>
  <hr>
  <p>Refresh to hit a different instance behind the load balancer.</p>
</body>
</html>
EOF
