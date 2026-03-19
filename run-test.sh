#!/bin/bash

# Configuration
CONFIG_FILE="slaves.json"
SCRIPT_FILE="load-test.js"

# 1. Detect Master IP (for slaves to report back)
MASTER_IP=$(ipconfig getifaddr en0 || ifconfig | grep "inet " | grep -v 127.0.0.1 | head -n 1 | awk '{print $2}')
echo ">>> Master IP detected: $MASTER_IP"

# 2. Ensure Master metrics stack is running
echo ">>> Ensuring Master metrics stack is running..."
docker-compose up -d influxdb grafana

# 3. Read and process slaves
if [ ! -f "$CONFIG_FILE" ]; then
    echo "Error: $CONFIG_FILE not found."
    exit 1
fi

echo ">>> Orchestrating slaves from $CONFIG_FILE..."

# Get enabled slaves using jq
slaves=$(jq -c '.[] | select(.enabled == true)' "$CONFIG_FILE")

if [ -z "$slaves" ]; then
    echo "No enabled slaves found in $CONFIG_FILE. Running locally for safety..."
    k6 run --out influxdb=http://localhost:8086/k6 "$SCRIPT_FILE"
else
    while IFS= read -r slave; do
        NAME=$(echo "$slave" | jq -r '.name')
        TYPE=$(echo "$slave" | jq -r '.type')
        
        echo "Processing Slave: $NAME ($TYPE)"
        
        if [ "$TYPE" == "docker" ]; then
            echo "  -> Launching local docker slave: $NAME"
            docker rm -f "$NAME" 2>/dev/null
            docker run -d --name "$NAME" \
                -v "$(pwd)":/scripts \
                -e NODE_ID="$NAME" \
                loadimpact/k6 run --out influxdb=http://"$MASTER_IP":8086/k6 /scripts/"$SCRIPT_FILE"
                
        elif [ "$TYPE" == "ssh" ]; then
            S_USER=$(echo "$slave" | jq -r '.user')
            S_HOST=$(echo "$slave" | jq -r '.host')
            S_PATH=$(echo "$slave" | jq -r '.path')
            
            echo "  -> Transferring script to SSH slave: $S_HOST"
            ssh "$S_USER@$S_HOST" "mkdir -p $S_PATH"
            scp "$SCRIPT_FILE" "$S_USER@$S_HOST:$S_PATH/"
            
            echo "  -> Launching SSH slave: $NAME"
            ssh "$S_USER@$S_HOST" "NODE_ID=$NAME k6 run --out influxdb=http://$MASTER_IP:8086/k6 $S_PATH/$SCRIPT_FILE" &
        fi
    done <<< "$slaves"
fi

# 4. Final step
echo ">>> All triggered. Monitor results at http://localhost:3000/d/k6-load-testing-results?orgId=1&refresh=5s&from=now-5m&to=now"
open "http://localhost:3000/d/k6-load-testing-results?orgId=1&refresh=5s&from=now-5m&to=now"
