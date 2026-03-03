#!/bin/bash
# Qwen Configuration Restore Script
# Usage: bash restore-qwen-config.sh

set -e

echo "=========================================="
echo "  Qwen Configuration Restore"
echo "=========================================="
echo ""

# Detect OS
if [[ "$OSTYPE" == "msys" || "$OSTYPE" == "win32" ]]; then
    # Windows
    QWEN_DIR="$USERPROFILE/.qwen"
    echo "Detected: Windows"
    echo "Target: $QWEN_DIR"
    echo ""
    
    # Create directory if not exists
    if [[ ! -d "$QWEN_DIR" ]]; then
        mkdir -p "$QWEN_DIR"
        echo "Created: $QWEN_DIR"
    fi
    
    # Copy files
    echo "Restoring files..."
    cp -rf skills/* "$QWEN_DIR/skills/" 2>/dev/null || true
    cp -f QWEN.md "$QWEN_DIR/" 2>/dev/null || true
    cp -f output-language.md "$QWEN_DIR/" 2>/dev/null || true
    cp -f settings.json "$QWEN_DIR/" 2>/dev/null || true
    
    echo ""
    echo "✅ Restore complete!"
    echo ""
    echo "Restored files:"
    echo "  - QWEN.md (memories)"
    echo "  - output-language.md (language settings)"
    echo "  - settings.json (UI settings)"
    echo "  - skills/ (all skills)"
    echo ""
    echo "Restart Qwen Code to apply changes."
else
    # macOS/Linux
    QWEN_DIR="$HOME/.qwen"
    echo "Detected: macOS/Linux"
    echo "Target: $QWEN_DIR"
    echo ""
    
    # Create directory if not exists
    if [[ ! -d "$QWEN_DIR" ]]; then
        mkdir -p "$QWEN_DIR"
        echo "Created: $QWEN_DIR"
    fi
    
    # Copy files
    echo "Restoring files..."
    cp -rf skills/* "$QWEN_DIR/skills/" 2>/dev/null || true
    cp -f QWEN.md "$QWEN_DIR/" 2>/dev/null || true
    cp -f output-language.md "$QWEN_DIR/" 2>/dev/null || true
    cp -f settings.json "$QWEN_DIR/" 2>/dev/null || true
    
    echo ""
    echo "✅ Restore complete!"
    echo ""
    echo "Restored files:"
    echo "  - QWEN.md (memories)"
    echo "  - output-language.md (language settings)"
    echo "  - settings.json (UI settings)"
    echo "  - skills/ (all skills)"
    echo ""
    echo "Restart Qwen Code to apply changes."
fi
