# InvisiRay Security Scanning POC

## Overview

This repository contains a Proof of Concept (POC) implementation for integrating **InvisiRay** security scanning into a CI/CD pipeline using AWS CodeBuild. InvisiRay is a comprehensive security scanning solution that provides runtime security analysis and vulnerability detection for applications and infrastructure.

## Project Structure

```
invisiray_poc/
├── buildspec.yml          # AWS CodeBuild specification file
├── run.sh                 # PSE proxy setup and configuration script
├── end.sh                 # Cleanup and notification script
├── .env                   # Environment configuration file
└── README.md              # This documentation file
```

## Architecture Overview

The POC implements a three-phase security scanning workflow:

### 1. Pre-Build Phase: Environment Setup
- Downloads and executes the InvisiRay startup script from S3
- Installs necessary dependencies and configures the scanning environment
- Sets up proxy configuration and security certificates

### 2. Build Phase: Security Scanning
- Downloads project-specific scanning configuration from S3
- Configures InvisiRay with project policies and scanning rules
- Executes the step-engine to perform comprehensive security analysis
- Generates scanning artifacts and reports

### 3. Post-Build Phase: Cleanup
- Performs environment cleanup
- Sends completion notifications
- Removes temporary configurations and certificates

## Key Components

### AWS CodeBuild Integration (`buildspec.yml`)

The buildspec.yml file defines the complete CI/CD integration workflow:

- **Environment Variables**: Configure API endpoints, Docker images, and authentication tokens
- **Build Phases**: Define sequential steps for setup, scanning, and cleanup
- **S3 Integration**: Download scanning configurations and runtime scripts
- **Docker Integration**: Manage PSE proxy containers for secure scanning

### Proxy Security Engine (PSE) Scripts

#### `run.sh` - PSE Setup Script
This script handles the initial setup of the Proxy Security Engine:

- **Package Installation**: Installs required system packages (iptables, curl, wget, etc.)
- **Proxy Configuration**: Discovers and configures PSE proxy IP addresses
- **Certificate Management**: Downloads and installs custom CA certificates
- **Environment Setup**: Configures proxy environment variables and SSL settings
- **Java/Maven Integration**: Sets up JVM truststore for Java applications
- **Notification**: Sends start notification to the InvisiRay platform

Key features:
- Multi-platform support (Alpine Linux with apk, Ubuntu/Debian with apt-get)
- Automatic PSE container discovery via Docker inspection
- SSL certificate chain management for secure communications
- Comprehensive environment variable configuration

#### `end.sh` - Cleanup and Notification Script
This script handles post-scanning cleanup and notifications:

- **Completion Notification**: Sends build completion status to InvisiRay platform
- **Proxy Cleanup**: Removes proxy environment variables and configurations
- **iptables Cleanup**: Removes custom iptables rules if configured
- **Certificate Cleanup**: Removes custom certificates from the system CA store
- **IPv6 Re-enablement**: Restores IPv6 functionality if it was disabled

## Environment Configuration

### Required Environment Variables

The following environment variables must be configured in AWS CodeBuild:

```bash
# InvisiRay API Configuration
API_URL="https://app.dev.invisirisk.com"
POLICY_URL="https://app.dev.invisirisk.com"

# Docker Image Configuration
IR_PSE_IMAGE="282904853176.dkr.ecr.us-west-2.amazonaws.com/invisirisk/pse-proxy:latest"

# Authentication (Set via CodeBuild Environment Variables)
APP_TOKEN="your-application-token"
IR_TOKEN="your-ecr-access-token"
```

### Local Environment File (`.env`)

The `.env` file contains local development configuration:

```bash
API_URL=https://api.dev.invisirisk.com
IR_PSE_IMAGE=282904853176.dkr.ecr.us-west-2.amazonaws.com/invisirisk/pse-proxy:dev-test
API_KEY=
```

## AWS Resources Required

### S3 Bucket Structure
The POC requires access to an S3 bucket with the following structure:

```
s3://s3-source-code-dev-us-west-1/
├── startup.sh                    # InvisiRay installation script
├── run.sh                        # PSE setup script
├── end.sh                        # Cleanup script
└── scanner/
    └── [project-id]/
        └── [scanner-config].zip  # Project-specific scanning configuration
```

### ECR Repository
- Docker image repository for PSE proxy containers
- Requires appropriate IAM permissions for image pulling

### CodeBuild Project Requirements
- IAM role with permissions for:
  - S3 bucket access (read)
  - ECR repository access (pull)
  - Docker daemon access
  - Network configuration for proxy setup

