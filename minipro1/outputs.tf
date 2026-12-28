# output "EC2_public_ip" {
#     value = 
# }

# 10. EC2 Public IP 출력
output "public_ip" {
  value = aws_instance.myDevEC2.public_ip
}

# 11. 웹 접속 주소 출력
output "web_url" {
  value = "http://${aws_instance.myDevEC2.public_ip}"
}

output "EC2_ssh_uri" {
  value = "ssh -i ~/.ssh/id_ed25519 ec2-user@${aws_instance.myDevEC2.public_ip}"

}