# Unity Zipper

**Version:** 4.5  
**Description:** A Bash script to create clean, shareable Unity project ZIP archives with optional spinner and verbose output.  

Unity Zipper helps you package Unity projects by copying only the necessary files (`Assets`, `Packages`, `ProjectSettings`) while excluding temporary files, builds, and IDE artifacts.

---

## Features

- Fully compatible with macOS and Linux.
- Exclude unnecessary files and folders:
  - `Library/`, `Logs/`, `obj/`, `Build/`, `Temp/`, `.vs/`, `.vscode/`
  - Temporary files: `*.tmp`, `*.temp`, `*.log`, `*.csproj`, `*.sln`
- Optional inclusion of `.meta` files.
- Spinner for copy and zip operations in normal/quiet modes.
- Verbose mode prints files relative to the project root.
- Automatic cleanup of temporary staging folder.
- Opens the output folder after completion (macOS: `open`, Linux: `xdg-open`).

## Usage

```bash
./unity_zip.sh <project-folder> [OPTIONS]
```

## Options

| Option | Description |
|--------|-------------|
| `-c, --compression <0-9>` | Set ZIP compression level (default: 6) |
| `-o, --output <path>` | Specify output directory |
| `-i, --include-meta` | Include .meta files (default) |
| `--no-include-meta` | Exclude .meta files |
| `-v, --verbose` | Print detailed info (files copied and zipped) |
| `-q, --quiet` | Suppress all output except errors & summary |
| `-h, --help` | Display this help message |

## How It Works

1. **Analyze project structure:** Counts files in Assets, Packages, and ProjectSettings.
2. **Calculate total size:** Sums the sizes of all relevant directories.
3. **Create staging directory:** Temporary folder in /tmp/.
4. **Copy files:** Copies all relevant files into staging while respecting exclude patterns.
5. **Create ZIP archive:** Uses the specified compression level.
6. **Cleanup:** Removes temporary staging directory.
7. **Summary & open folder:** Displays final archive info and optionally opens the output folder.

## Notes

Always run the script from a terminal with permission to read the Unity project and write to the output directory. In quiet mode, no confirmation is asked; the script runs automatically. Spinner and background processes are fully supported in normal/quiet modes.Verbose mode automatically disables the spinner to show file paths.

## Dependencies

- bash
- rsync
- zip
- du (for size calculation)
- tput (for cursor control in spinner)
- open (macOS) or xdg-open (Linux)
