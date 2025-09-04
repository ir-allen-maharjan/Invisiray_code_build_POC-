#!/bin/sh

## Setup

# Array of packages to install
packages="iptables curl wget nano ca-certificates" # Add or remove packages as needed

# Function to install packages using apk
install_with_apk() {
    echo "Installing packages using apk..."
    apk update
    for package in $packages; do
        echo "Installing $package..."
        apk add "$package"
    done
}

# Function to install packages using apt-get
install_with_apt() {
    echo "Installing packages using apt-get..."
    apt-get update
    for package in $packages; do
        echo "Installing $package..."
        apt-get install -y "$package"
    done
}

# Check if apk is available
if command -v apk >/dev/null 2>&1; then
    install_with_apk
# If apk is not available, check if apt-get is available
elif command -v apt-get >/dev/null 2>&1; then
    install_with_apt
else
    echo "Error: Neither apk nor apt-get package manager found."
    exit 1
fi

echo "All packages installation completed."

# Get the IP address of pse-proxy
PSE_IP=$(getent hosts pse | awk '{ print $1 }')

echo "PSE_IP: $PSE_IP"

if [ -z "$PSE_IP" ]; then
    # The name of the image you are searching for
#    IMAGE_NAME="your-proxy-image:latest"

    echo "Searching for a container running from image: $IR_PSE_IMAGE"

    # Step 1: Find the ID of the first running container from the image.
    # The '-q' flag makes the output "quiet", returning only the ID.
    CONTAINER_ID=$(docker ps -q --filter "ancestor=$IR_PSE_IMAGE")

    # Check if a container was found
    if [ -z "$CONTAINER_ID" ]; then
      echo "Error: No running container found for image $IR_PSE_IMAGE"
      exit 1
    fi

    echo "Found container with ID: $CONTAINER_ID"

    # Step 2: Inspect the container using its ID to get the IP address.
    IP_ADDRESS=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' $CONTAINER_ID)

    echo "IP Address is: $IP_ADDRESS"
    export http_proxy="http://$IP_ADDRESS:3128"
    export HTTP_PROXY="http://$IP_ADDRESS:3128"
    export https_proxy="http://$IP_ADDRESS:3128"
    export HTTPS_PROXY="http://$IP_ADDRESS:3128"

fi

export http_proxy="http://$PSE_IP:3128"
export HTTP_PROXY="http://$PSE_IP:3128"
export https_proxy="http://$PSE_IP:3128"
export HTTPS_PROXY="http://$PSE_IP:3128"
export no_proxy="app.invisirisk.com,localhost,127.0.0.1,runner:8000"
echo "export http_proxy=http://$PSE_IP:3128" >>$STEP_ENV
echo "export HTTP_PROXY=http://$PSE_IP:3128" >>$STEP_ENV
echo "export https_proxy=http://$PSE_IP:3128" >>$STEP_ENV
echo "export HTTPS_PROXY=http://$PSE_IP:3128" >>$STEP_ENV
echo "export no_proxy=app.invisirisk.com,localhost,127.0.0.1,localhost:8000" >>$STEP_ENV
#echo "Setting up iptables..."
#iptables -L -n -v
#iptables -t nat -N pse
#iptables -t nat -A OUTPUT -j pse
#iptables -t nat -A pse -p tcp --dport 443 -j DNAT --to-destination "$PSE_IP:12345"
#echo "Iptables setup completed."

iptables -L -n -v

## Certificate

echo "Setting up custom certificate in Docker container..."

# Download the certificate
curl -v -L -k -s -o /tmp/pse.crt https://pse.invisirisk.com/ca
if command -v apt-get >/dev/null 2>&1; then
    cp /tmp/pse.crt /usr/local/share/ca-certificates/pse.crt
elif command -v apk >/dev/null 2>&1; then
    cp /tmp/pse.crt /usr/local/share/ca-certificates/pse.crt
