#!/bin/bash
set -e

#Setup reverse ssh tunnel to link aws webservers to the backend database server.
#This is a simple way to link the tiers - no need for a site2site VPN.
#Target is an aws ec2 instance
#$1 is the webadmin password
#$2 is the IP of the targeted webserver
#hardev@nutanix.com Nov '26

sudo yum install -y sshpass

webserver="$2"
echo "Establishing database tunnel for $webserver"

for attempt in {1..60}; do
    if SSHPASS="$1" sshpass -e ssh \
        -o StrictHostKeyChecking=no \
        -o ConnectTimeout=5 \
        -o ExitOnForwardFailure=yes \
        -o ServerAliveInterval=30 \
        -o ServerAliveCountMax=3 \
        -f -N \
        -R 5555:127.0.0.1:3306 \
        "webadmin@$webserver"; then
        echo "Database tunnel established for $webserver"
        exit 0
    fi

    echo "SSH tunnel attempt $attempt failed for $webserver; retrying"
    sleep 5
done

echo "Failed to establish the database tunnel for $webserver after 5 minutes" >&2
exit 1