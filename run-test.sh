#!/bin/bash

# Ensure Docker stack is up
echo "Ensuring metrics stack is running..."
docker-compose up -d

# Run k6 test
echo "Starting k6 load test..."
k6 run --out influxdb=http://localhost:8086/k6 load-test.js

# Auto view result
echo "Test finished. Opening Grafana dashboard..."
open "http://localhost:3000/d/k6-load-testing-results?orgId=1&refresh=5s&from=now-5m&to=now"
