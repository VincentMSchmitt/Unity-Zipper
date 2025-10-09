#!/usr/bin/env bash
# ========================================================================
# Unity Zip with Spinner
# Creates a clean Unity project ZIP for sharing
#
# Version 4.5
# - Fixed spinner for copy & zip in quiet/normal mode
# - Normal/quiet mode now works
# - Verbose prints actual filenames relative to project
# ========================================================================

#set -e

# --- Dependencies ---
if du --version >/dev/null 2>&1; then
    DU_BYTES="du -sb"
else
    DU_BYTES="du -sk"
fi

# --- Colors ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# --- Defaults ---
COMPRESSION_LEVEL=6
INCLUDE_META=true
VERBOSE=false
QUIET=false
OUTPUT_PATH=""
EXCLUDE_PATTERNS=(
    "Library/"
    "Logs/"
    "obj/"
    "Build/"
    "Builds/"
    "Temp/"
    "*.tmp"
    "*.temp" 
    "*.log"
    "*.csproj"
    "*.sln"
    ".vs/"
    ".vscode/"
)

# --- Simple Spinner ---
hide_cursor() { tput civis; }
show_cursor() { tput cnorm; }

show_spinner() {
    local message="$1"
    local pid=$2
    
    hide_cursor
    local spin='-\|/'
    local i=0
    while kill -0 "$pid" 2>/dev/null; do
        i=$(( (i + 1) % 4 ))
        printf "\r%c %s..." "${spin:$i:1}" "$message"
        sleep 0.1
    done
    printf "\r${GREEN}✓${NC} %s completed\n" "$message"
    show_cursor
}

# --- Logging ---
log_step() { [ "$QUIET" = false ] && echo -e "$@"; }
log_verbose() { [ "$VERBOSE" = true ] && [ "$QUIET" = false ] && echo -e "$@"; }
log_always() { echo -e "$@"; }  # For errors and critical info that should always show

# --- File size formatting ---
format_size() {
    local size=$1
    if [ "$size" -gt 1073741824 ]; then
        LC_NUMERIC=C awk "BEGIN {printf \"%.2f GB\", $size/1073741824}"
    elif [ "$size" -gt 1048576 ]; then
        LC_NUMERIC=C awk "BEGIN {printf \"%.2f MB\", $size/1048576}"
    elif [ "$size" -gt 1024 ]; then
        LC_NUMERIC=C awk "BEGIN {printf \"%.2f KB\", $size/1024}"
    else
        printf "%d B" "$size"
    fi
}

# --- Help ---
show_help() {
    local cmd=$(basename "$0")
    echo "Unity Zipper - Create clean, shareable Unity project archives"
    echo
    echo -e "${BOLD}USAGE:${NC}"
    echo "    $cmd <project-folder> [OPTIONS]"
    echo
    echo -e "${BOLD}OPTIONS:${NC}"
    echo -e "    ${GREEN}-c, --compression${NC} <0-9>   Set compression level (default: 6)"
    echo -e "    ${GREEN}-o, --output${NC} <path>       Specify output directory"
    echo -e "    ${GREEN}-i, --include-meta${NC}        Include .meta files (default)"
    echo -e "        ${GREEN}--no-include-meta${NC}     Exclude .meta files"
    echo -e "    ${GREEN}-v, --verbose${NC}             Print detailed info (files copied and zipped)"
    echo -e "    ${GREEN}-q, --quiet${NC}               Suppress all output except errors & summary"
    echo -e "    ${GREEN}-h, --help${NC}                Display this help"
    echo
    exit 0
}

