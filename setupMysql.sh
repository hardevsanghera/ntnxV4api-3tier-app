#!/bin/bash
set -ex

sudo dnf clean all
sudo dnf upgrade -y
sudo dnf clean all
sudo dnf makecache
sudo dnf install -y https://dev.mysql.com/get/mysql84-community-release-el9-1.noarch.rpm
sudo dnf install -y mysql-community-server

sudo setenforce 0
sudo sed -i 's/enforcing/disabled/g' /etc/selinux/config /etc/selinux/config
sudo systemctl stop firewalld || true
sudo systemctl disable firewalld || true

sudo /bin/systemctl start mysqld
sudo /bin/systemctl enable mysqld

# Do not expose passwords through set -x output
set +x
TEMP_PASSWORD="$(sudo awk -F'root@localhost: ' \
  '/temporary password is generated for root@localhost:/ {print $2}' \
  /var/log/mysqld.log | tail -n 1)"

# Set the permanent MySQL root password
MYSQL_PWD="$TEMP_PASSWORD" mysql --connect-expired-password -u root <<SQL
ALTER USER 'root'@'localhost'
  IDENTIFIED BY '$1';
SQL

# Create the application database and user
MYSQL_PWD="$1" mysql -u root <<SQL
CREATE DATABASE IF NOT EXISTS \`${3}\`;

CREATE USER IF NOT EXISTS '$2'@'%'
  IDENTIFIED BY '$1';

ALTER USER '$2'@'%'
  IDENTIFIED BY '$1';

DELETE FROM mysql.user WHERE User='';
DELETE FROM mysql.db WHERE Db='test' OR Db='test\_%';

GRANT ALL PRIVILEGES
  ON \`${3}\`.*
  TO '${2}'@'%';

DROP DATABASE IF EXISTS test;
FLUSH PRIVILEGES;
SQL

unset TEMP_PASSWORD MYSQL_PWD
set -x