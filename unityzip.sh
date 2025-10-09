#!/usr/bin/env bash
# ========================================================================
# Unity Zip
# Creates a clean Unity project ZIP for sharing
# 
# Version 2.0
# - Improved progress bar and logging
# - Better compatibility with different systems
# - More robust error handling
#
# Usage: ./unityzip.sh <project-folder> [options]
# Options:
#   -c, --compression <0-9>    Set compression level (default
#   -o, --output <path>        Specify output directory
#   -i, --include-meta         Include .meta files (default)
#       --no-include-meta      Exclude .meta files
#   -e, --exclude <pattern>    Exclude pattern (repeatable)
#   -v, --verbose              Show detailed output
#   -h, --help                 Display help
#
# Example:
#   ./unityzip.sh MyUnityProject -c 9 -o ~/Desktop/ -
#
# Author:
#   Vincent Schmitt - 09.10.2025
# ========================================================================
set -e

# --- Portable du for bytes ---
if du --version >/dev/null 2>&1; then
    # Linux
    DU_BYTES="du -sb"
else
    # macOS / BSD
    DU_BYTES="du -sk"  # gives kilobytes
fi

# --- Color definitions ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# --- Default settings ---
COMPRESSION_LEVEL=6
INCLUDE_META=true
VERBOSE=false
EXCLUDE_PATTERNS=()
OUTPUT_PATH=""

# --- Progress bar state ---
PROGRESS_BAR_ACTIVE=false
LAST_PROGRESS_LINE=""

# --- Terminal control functions ---
hide_cursor() { printf '\033[?25l'; }
show_cursor() { printf '\033[?25h'; }
move_to_bottom() { printf '\033[%d;0H' "$(tput lines)"; }
clear_line() { printf '\033[2K'; }

# --- Log function (prints above progress bar) ---
log_step() {
    # Only print logs if VERBOSE mode is enabled
    if [ "$VERBOSE" != true ]; then
        return
    fi

    if [ "$PROGRESS_BAR_ACTIVE" = true ]; then
        move_to_bottom
        clear_line
        printf '\r'
    fi
    echo -e "$@"
    if [ "$PROGRESS_BAR_ACTIVE" = true ] && [ -n "$LAST_PROGRESS_LINE" ]; then
        move_to_bottom
        printf '%b' "$LAST_PROGRESS_LINE"
    fi
}

# --- Progress bar function ---
progress_bar() {
    local current=$1
    local total=$2
    local task_name="${3:-Processing}"
    local width=40
    local percentage=$((current * 100 / total))
    local filled=$((width * current / total))
    
    PROGRESS_BAR_ACTIVE=true
    
    local bar="${CYAN}["
    for ((i=0; i<filled; i++)); do bar+="${GREEN}█${CYAN}"; done
    for ((i=filled; i<width; i++)); do bar+="░"; done
    bar+="]${NC} ${BOLD}${percentage}%${NC} - ${task_name}"
    
    LAST_PROGRESS_LINE="$bar"
    move_to_bottom
    clear_line
    printf '\r%b' "$bar"
    
    if [ "$current" -eq "$total" ]; then
        printf '\n'
        PROGRESS_BAR_ACTIVE=false
        LAST_PROGRESS_LINE=""
    fi
}

# --- File size formatter ---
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

# --- Show help ---
show_help() {
    local cmd=$(basename "$0")
    echo "Unity Zipper - Create clean, shareable Unity project archives"
    echo
    echo -e "${BOLD}USAGE:${NC}"
    echo "    $cmd <project-folder> [OPTIONS]"
    echo
    echo -e "${BOLD}OPTIONS:${NC}"
    echo -e "    ${GREEN}-c, --compression${NC} <0-9>      Set compression level (default: 6)"
    echo -e "    ${GREEN}-o, --output${NC} <path>          Specify output directory"
    echo -e "    ${GREEN}-i, --include-meta${NC}           Include .meta files (default)"
    echo -e "        ${GREEN}--no-include-meta${NC}        Exclude .meta files"
    echo -e "    ${GREEN}-e, --exclude${NC} <pattern>      Exclude pattern (repeatable)"
    echo -e "    ${GREEN}-v, --verbose${NC}                Show detailed output"
    echo -e "    ${GREEN}-h, --help${NC}                   Display this help"
    echo
    echo -e "${BOLD}EXAMPLES:${NC}"
    echo "    $cmd MyUnityProject"
    echo "    $cmd MyProject -c 9 -o ~/Desktop/"
    echo "    $cmd MyProject -e '*.tmp' --no-include-meta"
    echo
    exit 0
}