## Security Considerations

### Network Security
- All traffic is routed through the PSE proxy for analysis
- Custom CA certificates ensure secure communication with InvisiRay services
- iptables rules can be configured for advanced traffic routing

### Authentication
- Tokens should be stored as CodeBuild environment variables (encrypted)
- ECR authentication is handled via IAM roles
- API authentication uses secure token-based authentication

### Data Privacy
- Scanning artifacts are temporarily stored and can be configured for retention
- Network traffic analysis is performed in a controlled environment
- Cleanup scripts ensure no sensitive data persists after scanning

## Usage Instructions

### Setting up AWS CodeBuild

1. **Create CodeBuild Project**:
   ```bash
   aws codebuild create-project \
     --name "invisiray-security-scan" \
     --source type=GITHUB,location=https://github.com/your-org/your-repo \
     --artifacts type=NO_ARTIFACTS \
     --environment type=LINUX_CONTAINER,image=aws/codebuild/standard:5.0 \
     --service-role arn:aws:iam::account:role/CodeBuildServiceRole
   ```

2. **Configure Environment Variables**:
   - Set `APP_TOKEN` and `IR_TOKEN` as encrypted environment variables
   - Configure other variables as needed for your environment

3. **Set up IAM Permissions**:
   - Ensure CodeBuild role has access to required S3 buckets and ECR repositories
   - Configure VPC settings if required for network access

### Running Locally (Development)

For local development and testing:

1. **Install Dependencies**:
   ```bash
   # Install Docker and AWS CLI
   sudo apt-get update
   sudo apt-get install docker.io awscli
   ```

2. **Configure AWS Credentials**:
   ```bash
   aws configure
   ```

3. **Set Environment Variables**:
   ```bash
   export APP_TOKEN="your-token"
   export IR_TOKEN="your-ecr-token"
   ```

4. **Execute Scanning**:
   ```bash
   # Download and execute startup script
   aws s3 cp s3://s3-source-code-dev-us-west-1/startup.sh .
   chmod +x startup.sh
   ./startup.sh
   
   # Run the scanning process
   # (Follow the build phase commands from buildspec.yml)
   ```

## Troubleshooting

### Common Issues

1. **Docker Container Not Found**:
   - Verify PSE image is available and accessible
   - Check ECR authentication and permissions
   - Ensure Docker daemon is running

2. **Certificate Issues**:
   - Verify custom CA certificate download from `https://pse.invisirisk.com/ca`
   - Check certificate installation in system CA store
   - Validate SSL_CERT_FILE environment variable

3. **Network Connectivity**:
   - Verify proxy configuration and IP address discovery
   - Check iptables rules if custom routing is configured
   - Validate no_proxy settings for local services

4. **S3 Access Issues**:
   - Verify IAM permissions for S3 bucket access
   - Check bucket policy and object permissions
   - Validate AWS credentials configuration

### Debug Commands

```bash
# Check Docker containers
docker ps -a

# Verify proxy settings
env | grep -i proxy

# Check certificate installation
ls -la /usr/local/share/ca-certificates/
update-ca-certificates --fresh

# Test network connectivity
curl -v https://app.dev.invisirisk.com

# Check iptables rules
iptables -L -n -v
iptables -t nat -L -n -v
```

## Development and Customization

### Extending the POC

1. **Custom Scanning Policies**: Modify the `plan.yml` configuration to add custom scanning rules
2. **Additional Cleanup**: Extend `end.sh` with project-specific cleanup requirements
3. **Enhanced Monitoring**: Add logging and monitoring integrations
4. **Multi-Environment Support**: Configure different environments (dev, staging, prod)

### Integration with Other CI/CD Systems

The core scripts (`run.sh`, `end.sh`) can be adapted for use with:
- Jenkins pipelines
- GitLab CI/CD
- GitHub Actions
- Azure DevOps

## Support and Documentation

For additional support and documentation:

- **InvisiRay Documentation**: Contact InvisiRay support team
- **AWS CodeBuild Documentation**: [AWS CodeBuild User Guide](https://docs.aws.amazon.com/codebuild/)
- **Docker Documentation**: [Docker Official Documentation](https://docs.docker.com/)

## License

This POC is provided for evaluation and testing purposes. Please refer to InvisiRay licensing terms for production usage.

---

**Note**: This is a POC implementation. For production deployments, additional security hardening, error handling, and monitoring should be implemented based on your organization's requirements.