# --- Cleanup ---
cleanup() {
    show_cursor
    [ -n "$STAGING_DIR" ] && [ -d "$STAGING_DIR" ] && rm -rf "$STAGING_DIR" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# --- Parse arguments ---
if [ $# -eq 0 ]; then
    echo -e "${RED}❌ Error: No project folder specified${NC}"
    echo "Use -h or --help for usage information"
    exit 1
fi

PROJECT_PATH=""
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help) show_help ;;
        -c|--compression)
            COMPRESSION_LEVEL="$2"
            [[ "$COMPRESSION_LEVEL" =~ ^[0-9]$ ]] || { echo -e "${RED}❌ Compression level must be 0-9${NC}"; exit 1; }
            shift 2 ;;
        -o|--output) OUTPUT_PATH="$2"; shift 2 ;;
        -i|--include-meta) INCLUDE_META=true; shift ;;
        --no-include-meta) INCLUDE_META=false; shift ;;
        -v|--verbose) VERBOSE=true; QUIET=false; shift ;;
        -q|--quiet) QUIET=true; VERBOSE=false; shift ;;
        *) [ -z "$PROJECT_PATH" ] && PROJECT_PATH="$1" || { echo -e "${RED}❌ Unknown option: $1${NC}"; exit 1; }; shift ;;
    esac
done

# --- Validate project path ---
PROJECT_PATH=$(realpath "$PROJECT_PATH" 2>/dev/null || (cd "$PROJECT_PATH" 2>/dev/null && pwd))
[ -d "$PROJECT_PATH" ] || { echo -e "${RED}❌ Folder not found: $PROJECT_PATH${NC}"; exit 1; }

# --- Check Unity project ---
if [ ! -d "$PROJECT_PATH/Assets" ] || [ ! -d "$PROJECT_PATH/ProjectSettings" ]; then
    echo -e "${YELLOW}⚠️  Warning: This doesn't look like a Unity project${NC}"
    read -p "Continue anyway? (y/n) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Yy]$ ]] || { echo -e "${RED}Cancelled${NC}"; exit 1; }
fi

# --- Setup ---
PROJECT_NAME=$(basename "$PROJECT_PATH")
OUTPUT_DIR="${OUTPUT_PATH:-$(dirname "$PROJECT_PATH")}"
mkdir -p "$OUTPUT_DIR" 2>/dev/null || true
DATE=$(date +"%Y-%m-%d_%H-%M")
ZIP_NAME="${PROJECT_NAME}_${DATE}.zip"
ZIP_PATH="$OUTPUT_DIR/$ZIP_NAME"
STAGING_DIR="/tmp/${PROJECT_NAME}_staging_$$"

# --- Display header ---
clear
hide_cursor
if [ "$QUIET" = false ]; then
    echo -e "${BOLD}${CYAN}╔════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}${CYAN}║       Unity Project Zipper v4.4        ║${NC}"
    echo -e "${BOLD}${CYAN}╚════════════════════════════════════════╝${NC}"
    log_step "${BLUE}📂 Project:${NC} $PROJECT_NAME"
    log_step "${BLUE}📍 Path:${NC} $PROJECT_PATH"
    log_step "${BLUE}📦 Output:${NC} $ZIP_PATH"
    log_step "${BLUE}🗜️ Compression:${NC} Level $COMPRESSION_LEVEL"
    log_step ""
    
    # Only ask for confirmation in non-quiet mode
    read -p "Continue? (y/n) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Yy]$ ]] || { echo -e "${RED}❌ Cancelled${NC}"; show_cursor; exit 1; }
fi

# --- Step 1: Analyze ---
log_step "${CYAN}Analyzing project structure...${NC}"
TOTAL_FILES=0
DIRS=(Assets Packages ProjectSettings)
for dir in "${DIRS[@]}"; do
    [ -d "$PROJECT_PATH/$dir" ] || continue
    if $INCLUDE_META; then
        COUNT=$(find "$PROJECT_PATH/$dir" -type f 2>/dev/null | wc -l | tr -d ' ')
    else
        COUNT=$(find "$PROJECT_PATH/$dir" -type f ! -name "*.meta" 2>/dev/null | wc -l | tr -d ' ')
    fi
    TOTAL_FILES=$((TOTAL_FILES + COUNT))
    log_step "${GREEN}✓${NC} Found $COUNT files in $dir/"
done