# --- Zip content ---
create_zip() {
    local total_zip_files
    local file_num=0

    if command -v zip &> /dev/null; then
        # Count total files for progress indication
        total_zip_files=$(find "$(basename "$STAGING_DIR")" -type f 2>/dev/null | wc -l | tr -d ' ')
        log_step "  Compressing $total_zip_files files..."

        # Use zip with verbose output to show file names
        zip -r -$COMPRESSION_LEVEL "$ZIP_PATH" "$(basename "$STAGING_DIR")" 2>&1 | while IFS= read -r line; do
            if [[ "$line" =~ adding: ]]; then
                file_num=$((file_num + 1))
                if [ $((file_num % 50)) -eq 0 ]; then
                    local filename=$(echo "$line" | sed 's/.*adding: //' | sed 's/ .*//')
                    log_step "  [$file_num/$total_zip_files] $filename"
                fi
            fi
        done

    elif command -v 7z &> /dev/null; then
        # Use 7z with basic progress
        7z a -tzip -mx=$COMPRESSION_LEVEL "$ZIP_PATH" "$(basename "$STAGING_DIR")" 2>&1 | while IFS= read -r line; do
            if [[ "$line" =~ ^Compressing || "$line" =~ ^Adding || "$line" =~ ^Everything ]]; then
                log_step "  $line"
            fi
        done

    else
        log_step "${RED}❌ Error: No zip utility found${NC}"
        exit 1
    fi
}

# --- Cleanup on exit ---
cleanup() {
    show_cursor
    if $PROGRESS_BAR_ACTIVE; then printf '\n'; fi
    if [ -n "$STAGING_DIR" ] && [ -d "$STAGING_DIR" ]; then
        rm -rf "$STAGING_DIR" 2>/dev/null || true
    fi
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
            if ! [[ "$COMPRESSION_LEVEL" =~ ^[0-9]$ ]]; then
                echo -e "${RED}❌ Error: Compression level must be 0-9${NC}"
                exit 1
            fi
            shift 2 ;;
        -o|--output) OUTPUT_PATH="$2"; shift 2 ;;
        -i|--include-meta) INCLUDE_META=true; shift ;;
        --no-include-meta) INCLUDE_META=false; shift ;;
        -e|--exclude) EXCLUDE_PATTERNS+=("$2"); shift 2 ;;
        -v|--verbose) VERBOSE=true; shift ;;
        *)
            if [ -z "$PROJECT_PATH" ]; then
                PROJECT_PATH="$1"
            else
                echo -e "${RED}❌ Error: Unknown option: $1${NC}"
                exit 1
            fi
            shift ;;
    esac
done

# --- Validate path ---
if [ -z "$PROJECT_PATH" ]; then
    echo -e "${RED}❌ Error: No project folder specified${NC}"
    exit 1
fi

PROJECT_PATH=$(realpath "$PROJECT_PATH" 2>/dev/null || (cd "$PROJECT_PATH" 2>/dev/null && pwd))
if [ ! -d "$PROJECT_PATH" ]; then
    echo -e "${RED}❌ Error: Folder not found: $PROJECT_PATH${NC}"
    exit 1
fi

# --- Check if Unity project ---
if [ ! -d "$PROJECT_PATH/Assets" ] || [ ! -d "$PROJECT_PATH/ProjectSettings" ]; then
    echo -e "${YELLOW}⚠️  Warning: This doesn't look like a Unity project${NC}"
    read -p "Continue anyway? (y/n) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo -e "${RED}Cancelled${NC}"
        exit 1
    fi
fi

# --- Setup variables ---
PROJECT_NAME=$(basename "$PROJECT_PATH")
if [ -z "$OUTPUT_PATH" ]; then
    OUTPUT_DIR=$(dirname "$PROJECT_PATH")
else
    OUTPUT_DIR="$OUTPUT_PATH"
    mkdir -p "$OUTPUT_DIR" 2>/dev/null || true
fi

DATE=$(date +"%Y-%m-%d_%H-%M")
ZIP_NAME="${PROJECT_NAME}_${DATE}.zip"
ZIP_PATH="$OUTPUT_DIR/$ZIP_NAME"
STAGING_DIR="/tmp/${PROJECT_NAME}_staging_$$"

# --- Display header ---
clear
hide_cursor

HEADER_LINES=10  # Adjust based on how many lines your header prints

