#!/usr/bin/env bash
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET_SCRIPT="$PROJECT_DIR/scripts/renew-ios.sh"

if [ -f "$TARGET_SCRIPT" ]; then
    bash "$TARGET_SCRIPT"
    EXIT_CODE=$?
else
    echo "Ошибка: Скрипт $TARGET_SCRIPT не найден!"
    EXIT_CODE=1
fi

echo ""
if [ $EXIT_CODE -eq 0 ]; then
    echo "Окно закроется автоматически через 5 секунд (или нажмите любую клавишу)..."
    read -t 5 -n 1 2>/dev/null || sleep 5
else
    echo "Произошла ошибка. Нажмите Enter для выхода..."
    read -r 2>/dev/null || sleep 10
fi
exit $EXIT_CODE
