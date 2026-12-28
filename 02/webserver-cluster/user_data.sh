#!/bin/bash
dnf install -y httpd
echo "MY ASG" > /var/www/html/index.html
systemctl enable --now httpd