#!/bin/bash
sudo apt update
sudo apt install -y apache2
echo 'HELLO' > /var/www/html/index.html
systemctl enable --now apache2