echo -e "${BOLD}${CYAN}╔════════════════════════════════════════╗${NC}"
echo -e "${BOLD}${CYAN}║       Unity Project Zipper v2.0        ║${NC}"
echo -e "${BOLD}${CYAN}╚════════════════════════════════════════╝${NC}"
echo
echo -e "${BLUE}📂 Project:${NC} $PROJECT_NAME"
echo -e "${BLUE}📍 Path:${NC} $PROJECT_PATH"
echo -e "${BLUE}📦 Output:${NC} $ZIP_PATH"
echo -e "${BLUE}🗜️  Compression:${NC} Level $COMPRESSION_LEVEL"
echo

# --- Ask for confirmation ---
read -p "Continue? (y/n) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo -e "${RED}❌ Cancelled${NC}"
    exit 1
fi

# --- Delete previous header/info ---
for ((i=0; i<HEADER_LINES; i++)); do
    # Move cursor up one line
    printf '\033[1A'
    # Clear the entire line
    printf '\033[2K'
done

TOTAL_STEPS=6
CURRENT_STEP=0

# --- Step 1: Analyze ---
CURRENT_STEP=$((CURRENT_STEP + 1))
progress_bar $CURRENT_STEP $TOTAL_STEPS "Analyzing project structure"
cd "$PROJECT_PATH"

TOTAL_FILES=0
DIRS=(Assets Packages ProjectSettings)
NUM_DIRS=0
for dir in "${DIRS[@]}"; do
    [ -d "$dir" ] && NUM_DIRS=$((NUM_DIRS + 1))
done

DIR_INDEX=0
for dir in "${DIRS[@]}"; do
    if [ -d "$dir" ]; then
        DIR_INDEX=$((DIR_INDEX + 1))
        if $INCLUDE_META; then
            COUNT=$(find "$dir" -type f 2>/dev/null | wc -l | tr -d ' ')
        else
            COUNT=$(find "$dir" -type f ! -name "*.meta" 2>/dev/null | wc -l | tr -d ' ')
        fi
        TOTAL_FILES=$((TOTAL_FILES + COUNT))
        log_step "${GREEN}✓${NC} Found $COUNT files in $dir/"

        # Update progress bar proportionally within this step
        STEP_PROGRESS=$((CURRENT_STEP - 1 + DIR_INDEX * 100 / NUM_DIRS * 1 / TOTAL_STEPS))
        progress_bar "$((CURRENT_STEP - 1 + DIR_INDEX))" "$TOTAL_STEPS" "Analyzing project structure"
    fi
done

# --- Step 2: Calculate size ---
CURRENT_STEP=$((CURRENT_STEP + 1))
progress_bar $CURRENT_STEP $TOTAL_STEPS "Calculating project size"

ORIGINAL_SIZE=0
pushd "$PROJECT_PATH" >/dev/null

for dir in Assets Packages ProjectSettings; do
    if [ -d "$dir" ]; then
        if [[ "$DU_BYTES" == "du -sb" ]]; then
            DIR_SIZE=$(du -sb "$dir" 2>/dev/null | cut -f1)
        else
            DIR_SIZE=$(du -sk "$dir" 2>/dev/null | awk '{print $1 * 1024}')
        fi
        ORIGINAL_SIZE=$((ORIGINAL_SIZE + DIR_SIZE))
    fi
done

popd >/dev/null

log_step "${GREEN}✓${NC} Total size: $(format_size $ORIGINAL_SIZE)"

# --- Step 3: Create staging ---
CURRENT_STEP=$((CURRENT_STEP + 1))
progress_bar $CURRENT_STEP $TOTAL_STEPS "Creating staging directory"
mkdir -p "$STAGING_DIR"
log_step "${GREEN}✓${NC} Staging directory ready"

# --- Step 4: Copy files (WITH VISIBLE OUTPUT) ---
CURRENT_STEP=$((CURRENT_STEP + 1))
progress_bar $CURRENT_STEP $TOTAL_STEPS "Copying project files"

