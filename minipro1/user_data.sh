#!/bin/bash
# plugin-core 설치
sudo dnf -y install dnf-plugins-core
sudo dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
# docker 설치
sudo dnf install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker

sudo dnf install -y httpd
echo myDevEC2 | sudo tee -a /var/www/html/index.html
sydo systemctl enable --now 

