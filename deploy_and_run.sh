#!/bin/bash
set -e

# EPICS Archiver Appliance - Automated Build and Deploy Script
# This script automates the complete workflow: build -> extract -> deploy -> run

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROJECT_ROOT="/home/fhi-work/Desktop/GIT-REPO/epicsarchiverap"
DEPLOY_DIR="${PROJECT_ROOT}/deploy/archiver"
TOMCAT_DISTRIBUTION="${PROJECT_ROOT}/deploy/apache-tomcat-9.0.109.tar.gz"
PYENV_ENV="camels@3.11.3"

# Function to print colored output
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Function to safely stop Tomcat instances
safe_stop_tomcat() {
    local tomcat_dir="$1"
    if [ -d "$tomcat_dir" ]; then
        print_status "Stopping any existing Tomcat instances in $tomcat_dir"
        cd "$tomcat_dir"
        for tomcatfolder in apache-tomcat*; do
            if [ -d "$tomcatfolder" ] && [ -f "$tomcatfolder/bin/catalina.sh" ]; then
                print_status "Attempting to stop $tomcatfolder"
                # Check if Tomcat is actually running before trying to stop it
                if pgrep -f "catalina" > /dev/null; then
                    "$tomcatfolder/bin/catalina.sh" stop || print_warning "Failed to stop $tomcatfolder gracefully"
                    sleep 5
                else
                    print_status "$tomcatfolder is not running, skipping stop"
                fi
            fi
        done
        cd - > /dev/null
    fi
}

# Function to clean up old deployment
cleanup_old_deployment() {
    if [ -d "$DEPLOY_DIR/quickstart_tomcat" ]; then
        print_status "Cleaning up old deployment"
        safe_stop_tomcat "$DEPLOY_DIR/quickstart_tomcat"
        sleep 2
        rm -rf "$DEPLOY_DIR/quickstart_tomcat"
        print_success "Old deployment cleaned up"
    fi
}

# Function to build the application
build_application() {
    print_status "Building EPICS Archiver Appliance..."
    
    # Activate pyenv environment
    if command_exists pyenv; then
        print_status "Activating pyenv environment: $PYENV_ENV"
        eval "$(pyenv init -)"
        pyenv activate "$PYENV_ENV" || print_warning "Failed to activate pyenv environment"
    else
        print_warning "pyenv not found, continuing without it"
    fi
    
    # Build the application
    cd "$PROJECT_ROOT"
    print_status "Running Gradle build (skipping tests)..."
    ./gradlew buildRelease -x test
    
    if [ $? -eq 0 ]; then
        print_success "Build completed successfully"
    else
        print_error "Build failed"
        exit 1
    fi
}

# Function to extract and deploy
deploy_application() {
    print_status "Deploying application..."
    
    # Check if distribution file exists
    local dist_file=$(find "$PROJECT_ROOT/build/distributions" -name "*.tar.gz" | head -1)
    if [ -z "$dist_file" ]; then
        print_error "No distribution file found in build/distributions/"
        exit 1
    fi
    
    print_status "Found distribution: $(basename "$dist_file")"
    
    # Clean up old deployment
    cleanup_old_deployment
    
    # Create deploy directory if it doesn't exist
    mkdir -p "$DEPLOY_DIR"
    
    # Extract the distribution
    print_status "Extracting distribution to $DEPLOY_DIR"
    tar -xzf "$dist_file" -C "$DEPLOY_DIR" --strip-components=1
    
    # Check if Tomcat distribution exists
    if [ ! -f "$TOMCAT_DISTRIBUTION" ]; then
        print_error "Tomcat distribution not found at: $TOMCAT_DISTRIBUTION"
        print_status "Please ensure apache-tomcat-9.0.109.tar.gz is in the deploy directory"
        exit 1
    fi
    
    print_success "Application deployed successfully"
}

# Function to run the application
run_application() {
    print_status "Starting EPICS Archiver Appliance..."
    
    cd "$DEPLOY_DIR"
    
    # Use improved quickstart script if available, otherwise use the original
    if [ -f "$PROJECT_ROOT/quickstart_improved.sh" ]; then
        print_status "Using improved quickstart script"
        cp "$PROJECT_ROOT/quickstart_improved.sh" "$DEPLOY_DIR/quickstart.sh"
        chmod +x quickstart.sh
    elif [ ! -f "quickstart.sh" ]; then
        print_error "quickstart.sh not found in $DEPLOY_DIR"
        exit 1
    else
        print_status "Using original quickstart script"
        chmod +x quickstart.sh
    fi
    
    # Run quickstart with background option
    print_status "Running quickstart script..."
    ./quickstart.sh -s "$(basename "$TOMCAT_DISTRIBUTION")"
    
    if [ $? -eq 0 ]; then
        print_success "EPICS Archiver Appliance started successfully!"
        print_status "You can access it at: http://localhost:17665"
        print_status "Management interface: http://localhost:17665/mgmt/ui/index.html"
    else
        print_error "Failed to start the application"
        exit 1
    fi
}

# Function to show usage
show_usage() {
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  --build-only     Only build the application"
    echo "  --deploy-only    Only deploy (skip build)"
    echo "  --run-only       Only run (skip build and deploy)"
    echo "  --clean          Clean up old deployment before starting"
    echo "  --help           Show this help message"
    echo ""
    echo "Default behavior: build -> deploy -> run"
}

# Main function
main() {
    local build_only=false
    local deploy_only=false
    local run_only=false
    local clean_only=false
    
    # Parse command line arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --build-only)
                build_only=true
                shift
                ;;
            --deploy-only)
                deploy_only=true
                shift
                ;;
            --run-only)
                run_only=true
                shift
                ;;
            --clean)
                clean_only=true
                shift
                ;;
            --help)
                show_usage
                exit 0
                ;;
            *)
                print_error "Unknown option: $1"
                show_usage
                exit 1
                ;;
        esac
    done
    
    print_status "EPICS Archiver Appliance - Automated Build and Deploy"
    print_status "Project root: $PROJECT_ROOT"
    print_status "Deploy directory: $DEPLOY_DIR"
    echo ""
    
    # Execute based on options
    if [ "$clean_only" = true ]; then
        cleanup_old_deployment
        print_success "Cleanup completed"
        exit 0
    fi
    
    if [ "$run_only" = true ]; then
        run_application
    elif [ "$deploy_only" = true ]; then
        deploy_application
        run_application
    elif [ "$build_only" = true ]; then
        build_application
    else
        # Default: build -> deploy -> run
        build_application
        deploy_application
        run_application
    fi
}

# Run main function with all arguments
main "$@"