# --- Step 2: Calculate size ---
ORIGINAL_SIZE=0
for dir in "${DIRS[@]}"; do
    [ -d "$PROJECT_PATH/$dir" ] || continue
    if [[ "$DU_BYTES" == "du -sb" ]]; then
        DIR_SIZE=$(du -sb "$PROJECT_PATH/$dir" 2>/dev/null | cut -f1)
    else
        DIR_SIZE=$(du -sk "$PROJECT_PATH/$dir" 2>/dev/null | awk '{print $1 * 1024}')
    fi
    ORIGINAL_SIZE=$((ORIGINAL_SIZE + DIR_SIZE))
done
log_step "${CYAN}-> Total size: $(format_size $ORIGINAL_SIZE)"

# --- Step 3: Create staging ---
mkdir -p "$STAGING_DIR"
log_step "${GREEN}✓${NC} Staging directory ready"
log_verbose "Staging path: $STAGING_DIR"

# --- Step 4: Copy files ---
for dir in "${DIRS[@]}"; do
    [ -d "$PROJECT_PATH/$dir" ] || continue
    RSYNC_EXCLUDES=()
    [ "$INCLUDE_META" = false ] && RSYNC_EXCLUDES+=(--exclude='*.meta')
    for p in "${EXCLUDE_PATTERNS[@]}"; do
        RSYNC_EXCLUDES+=(--exclude="$p")
    done

    if [ "$VERBOSE" = true ]; then
        rsync -av "${RSYNC_EXCLUDES[@]}" "$PROJECT_PATH/$dir/" "$STAGING_DIR/$dir/"
    else
        rsync -a "${RSYNC_EXCLUDES[@]}" "$PROJECT_PATH/$dir/" "$STAGING_DIR/$dir/" >/dev/null 2>&1 &
        pid=$!  # REMOVED 'local'
        show_spinner "Copying $dir" "$pid"
        wait "$pid"
    fi
done

# --- Step 5: Create ZIP ---
log_step "${CYAN}Creating ZIP archive...${NC}"
if [ "$VERBOSE" = true ]; then
    (
        cd "$STAGING_DIR" || exit 1
        zip -r -$COMPRESSION_LEVEL "$ZIP_PATH" . | sed "s|^\./||"
    )
else
    (
        cd "$STAGING_DIR" || exit 1
        zip -r -q -$COMPRESSION_LEVEL "$ZIP_PATH" . >/dev/null 2>&1
    ) &
    pid=$!
    show_spinner "Creating archive" "$pid"
    wait "$pid"  # Wait for the ZIP to actually finish
fi
log_step "${GREEN}✓${NC} Archive created successfully"

# --- Step 6: Cleanup ---
rm -rf "$STAGING_DIR" 2>/dev/null || true
log_step "${GREEN}✓${NC} Temporary files removed"

# --- Step 7: Summary ---
FINAL_SIZE=$(stat -c%s "$ZIP_PATH" 2>/dev/null || stat -f%z "$ZIP_PATH" 2>/dev/null || echo 0)
COMPRESSION_RATIO=$([ "$FINAL_SIZE" -gt 0 ] && [ "$ORIGINAL_SIZE" -gt 0 ] && echo "scale=1; 100 - ($FINAL_SIZE * 100 / $ORIGINAL_SIZE)" | bc -l || echo "0.0")

show_cursor
if [ "$QUIET" = false ]; then
    echo
    echo -e "${BOLD}${GREEN}╔════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}${GREEN}║            ✅ SUCCESS!                 ║${NC}"
    echo -e "${BOLD}${GREEN}╚════════════════════════════════════════╝${NC}"
    log_step ""
    log_step "${GREEN}📦 Created:${NC} $ZIP_PATH"
    log_step "${GREEN}📊 Size:${NC} $(format_size $ORIGINAL_SIZE) → $(format_size $FINAL_SIZE)"
    log_step "${GREEN}🗜️ Compression:${NC} ${COMPRESSION_RATIO}% reduction"
fi

# --- Open output folder ---
if command -v open &>/dev/null; then
    open "$OUTPUT_DIR"
elif command -v xdg-open &>/dev/null; then
    xdg-open "$OUTPUT_DIR" 2>/dev/null || true
fi