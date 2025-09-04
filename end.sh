#!/bin/sh

build_url=https://build.com/`hostname`
status="success"

# Construct query parameters
query="build_url=$build_url&status=$status"

echo "Sending PSE end notification..."
echo "Request URL: https://pse.invisirisk.com/end"
echo "Request data: $query"

echo "activating environment variables"
cat $STEP_ENV
. $STEP_ENV

echo "--------------------------------"

echo "--------------------------------"
env
echo "----------------------------------"

RESPONSE=$(curl -X POST "https://pse.invisirisk.com/end" \
      -H 'Content-Type: application/x-www-form-urlencoded' \
      -H 'User-Agent: pse-action' \
      -d "$query" \
      -k --tlsv1.2 --insecure \
      --connect-timeout 5 \
      --retry 3 --retry-delay 2 --max-time 10 \
      -s -w "\n%{http_code}" 2>&1)

# Parse response and status code
HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
RESPONSE_BODY=$(echo "$RESPONSE" | sed '$d')

echo "HTTP Status Code: $HTTP_CODE"
echo "Response Body: $RESPONSE_BODY"

# Check if request was successful
if [ "$HTTP_CODE" -ge 200 ] && [ "$HTTP_CODE" -lt 300 ]; then
    echo "PSE end notification sent successfully"
else
    echo "WARNING: PSE end notification failed with status code $HTTP_CODE"
    if [ -n "$RESPONSE_BODY" ]; then
        echo "Error details: $RESPONSE_BODY"
    fi
fi


run_with_privilege() {
  if [ "$(id -u)" = "0" ]; then
    # Running as root (common in containers), execute directly
    "$@"
  else
    # Not running as root, use sudo
    sudo "$@"
  fi
}

cleanup_iptables() {
  echo "Cleaning up iptables rules"

  # Remove iptables rules
  if run_with_privilege iptables -t nat -L pse >/dev/null 2>&1; then
    run_with_privilege iptables -t nat -D OUTPUT -j pse 2>/dev/null || true
    run_with_privilege iptables -t nat -F pse 2>/dev/null || true
    run_with_privilege iptables -t nat -X pse 2>/dev/null || true
    echo "iptables rules removed successfully"
  else
    echo "No iptables rules to clean up"
  fi
}

# Function to clean up certificates
cleanup_certificates() {
  echo "Cleaning up certificates"

  # Remove PSE certificate from the Ubuntu CA store
  if [ -f /usr/local/share/ca-certificates/extra/pse.crt ]; then
    echo "Removing PSE certificate from CA store"
    run_with_privilege rm -f /usr/local/share/ca-certificates/extra/pse.crt
    echo "Running update-ca-certificates"
    run_with_privilege update-ca-certificates --fresh
    echo "PSE certificate removed"
  elif [ -f /etc/ssl/certs/pse.pem ]; then
    # Backward compatibility for old installations
    echo "Removing legacy PSE certificate"
    run_with_privilege rm -f /etc/ssl/certs/pse.pem
    run_with_privilege update-ca-certificates --fresh
    echo "Legacy PSE certificate removed"
  else
    echo "No PSE certificate found to clean up"
  fi

  # Clean up environment variables
  unset NODE_EXTRA_CA_CERTS
  unset REQUESTS_CA_BUNDLE

  # Re-enable IPv6 if it was disabled
  echo "Re-enabling IPv6"
  run_with_privilege sysctl -w net.ipv6.conf.all.disable_ipv6=0
  run_with_privilege sysctl -w net.ipv6.conf.default.disable_ipv6=0
  run_with_privilege sysctl -w net.ipv6.conf.lo.disable_ipv6=0

  echo "Certificate cleanup completed"
}



# Function to unset proxy environment variables
cleanup_proxy_variables() {
  echo "Cleaning up proxy environment variables..."
  
  # List of proxy variables to unset
  local proxy_vars="http_proxy HTTP_PROXY https_proxy HTTPS_PROXY no_proxy"
  
  # Unset environment variables
  for var in $proxy_vars; do
    if [ -n "$(eval echo \$$var)" ]; then
      echo "Unsetting $var (current value: $(eval echo \$$var))"
      unset "$var"
      
      # Verify the variable was unset
      if [ -z "$(eval echo \$$var)" ]; then
        echo "Successfully unset $var"
      else
        echo "WARNING: Failed to unset $var"
      fi
    else
      echo "$var is already unset or not defined"
    fi
  done
  
  # Remove proxy variables from STEP_ENV file
  if [ -f "$STEP_ENV" ]; then
    echo "Removing proxy variables from $STEP_ENV file..."
    
    # Create a backup first
    cp "$STEP_ENV" "${STEP_ENV}.backup" 2>/dev/null || true
    
    # Use in-place editing with sed to avoid file locking issues
    if command -v sed >/dev/null 2>&1; then
      # Remove lines that start with "export" followed by proxy variables
      sed -i '/^export \(http_proxy\|HTTP_PROXY\|https_proxy\|HTTPS_PROXY\|no_proxy\)=/d' "$STEP_ENV" 2>/dev/null
      
      if [ $? -eq 0 ]; then
        echo "Successfully removed proxy variables from $STEP_ENV using sed"
      else
        echo "WARNING: sed failed, trying alternative method..."
        
        # Fallback: Use grep and cat redirection
        TEMP_ENV=$(mktemp)
        if grep -v -E "^export (http_proxy|HTTP_PROXY|https_proxy|HTTPS_PROXY|no_proxy)=" "$STEP_ENV" > "$TEMP_ENV" 2>/dev/null; then
          cat "$TEMP_ENV" > "$STEP_ENV" 2>/dev/null && echo "Successfully updated $STEP_ENV with fallback method"
        else
          echo "WARNING: All methods failed to update $STEP_ENV file"
        fi
        rm -f "$TEMP_ENV"
      fi
    else
      echo "WARNING: sed not available, skipping STEP_ENV cleanup"
    fi
  else
    echo "STEP_ENV file not found: $STEP_ENV"
  fi
  
  echo "Proxy variables cleanup completed"
}

cleanup_proxy_variables
cleanup_iptables
cleanup_certificates