fi
echo "CA certificate successfully retrieved and copied to /usr/local/share/ca-certificates/"
# Update the CA certificates
update-ca-certificates

CA_CERT_PATH="/etc/ssl/certs/pse.crt"

if [ -f "$CA_CERT_PATH" ]; then
  echo "CA certificate successfully installed at $CA_CERT_PATH"
else
  # Try to find the actual location
  CA_CERT_PATH=$(find /etc/ssl/certs -name "*pse*" | head -n 1)
  if [ -z "$CA_CERT_PATH" ]; then
    echo "WARNING: Could not locate installed CA certificate, using default path"
    CA_CERT_PATH="/etc/ssl/certs/pse.crt"
  else
    echo "Found CA certificate at $CA_CERT_PATH"
  fi
fi

# Set environment variables
echo "export SSL_CERT_FILE=$CA_CERT_PATH" >>$STEP_ENV
echo "export REQUESTS_CA_BUNDLE=$CA_CERT_PATH" >>$STEP_ENV
echo "export NODE_EXTRA_CA_CERTS=$CA_CERT_PATH" >>$STEP_ENV
echo "export GOFLAGS="-insecure"" >>$STEP_ENV
echo "Environment variables set for custom certificate."

  # Verify the certificate was properly installed
if command -v mvn >/dev/null 2>&1; then
    # Path to your custom certificate
    CUSTOM_CERT_PATH="/etc/ssl/certs/pse.pem"

    # Add the custom certificate to the JVM truststore
    JAVA_HOME=$(dirname $(dirname $(readlink -f $(which javac))))
    KEYTOOL="${JAVA_HOME}/bin/keytool"
    TRUSTSTORE="${JAVA_HOME}/lib/security/cacerts"
    TRUSTSTORE_PASS="changeit"


    # Check if the custom certificate is already imported
    if ! $KEYTOOL -list -keystore $TRUSTSTORE -storepass $TRUSTSTORE_PASS -alias custom-cert >/dev/null 2>&1; then
        $KEYTOOL -import -trustcacerts -keystore $TRUSTSTORE -storepass $TRUSTSTORE_PASS -alias custom-cert -file $CUSTOM_CERT_PATH -noprompt
        echo "Custom certificate imported to JVM truststore."
    else
        echo "Custom certificate already exists in JVM truststore."
    fi

    # Set MAVEN_OPTS to use the updated truststore
    export MAVEN_OPTS="-Djavax.net.ssl.trustStore=${TRUSTSTORE} -Djavax.net.ssl.trustStorePassword=${TRUSTSTORE_PASS}"
    echo "Maven configured to use custom certificate."
else
    echo "Maven is not installed."
fi

echo "Custom certificate setup in Docker container completed."

## Start

# Main function
main() {
    # Environment variables
    base="https://base-url/"
    repo="https://github-repo"
    build_id=$(hostname)
    build_url=https://pse.invisirisk.com/$(hostname)
    project=$(basename "$PWD")
    workflow="IR-StepEngine"
    builder_url="https://builder-url"
    scm="git"
    scm_commit="commit"
    scm_branch="branch"
    scm_origin="origin"

    # Construct query parameters
    query="builder=github&build_id=$build_id&build_url=$build_url&project=$project&workflow=$workflow&builder_url=$builder_url&scm=$scm&scm_commit=$scm_commit&scm_branch=$scm_branch&scm_origin=$scm_origin"

    # Perform HTTP POST request using curl
    echo "Sending POST request..."

    RESPONSE=$(curl -X POST "https://pse.invisirisk.com/start" \
        -H 'Content-Type: application/x-www-form-urlencoded' \
        -H 'User-Agent: pse-action' \
        -d "$query" \
        -k \
        --connect-timeout 5 \
        --retry 3 --retry-delay 2 --max-time 10 \
        -s -w "\n%{http_code}" 2>&1)

}

# Execute main function
main