# Function to copy with progress
copy_directory() {
    local src_dir="$1"
    local dest_dir="$2"
    
    # Build rsync exclude options
    local RSYNC_EXCLUDES=""
    if ! $INCLUDE_META; then
        RSYNC_EXCLUDES="--exclude=*.meta"
    fi
    for pattern in "${EXCLUDE_PATTERNS[@]}"; do
        RSYNC_EXCLUDES="$RSYNC_EXCLUDES --exclude=$pattern"
    done
    
    log_step "${CYAN}Copying $src_dir...${NC}"
    
    if command -v rsync &> /dev/null; then
        # Count files to track progress
        local total_files
        if ! $INCLUDE_META; then
            total_files=$(find "$src_dir" -type f ! -name "*.meta" 2>/dev/null | wc -l | tr -d ' ')
        else
            total_files=$(find "$src_dir" -type f 2>/dev/null | wc -l | tr -d ' ')
        fi
        
        log_step "  Processing $total_files files..."
        
        # Use rsync with itemize-changes to show files being copied (compatible with old rsync)
        local file_count=0
        eval rsync -a --itemize-changes $RSYNC_EXCLUDES "$src_dir" "$dest_dir/" 2>&1 | while IFS= read -r line; do
            # Show every file being transferred (lines starting with '>')
            if [[ "$line" =~ ^\>f ]]; then
                file_count=$((file_count + 1))
                # Extract filename from rsync output
                local filename=$(echo "$line" | awk '{print $2}')
                
                # Show progress every 10 files to avoid spam
                if [ $((file_count % 10)) -eq 0 ]; then
                    log_step "  [$file_count/$total_files] $filename"
                fi
            fi
        done
        
    else
        # Fallback to cp with find for progress indication
        local file_count=0
        local total_files=$(find "$src_dir" -type f 2>/dev/null | wc -l | tr -d ' ')
        
        log_step "  Processing $total_files files..."
        
        while IFS= read -r file; do
            local rel_path="${file#$src_dir/}"
            local dest_file="$dest_dir/$src_dir/$rel_path"
            mkdir -p "$(dirname "$dest_file")"
            cp "$file" "$dest_file"
            
            file_count=$((file_count + 1))
            if [ $((file_count % 20)) -eq 0 ]; then
                log_step "  [$file_count/$total_files] $rel_path"
            fi
        done < <(find "$src_dir" -type f 2>/dev/null)
        
        log_step "  Completed copying $file_count files"
    fi
    
    DIR_SIZE=$(du -sh "$dest_dir/$src_dir" 2>/dev/null | cut -f1)
    log_step "${GREEN}✓${NC} Completed $src_dir/ ($DIR_SIZE)"
}

# Copy each directory with progress
for dir in Assets Packages ProjectSettings; do
    if [ -d "$dir" ]; then
        copy_directory "$dir" "$STAGING_DIR"
    fi
done

# Copy optional files
for f in RuntimeActionBindings.json README README.md LICENSE LICENSE.txt; do
    if [ -f "$f" ]; then
        cp "$f" "$STAGING_DIR/" 2>/dev/null || true
        log_step "${GREEN}✓${NC} Added $f"
    fi
done

# --- Step 5: Create ZIP ---
CURRENT_STEP=$((CURRENT_STEP + 1))
progress_bar $CURRENT_STEP $TOTAL_STEPS "Creating ZIP archive"

cd "$(dirname "$STAGING_DIR")"

# Show zip progress
log_step "${CYAN}Compressing files (this may take a while)...${NC}"
create_zip
log_step "${GREEN}✓${NC} Archive created successfully"

# --- Step 6: Cleanup ---
CURRENT_STEP=$((CURRENT_STEP + 1))
progress_bar $CURRENT_STEP $TOTAL_STEPS "Cleaning up"
rm -rf "$STAGING_DIR"
log_step "${GREEN}✓${NC} Temporary files removed"

# --- Calculate results (FIXED) ---
FINAL_SIZE=$(stat -f%z "$ZIP_PATH" 2>/dev/null || stat -c%s "$ZIP_PATH" 2>/dev/null || echo 0)
if [ "$FINAL_SIZE" -gt 0 ] && [ "$ORIGINAL_SIZE" -gt 0 ]; then
    COMPRESSION_RATIO=$(echo "scale=1; 100 - ($FINAL_SIZE * 100 / $ORIGINAL_SIZE)" | bc -l)
else
    COMPRESSION_RATIO="0.0"
fi

show_cursor

# --- Print Success ---
echo
echo -e "${BOLD}${GREEN}╔════════════════════════════════════════╗${NC}"
echo -e "${BOLD}${GREEN}║            ✅ SUCCESS!                 ║${NC}"
echo -e "${BOLD}${GREEN}╚════════════════════════════════════════╝${NC}"
echo
echo -e "${GREEN}📦 Created:${NC} $ZIP_PATH"
echo -e "${GREEN}📊 Size:${NC} $(format_size $ORIGINAL_SIZE) → $(format_size $FINAL_SIZE)"
echo -e "${GREEN}🗜️ Compression:${NC} ${COMPRESSION_RATIO}% reduction"
echo

# Open folder
if command -v open &> /dev/null; then
    open "$OUTPUT_DIR"
elif command -v xdg-open &> /dev/null; then
    xdg-open "$OUTPUT_DIR" 2>/dev/null || true
fi