#!/bin/bash
cd ~/bbg677/frontend
nohup npm run dev >> ~/bbg677/frontend/frontend.log 2>&1 &
echo "Frontend PID: $!"
sleep 8
curl -s http://localhost:5173/ | head -5 | grep -v '<!DOCTYPE'
echo "Frontend started at http://localhost:5173"
