#!/bin/bash
set -e

# Move to frontend directory/path to env
cd "$(dirname "$0")/.."
cd frontend

env_file=".env"

# Ensure the .env file exists
if [ ! -f "$env_file" ]; then
  echo "Creating new .env file..."
  touch "$env_file"
fi

# Replace or insert the environment variables
# Using quotes and escaping for CI safety
sed -i "s|VITE_BACKEND_API_URL=.*|VITE_BACKEND_API_URL=${VITE_BACKEND_API_URL}|g" "$env_file" || echo "VITE_BACKEND_API_URL=${VITE_BACKEND_API_URL}" >> "$env_file"
sed -i "s|VITE_USER_POOL_ID=.*|VITE_USER_POOL_ID=${VITE_USER_POOL_ID}|g" "$env_file" || echo "VITE_USER_POOL_ID=${VITE_USER_POOL_ID}" >> "$env_file"
sed -i "s|VITE_USER_POOL_CLIENT_ID=.*|VITE_USER_POOL_CLIENT_ID=${VITE_USER_POOL_CLIENT_ID}|g" "$env_file" || echo "VITE_USER_POOL_CLIENT_ID=${VITE_USER_POOL_CLIENT_ID}" >> "$env_file"
sed -i "s|VITE_AWS_REGION=.*|VITE_AWS_REGION=${VITE_AWS_REGION}|g" "$env_file" || echo "VITE_AWS_REGION=${VITE_AWS_REGION}" >> "$env_file"

echo "✅ Environment variables written to $env_file"
cat "$env_file"

# Run build with development mode enabled
NODE_ENV=development npm run build